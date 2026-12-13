## A Sinclair ZX81 in Ollin: the Z80, the memory, the keyboard and the video (which the processor makes itself) run the machine's own 8 KB ROM, with its BASIC.
## This file is the screen, the keyboard and the menu; README.md says what the other files are, which ROM it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/bitruns.ol"

const ROM_FILE = "zx81.rom"
const MAX_CYCLES_PER_FRAME = 130000     ## what one frame of the host may run: a slower machine plays in slow motion
const BOOT_CYCLES = 400000              ## while the machine boots, which takes 2 million T-states, it runs faster than it would

const PAPER = Color(0.93)
const INK = Color(0.05)

global romBytes = nil
global vidImage = nil
global touchSeen = false
global vidLines = 0                 ## the lines of the picture that `vidImage` holds: the 192 of the ROM's 24 rows, or more when the program draws more
global shiftLatched = false         ## SHIFT of the touch keyboard was touched: the next key goes with it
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
    ramKb = ramSizeAfter(ramKb, step)
    data.set(MEMORY_KEY, ramKb)
    refreshEntries()
    changedAt = elapsedTime
end

func keepRom(bytes)
    romBytes = bytes
    loadRom(bytes)
end

## What choosing a line of the menu does: the memory line changes the memory, any other starts its program.
func activate(i)
    if isMemoryEntry(i) then
        changeMemory(1)
    else
        startProgram(i)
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
        quickOpen("{entries[i][1]} {ramKb}K")
        inMenu = false
        shiftLatched = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

func setup()
    setupCanvas("Ollin ZX81")
    gfx.antialias(false)
    requireFile(ROM_FILE, keepRom)
    onActivate = activate
    snapshotSave = quickSave
    snapshotLoad = quickLoad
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

## For each value of the 8 pixels of a byte (the leftmost is bit 7), the runs of ink: x1, w1, x2, w2...
const RUNS = bitRuns(8)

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
## The buttons of the last row: [what is written on it, the key it holds, a small word over it]; F9 and F8 go back to a snapshot and keep one (the same keys of the keyboard).
const BUTTONS = [["KBD", "", ""], ["BREAK", "escape", ""], ["MENU", "", ""], ["F9", "", ""], ["F8", "", ""]]

func keyLit(k)
    return k[2] == "shift" and shiftLatched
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
        drawProblem("OLLIN ZX81")
        return
    end
    if inMenu then
        var hint = "up and down, then return - or touch a line"
        if isMemoryEntry(choice) then
            hint = "return or a touch: the next size; left and right: either way"
        end
        drawMenu("OLLIN ZX81", "choose a program", hint)
        return
    end
    renderPicture()
    var x, y, w, h = pictureRect()
    image.draw(vidImage, x, y, w, h)
    drawSpeed(W - 4)
    drawNotice(y, Color(0.8, 0.4, 0))
    if touchSeen and not keyboardUp() then
        drawHideKeys()
    end
    if keysOut() then
        drawKeyboard(KEYS, BUTTONS, keyLit, Color(1, 0.8, 0.4))
    elseif elapsedTime < 8 then
        label("type on the keyboard (P is PRINT); tab is the program menu", CX, H - 16, 13, Color(1, 0.5), "center")
    end
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A press on the machine's screen: a key holds its key while it is down (with SHIFT if that was touched first), SHIFT latches, the buttons act; anything
## else raises the system keyboard.
func press(id, x, y)
    if menuTap(x, y) then
        return
    end
    if touchSeen and not keyboardUp() and hideKeysAt(x, y) then
        hideKeysToggle()
        return
    end
    var hit = keysOut() and keyAt(KEYS, BUTTONS, x, y) or nil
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
        elseif not shellButton(k[1]) then
            holding[id] = [k[2], false]
            pressKey(k[2], true)
        end
    elseif k[2] == "shift" then
        if firstThisFrame("shift") then
            shiftLatched = not shiftLatched
        end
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
    if choosing() and isMemoryEntry(choice) and (key == "left" or key == "right") then
        changeMemory(key == "right" and 1 or -1)
    elseif not menuKey(key, ["tab"]) then
        snapshotKey(key)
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
