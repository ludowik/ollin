## A Sinclair ZX Spectrum 48K in Ollin: the Z80, the memory, the keyboard, the loudspeaker and the video chip's timing run the machine's own 16 KB ROM, with its BASIC.
## This file is the screen, the keyboard and the menu; README.md says what the other files are, which ROM it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"

const ROM_FILE = "spectrum.rom"
const MAX_CYCLES_PER_FRAME = 140000     ## what one frame of the host may run: a slower machine plays in slow motion
const BOOT_CYCLES = 500000              ## while the machine boots, which takes 3 million T-states, it runs faster than it would

global romBytes = nil
global audioOut = nil
global vidImage = nil
global touchSeen = false
global capsLatched = false          ## CAPS SHIFT of the touch keyboard was touched: the next key goes with it
global symLatched = false           ## and SYMBOL SHIFT
global holding = {}                 ## finger -> [key name, whether CAPS SHIFT goes with it, whether SYMBOL SHIFT does]

func keepRom(bytes)
    romBytes = bytes
    loadRom(bytes)
end

## Whether the name of a file ends with the extension (in lower case).
func hasExtension(name, extension)
    return name.len() >= extension.len() and name.lower().substr(name.len() - extension.len() + 1, extension.len()) == extension
end

## Starts the entry `i` of the menu from power-on: a .sna file is a snapshot, any other a tape.
func startProgram(i)
    try
        var file_name = entries[i][2]
        var tape = nil
        var snapshot = nil
        if file_name <> "" and hasExtension(file_name, ".sna") then
            snapshot = file.read(file_name)
        elseif file_name <> "" then
            tape = file.read(file_name)
        end
        powerOn(romBytes, tape, snapshot)
        plainArrows = file_name <> ""
        quick = nil
        quickName = file_name == "" and "basic" or file_name
        inMenu = false
        capsLatched = false
        symLatched = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

func setup()
    setupCanvas("Ollin Spectrum")
    gfx.antialias(false)
    requireFile(ROM_FILE, keepRom)
    onActivate = startProgram
    entries = menuEntries()
    machineReset()
    audioOut = sound.stream(AUDIO_RATE)
    audioOut.start()
    afterRun = func() beeperFeed(audioOut, totalCycles) end
    vidImage = image.create(256, 192)
end

func update()
    if not playing() then
        speedReset()
        return
    end
    var budget = frameBudget(MAX_CYCLES_PER_FRAME)
    if booting then
        budget = BOOT_CYCLES
    end
    runMachine(budget)
end

## ── The picture ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

## Draws the cells of the picture that changed since the last time: the paper, then the runs of ink over it. A cell that flashes has its ink and paper swapped for
## half of the time, which marks all of them again when the phase turns over.
func renderPicture()
    if flashChanged then
        flashChanged = false
        for c = 1, 768 do
            if (mem[ATTR_START + c] & 0x80) <> 0 then
                videoDirty[c] = true
            end
        end
    end
    var any = false
    for c = 1, 768 do
        if videoDirty[c] then
            any = true
            break
        end
    end
    if not any then
        return
    end
    image.beginDraw(vidImage)
    gfx.noStroke()
    for c = 1, 768 do
        if videoDirty[c] then
            videoDirty[c] = false
            var cell = c - 1
            var attr = mem[ATTR_START + c]
            var ink = attr & 7
            var paper = (attr >> 3) & 7
            var bright = ((attr >> 6) & 1) * 8
            if (attr & 0x80) <> 0 and flashPhase == 1 then
                var swap = ink
                ink = paper
                paper = swap
            end
            var x = (cell & 31) * 8
            var y = (cell >> 5) * 8
            gfx.fill(COLOURS[paper + bright + 1])
            gfx.rect(x, y, 8, 8)
            gfx.fill(COLOURS[ink + bright + 1])
            for line = 0, 7 do
                var v = mem[cellAddr(cell, line) + 1]
                if v <> 0 then
                    var runs = RUNS[v + 1]
                    var i = 1
                    while i <= #runs do
                        gfx.rect(x + runs[i], y + line, runs[i + 1], 1)
                        i += 2
                    end
                end
            end
        end
    end
    image.endDraw()
end

## ── The keyboard for a touch screen ──────────────────────────────────────────────────────────────────────────────────────────

## The keys, row by row, as the machine has them: [what is written on the key, its name, what SYMBOL SHIFT makes of it, the keyword it gives at the start of a statement].
const KEYS = [
    [["1", "1", "!", ""], ["2", "2", "@", ""], ["3", "3", "#", ""], ["4", "4", "$", ""], ["5", "5", "%", ""], ["6", "6", "&", ""],
     ["7", "7", "'", ""], ["8", "8", "(", ""], ["9", "9", ")", ""], ["0", "0", "_", ""]],
    [["Q", "q", "<=", "PLOT"], ["W", "w", "<>", "DRAW"], ["E", "e", ">=", "REM"], ["R", "r", "<", "RUN"], ["T", "t", ">", "RAND"],
     ["Y", "y", "AND", "RETURN"], ["U", "u", "OR", "IF"], ["I", "i", "AT", "INPUT"], ["O", "o", ";", "POKE"], ["P", "p", QUOTE, "PRINT"]],
    [["A", "a", "STOP", "NEW"], ["S", "s", "NOT", "SAVE"], ["D", "d", "STEP", "DIM"], ["F", "f", "TO", "FOR"], ["G", "g", "THEN", "GOTO"],
     ["H", "h", "^", "GOSUB"], ["J", "j", "-", "LOAD"], ["K", "k", "+", "LIST"], ["L", "l", "=", "LET"], ["ENTER", "return", "", ""]],
    [["CAPS", "shift", "", ""], ["Z", "z", ":", "COPY"], ["X", "x", "£", "CLEAR"], ["C", "c", "?", "CONT"], ["V", "v", "/", "CLS"],
     ["B", "b", "*", "BORDER"], ["N", "n", ",", "NEXT"], ["M", "m", ".", "PAUSE"], ["SYM", "symbol", "", ""], ["SPACE", "space", "", ""]]
]
## The buttons of the last row: [what is written on it, the key it holds, a small word over it]. F8 and F9 are the keys of the host that keep and bring back a snapshot.
const BUTTONS = [["KBD", "", ""], ["BREAK", "escape", ""], ["MENU", "", ""], ["F8", "", "snapshot"], ["F9", "", "go back"]]

## The keyboard's height, from the area: its rows and the row of buttons. A key is as large as the width allows, but the keyboard never takes more than
## about three fifths of the height (a phone held sideways), so that the picture keeps its place above it.
func keyH()
    var byWidth = math.clamp(W * 0.115, 36, 64)
    var byHeight = (visibleH() * 0.58 - 6) / 5
    return math.min(byWidth, byHeight)
end

func keyboardHeight()
    return 5 * keyH() + 6
end

## The rectangle of key `n` of row `row` (1 to 4, ten to a row), and of button `n` of row 5 (one of BUTTONS).
func keyRect(row, n)
    var h = keyH()
    var top = visibleH() - keyboardHeight()
    var left = safeLeft()
    var width = W - left - safeRight()
    if row == 5 then
        var cell = width / #BUTTONS
        return left + (n - 1) * cell + 2, top + 4 * h + 4, cell - 4, h - 4
    end
    var cell = width / 10
    return left + (n - 1) * cell + 2, top + (row - 1) * h + 2, cell - 4, h - 3
end

## The key or button that a point is on: [name, what it does]; nil for none.
func keyAt(x, y)
    for row = 1, 4 do
        for n = 1, 10 do
            if inRect(x, y, rectOf(keyRect(row, n))) then
                return ["key", KEYS[row][n]]
            end
        end
    end
    for n = 1, #BUTTONS do
        if inRect(x, y, rectOf(keyRect(5, n))) then
            return ["button", BUTTONS[n]]
        end
    end
    return nil
end

func drawTouchKey(x, y, w, h, text, legend, keyword, lit)
    gfx.strokeSize(1)
    gfx.fill(lit and Color(0.35) or Color(0.1))
    gfx.stroke(Color(0.5))
    gfx.rect(x, y, w, h, 6)
    gfx.noStroke()
    var big = text.len() > 1 and 11 or 17
    label(text, x + w / 2, y + h * 0.62, big, Color(0.9), "center")
    var small = keyword.len() + legend.len() > 8 and 6 or 7
    if keyword <> "" then
        label(keyword, x + 2, y + h * 0.17, small, Color(0.55, 0.8, 1), "left")
    end
    if legend <> "" then
        label(legend, x + w - 2, y + h * 0.17, small, Color(1, 0.5, 0.4), "right")
    end
end

func drawKeyboard()
    for row = 1, 4 do
        for n = 1, 10 do
            var k = KEYS[row][n]
            var x, y, w, h = keyRect(row, n)
            drawTouchKey(x, y, w, h, k[1], k[3], k[4], (k[2] == "shift" and capsLatched) or (k[2] == "symbol" and symLatched))
        end
    end
    for n = 1, #BUTTONS do
        var x, y, w, h = keyRect(5, n)
        drawTouchKey(x, y, w, h, BUTTONS[n][1], "", BUTTONS[n][3], false)
    end
end

## ── The layout ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The keys of the screen are drawn: a touch screen, no system keyboard up, and the keys not put away.
func keysOut()
    return touchSeen and not keyboardUp() and not keysCollapsed()
end

## The picture's place: as large as the area above the keys allows, with room around it for the border, the pixels all the same size, in the middle.
func pictureRect()
    var room = roomHeight()
    var margin = borderMargin()
    var s = math.min((W - 2 * margin) / 256, (room - 2 * margin) / 192)
    return (W - 256 * s) / 2, (room - 192 * s) / 2, 256 * s, 192 * s
end

## The height the picture may use: the area, less the keys of the screen when they are out.
func roomHeight()
    var room = visibleH()
    if keysOut() then
        room -= keyboardHeight()
    end
    return room
end

## The border colour is the machine's: it fills a band round the picture, as wide as the room the picture was left (`pictureRect`), and not the whole screen.
func borderMargin()
    return math.min(W, roomHeight()) * 0.05
end

func draw()
    gfx.clear(Color(0.12))
    if problem <> nil then
        drawProblem("OLLIN SPECTRUM")
        return
    end
    if inMenu then
        drawMenu("OLLIN SPECTRUM", "choose a program", "up and down, then return - or touch a line")
        return
    end
    renderPicture()
    var x, y, w, h = pictureRect()
    var m = borderMargin()
    gfx.noStroke()
    gfx.fill(COLOURS[border + 1])
    gfx.rect(x - m, y - m, w + 2 * m, h + 2 * m)
    image.draw(vidImage, x, y, w, h)
    drawSpeed(W - 4)
    drawNotice(y, Color(0.8, 0.4, 0))
    if touchSeen and not keyboardUp() then
        drawHideKeys()
    end
    if keysOut() then
        drawKeyboard()
    elseif elapsedTime < 8 then
        label("type on the keyboard (P is PRINT); tab is the program menu", CX, H - 16, 13, Color(1, 0.5), "center")
    end
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A press on the machine's screen: a key holds its key while it is down (with the shifts that were touched first), the shifts latch, the buttons act; anything else
## raises the system keyboard.
func press(id, x, y)
    if menuTap(x, y) then
        return
    end
    if touchSeen and not keyboardUp() and hideKeysAt(x, y) then
        hideKeysToggle()
        return
    end
    var hit = keysOut() and keyAt(x, y) or nil
    if hit == nil then
        if keyboard.show then
            keyboard.show()
        end
        return
    end
    var k = hit[2]
    if hit[1] == "button" then
        if k[1] == "KBD" then
            keyboard.show()
        elseif k[1] == "MENU" then
            backToMenu()
        elseif k[1] == "F8" then
            takeSnapshot()
        elseif k[1] == "F9" then
            goBackToSnapshot()
        else
            holding[id] = [k[2], false, false]
            pressKey(k[2], true)
        end
    elseif k[2] == "shift" then
        capsLatched = not capsLatched
    elseif k[2] == "symbol" then
        symLatched = not symLatched
    else
        holding[id] = [k[2], capsLatched, symLatched]
        pressKey(k[2], true)
        if capsLatched then
            pressKey("shift", true)
            capsLatched = false
        end
        if symLatched then
            pressKey("symbol", true)
            symLatched = false
        end
    end
end

func release(id)
    var held = holding[id]
    if held <> nil then
        pressKey(held[1], false)
        if held[2] then
            pressKey("shift", false)
        end
        if held[3] then
            pressKey("symbol", false)
        end
        holding[id] = nil
    end
end

func takeSnapshot()
    quickSave()
    showNotice("snapshot kept - F9 goes back to it")
end

func goBackToSnapshot()
    if quickLoad() then
        showNotice("back to the snapshot")
    else
        showNotice("no snapshot yet - F8 takes one")
    end
end

func keyboard.pressed(key)
    if menuKey(key, ["tab"]) or not playing() then
        return
    end
    if key == "f8" then
        takeSnapshot()
    elseif key == "f9" then
        goBackToSnapshot()
    end
end

func keyboard.typed(text)
    if playing() then
        hostType(text)
    end
end

func mouse.pressed(x, y)
    press("mouse", x, y)
end

func mouse.released(x, y)
    release("mouse")
end

func touch.pressed(id, x, y)
    touchSeen = true
    press(id, x, y)
end

func touch.released(id, x, y)
    release(id)
end
