## A Sinclair ZX81 in Ollin: the Z80, the memory, the keyboard and the video (which the processor makes itself) run the machine's own 8 KB ROM, with its BASIC.
## This file is the screen, the keyboard and the menu; README.md says what the other files are, which ROM it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "../lib/gamekit.ol"
import "../lib/speedmeter.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/choices.ol"

const ROM_FILE = "zx81.rom"
const NOTICE_SECONDS = 3
const MAX_CYCLES_PER_FRAME = 130000     ## what one frame of the host may run: a slower machine plays in slow motion
const BOOT_CYCLES = 400000              ## while the machine boots, which takes 2 million T-states, it runs faster than it would

const PAPER = Color(0.93)
const INK = Color(0.05)

global romBytes = nil
global problem = nil
global entries = []                 ## the lines of the program menu
global choice = 1
global inMenu = true
global changedAt = -1               ## when the screen last changed between menu and machine (elapsedTime), so that a tap is not taken twice
global vidImage = nil
global touchSeen = false
global vidLines = 0                 ## the lines of the picture that `vidImage` holds: the 192 of the ROM's 24 rows, or more when the program draws more
global shiftLatched = false         ## SHIFT of the touch keyboard was touched: the next key goes with it
global notice = ""
global noticeUntil = 0
global holding = {}                 ## finger -> [key name, whether SHIFT goes with it]

const MEMORY_KEY = "memory"

## The menu: the programs, then the RAM that is plugged in. The last line is not a program: it changes the memory (return, a touch, or left and right).
func refreshEntries()
    entries = menuEntries()
    entries.push(["Memory: {ramKb} KB", "", "Options", nil, "memory"])
end

func isMemoryEntry(i)
    return entries[i][5] == "memory"
end

## The next size of RAM (or the one before, for `step` -1), kept for the next time.
func changeMemory(step)
    var at = RAM_SIZES.indexOf(ramKb)
    ramKb = RAM_SIZES[(at - 1 + step) % #RAM_SIZES + 1]
    data.set(MEMORY_KEY, ramKb)
    refreshEntries()
end

func tryLoadRom()
    if not file.exists(ROM_FILE) then
        problem = "{ROM_FILE} not found"
        return
    end
    try
        romBytes = file.read(ROM_FILE)
        loadRom(romBytes)
    catch e
        problem = e
    end
end

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    try
        var tape = nil
        if entries[i][2] <> "" then
            tape = file.read(entries[i][2])
        end
        powerOn(romBytes, tape, entries[i][4])
        inMenu = false
        shiftLatched = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

func backToMenu()
    problem = nil
    inMenu = true
    changedAt = elapsedTime
end

func setup()
    gfx.canvas(480, 640, "Ollin ZX81")
    gfx.fitArea()
    gfx.antialias(false)
    tryLoadRom()
    var kept = data.get(MEMORY_KEY)
    if RAM_SIZES.has(kept) then
        ramKb = kept
    end
    refreshEntries()
    machineReset()
    vidLines = PIC_NORMAL
    vidImage = image.create(PIC_W * 8, vidLines)
end

func update()
    if inMenu or problem <> nil then
        speedReset()
        return
    end
    speedBegin(totalCycles)
    try
        var budget = math.min(math.floor(CPU_HZ * deltaTime), MAX_CYCLES_PER_FRAME)
        if booting then
            budget = BOOT_CYCLES
        end
        runSession(budget)
    catch e
        problem = e
    end
    speedEnd(totalCycles, CPU_HZ)
end

## ── The picture ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

## For each value of the 8 pixels of a byte (the leftmost is bit 7), the runs of ink: x1, w1, x2, w2...
const RUNS = []
for v = 0, 255 do
    var runs = []
    var x = 0
    while x < 8 do
        if ((v >> (7 - x)) & 1) == 1 then
            var w = 1
            while x + w < 8 and ((v >> (7 - x - w)) & 1) == 1 do
                w += 1
            end
            runs.push(x)
            runs.push(w)
            x += w
        else
            x += 1
        end
    end
    RUNS.push(runs)
end

## The lines the picture has: 24 rows of 8, as the ROM makes it, or more rows when the program's display file has them (ZX Chess has 31), whole rows.
func pictureLines()
    return math.clamp((shownLines + 7) // 8 * 8, PIC_NORMAL, PIC_H)
end

## Draws the lines of the picture that changed since the last time: the paper, then the runs of ink over it.
func renderPicture()
    var lines = pictureLines()
    if lines <> vidLines then
        vidLines = lines
        vidImage = image.create(PIC_W * 8, lines)
        for l = 1, PIC_H do
            dirtyLines[l] = true
        end
    end
    var any = false
    for l = 1, lines do
        if dirtyLines[l] then
            any = true
            break
        end
    end
    if not any then
        return
    end
    image.beginDraw(vidImage)
    gfx.noStroke()
    for l = 1, lines do
        if dirtyLines[l] then
            dirtyLines[l] = false
            var y = l - 1
            gfx.fill(PAPER)
            gfx.rect(0, y, PIC_W * 8, 1)
            gfx.fill(INK)
            var base = y * PIC_W
            for c = 0, PIC_W - 1 do
                var v = shown[base + c + 1]
                if v <> 0 then
                    var runs = RUNS[v + 1]
                    var i = 1
                    while i <= #runs do
                        gfx.rect(c * 8 + runs[i], y, runs[i + 1], 1)
                        i += 2
                    end
                end
            end
        end
    end
    image.endDraw()
end

## ── The keyboard for a touch screen ──────────────────────────────────────────────────────────────────────────────────────────

## The keys, row by row, as the machine has them: [what is written on the key, its name, what a SHIFT makes of it, the keyword it gives at the start of a line].
const KEYS = [
    [["1", "1", "", ""], ["2", "2", "AND", ""], ["3", "3", "THEN", ""], ["4", "4", "TO", ""], ["5", "5", "<", ""], ["6", "6", "v", ""],
     ["7", "7", "^", ""], ["8", "8", ">", ""], ["9", "9", "", ""], ["0", "0", "DEL", ""]],
    [["Q", "q", "", "PLOT"], ["W", "w", "OR", "UNPLOT"], ["E", "e", "", "REM"], ["R", "r", "", "RUN"], ["T", "t", "", "RAND"],
     ["Y", "y", "", "RETURN"], ["U", "u", "$", "IF"], ["I", "i", "(", "INPUT"], ["O", "o", ")", "POKE"], ["P", "p", QUOTE, "PRINT"]],
    [["A", "a", "STOP", "NEW"], ["S", "s", "LPRINT", "SAVE"], ["D", "d", "SLOW", "DIM"], ["F", "f", "FAST", "FOR"], ["G", "g", "LLIST", "GOTO"],
     ["H", "h", "**", "GOSUB"], ["J", "j", "-", "LOAD"], ["K", "k", "+", "LIST"], ["L", "l", "=", "LET"], ["ENTER", "return", "", ""]],
    [["SHIFT", "shift", "", ""], ["Z", "z", ":", "COPY"], ["X", "x", ";", "CLEAR"], ["C", "c", "?", "CONT"], ["V", "v", "/", "CLS"],
     ["B", "b", "*", "SCROLL"], ["N", "n", "<", "NEXT"], ["M", "m", ">", "PAUSE"], [".", ".", ",", ""], ["SPACE", "space", "£", ""]]
]
const BUTTONS = [["KBD", ""], ["BREAK", "escape"], ["MENU", ""]]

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

## The rectangle of key `n` of row `row` (1 to 4, ten to a row), and of button `n` of row 5 (three).
func keyRect(row, n)
    var h = keyH()
    var top = visibleH() - keyboardHeight()
    var left = safeLeft()
    var width = W - left - safeRight()
    if row == 5 then
        var cell = width / 3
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
    for n = 1, 3 do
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
        label(legend, x + w - 2, y + h * 0.17, small, Color(1, 0.8, 0.4), "right")
    end
end

func drawKeyboard()
    for row = 1, 4 do
        for n = 1, 10 do
            var k = KEYS[row][n]
            var x, y, w, h = keyRect(row, n)
            drawTouchKey(x, y, w, h, k[1], k[3], k[4], k[2] == "shift" and shiftLatched)
        end
    end
    for n = 1, 3 do
        var x, y, w, h = keyRect(5, n)
        drawTouchKey(x, y, w, h, BUTTONS[n][1], "", "", false)
    end
end

## ── The layout ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The keys of the screen are drawn: a touch screen, no system keyboard up, and the keys not put away.
func keysOut()
    return touchSeen and not keyboardUp() and not keysCollapsed()
end

## The picture's place: as large as the area above the keys allows, the pixels all the same size, in the middle.
func pictureRect()
    var room = visibleH()
    if keysOut() then
        room -= keyboardHeight()
    end
    var s = math.min(W / (PIC_W * 8), room / vidLines)
    var w = PIC_W * 8 * s
    var h = vidLines * s
    return (W - w) / 2, (room - h) / 2, w, h
end

func draw()
    gfx.clear(Color(0.12))
    if problem <> nil then
        label("OLLIN ZX81", CX, 90, 32, palette.WHITE, "center")
        label("{problem}", CX, 230, 14, palette.RED, "center")
        label("press return or touch the screen for the menu", CX, 280, 14, palette.GRAY, "center")
        return
    end
    if inMenu then
        var hint = "up and down, then return - or touch a line"
        if isMemoryEntry(choice) then
            hint = "return or a touch: the next size; left and right: either way"
        end
        drawChoices("OLLIN ZX81", "choose a program", choiceLabels(entries), choice, hint, choiceGroups(entries))
        return
    end
    renderPicture()
    var x, y, w, h = pictureRect()
    image.draw(vidImage, x, y, w, h)
    drawSpeed(W - 4)
    if elapsedTime < noticeUntil then
        label(notice, CX, y + 14, 15, Color(0.8, 0.4, 0), "center")
    end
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

## A tap or a click: it chooses an entry of the menu, or leaves an error for the menu. A touch on a single finger comes as a touch and as a click
## both, in the same frame: the second would act on the screen the first has just brought up, so it is ignored.
func tap(x, y)
    if elapsedTime == changedAt then
        return
    end
    if problem <> nil then
        backToMenu()
    elseif inMenu then
        var i = choiceAt(x, y, #entries, choiceGroups(entries))
        if i <> nil then
            choice = i
            if isMemoryEntry(i) then
                changeMemory(1)
            else
                startProgram(i)
            end
        end
    end
end

## A press on the machine's screen: a key holds its key while it is down (with SHIFT if that was touched first), SHIFT latches, the buttons act; anything
## else raises the system keyboard.
func press(id, x, y)
    if inMenu or problem <> nil then
        tap(x, y)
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
        else
            holding[id] = [k[2], false]
            pressKey(k[2], true)
        end
    elseif k[2] == "shift" then
        shiftLatched = not shiftLatched
    else
        holding[id] = [k[2], shiftLatched]
        pressKey(k[2], true)
        if shiftLatched then
            pressKey("shift", true)
            shiftLatched = false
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
        holding[id] = nil
    end
end

func keyboard.pressed(key)
    if problem <> nil then
        if key == "return" or key == "escape" then
            backToMenu()
        end
    elseif inMenu then
        var moved = moveChoice(key, choice, #entries)
        if moved <> nil then
            choice = moved
        elseif isMemoryEntry(choice) and (key == "left" or key == "right") then
            changeMemory(key == "right" and 1 or -1)
        elseif key == "return" or key == "space" then
            if isMemoryEntry(choice) then
                changeMemory(1)
            else
                startProgram(choice)
            end
        end
    elseif key == "tab" then
        backToMenu()
    end
end

func keyboard.typed(text)
    if not inMenu and problem == nil then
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
