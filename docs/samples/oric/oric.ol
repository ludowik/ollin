## An Oric Atmos in Ollin: the 6502, the 6522 VIA, the sound chip, the video chip and the keyboard of the 48 KB machine, running the BASIC 1.1 ROM
## (atmos.rom). This file is the screen, the keyboard and the sound output; README.md says what the other files are, which ROM it runs on and what is
## verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"

const ROM_FILE = "atmos.rom"
const MAX_CYCLES_PER_FRAME = 100000 ## what one frame of the host may run: a slower machine plays in slow motion

const COLORS = [Color(0, 0, 0), Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1), Color(1, 0, 1), Color(0, 1, 1), Color(1, 1, 1)]

global romBytes = nil
global audioOut = nil
global vidImage = nil
global touchSeen = false
global holding = {}                 ## finger -> the button it holds

func keepRom(bytes)
    romBytes = bytes
    loadRom(bytes)
end

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    try
        var tape = nil
        if entries[i][4] <> nil then
            tape = savedTape(entries[i][4])
            if tape == nil then
                throw "the program {entries[i][4]} cannot be read"
            end
        elseif entries[i][2] <> "" then
            tape = file.read(entries[i][2])
        end
        powerOn(romBytes, tape)
        quickOpen(entries[i][1])
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

## A CSAVE of the machine is complete: the program is kept, and the menu lists it from now on. A failure to keep it (a full storage) is told, not fatal.
func programSaved(name, bytes)
    try
        saveTape(name, bytes)
        entries = menuEntries()
        showNotice("saved {name}")
    catch e
        showNotice("could not save {name}")
    end
end

func setup()
    setupCanvas("Ollin Oric")
    gfx.antialias(false)
    requireFile(ROM_FILE, keepRom)
    onActivate = startProgram
    snapshotSave = quickSave
    snapshotLoad = quickLoad
    entries = menuEntries()
    tapeLibrary = savedTape
    tapeWritten = programSaved
    machineReset()
    audioOut = sound.stream(psgRate)
    audioOut.start()
    afterRun = func() psgFeed(audioOut) end
    vidImage = image.create(SCREEN_W, SCREEN_H)
end

func update()
    if not playing() then
        speedReset()
        return
    end
    runMachine(frameBudget(MAX_CYCLES_PER_FRAME))
end

## ── The picture ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

func paintLine(x, y, w, h, colour)
    gfx.fill(COLORS[colour + 1])
    gfx.rect(x, y, w, h)
end

## The controls for a touch screen, under the picture: two rows of keys the system keyboard has not, the one that raises it, and F9 and F8, which go back to a snapshot and
## keep one (the same keys of the keyboard).
const ROW1 = [["KBD", ""], ["ESC", "escape"], ["CTRL", "ctrl"], ["DEL", "backspace"], ["RET", "return"], ["MENU", ""], ["F9", ""], ["F8", ""]]
const ROW2 = [["<", "left"], ["^", "up"], ["v", "down"], [">", "right"], ["SPACE", "space"], ["CAPS", ""]]
const ROWS = [ROW1, ROW2]

func stripHeight()
    return math.clamp(SIZE * 0.1, 40, 56)
end

## The rectangle of button `n` of row `row` (1 or 2): the row shares the width.
func buttonRect(row, n)
    var left = safeLeft()
    var cell = (W - left - safeRight()) / #ROWS[row]
    var h = stripHeight()
    return left + (n - 1) * cell + 2, visibleH() - (3 - row) * h - 4, cell - 4, h - 4
end

func buttonAt(x, y)
    if keyboardUp() or keysCollapsed() then
        return nil
    end
    for row = 1, 2 do
        for n = 1, #ROWS[row] do
            if inRect(x, y, rectOf(buttonRect(row, n))) then
                return ROWS[row][n]
            end
        end
    end
    return nil
end

func drawStrip()
    for row = 1, 2 do
        for n = 1, #ROWS[row] do
            var bx, by, bw, bh = buttonRect(row, n)
            var down = ROWS[row][n][2] <> "" and holding.values().has(ROWS[row][n][2])
            gfx.strokeSize(1)
            gfx.fill(down and Color(0.3) or Color(0.1))
            gfx.stroke(Color(0.5))
            gfx.rect(bx, by, bw, bh, 8)
            gfx.noStroke()
            label(ROWS[row][n][1], bx + bw / 2, by + bh / 2, 15, Color(0.85), "center")
        end
    end
end

## The picture's place: as large as the area above the controls allows, the pixels all the same size, in the middle.
func pictureRect()
    var room = visibleH()
    if touchSeen and not keyboardUp() and not keysCollapsed() then
        room -= 2 * stripHeight() + 10
    end
    var s = math.min(W / SCREEN_W, room / SCREEN_H)
    var w = SCREEN_W * s
    var h = SCREEN_H * s
    return (W - w) / 2, (room - h) / 2, w, h
end

func draw()
    gfx.clear(palette.BLACK)
    if problem <> nil then
        drawProblem("OLLIN ORIC")
        return
    end
    if inMenu then
        var hint = "up and down, then return - or touch a line"
        if entries[choice][4] <> nil then
            hint = "delete forgets the saved program"
        end
        drawMenu("OLLIN ORIC", "choose a program", hint)
        return
    end
    if ulaDirty() then
        image.beginDraw(vidImage)
        gfx.noStroke()
        ulaRender(paintLine)
        image.endDraw()
    end
    var x, y, w, h = pictureRect()
    image.draw(vidImage, x, y, w, h)
    drawSpeed(W - 4)
    drawNotice(y, Color(1, 0.8, 0.2))
    if touchSeen and not keyboardUp() then
        drawHideKeys()
        if not keysCollapsed() then
            drawStrip()
        end
    elseif elapsedTime < 8 then
        label("type on the keyboard; F2 is the caps lock, F8 and F9 keep and go back to a snapshot, tab the program menu", CX, H - 16, 13, Color(1, 0.5), "center")
    end
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A press on the machine's screen: a button of the strip holds its key while it is down, the others act; anything else raises the system keyboard.
func press(id, x, y)
    if menuTap(x, y) then
        return
    end
    if touchSeen and not keyboardUp() and hideKeysAt(x, y) then
        hideKeysToggle()
        return
    end
    var b = touchSeen and buttonAt(x, y) or nil
    if b == nil then
        if keyboard.show then
            keyboard.show()
        end
        return
    end
    if b[1] == "KBD" then
        keyboard.show()
    elseif b[1] == "MENU" then
        backToMenu()
    elseif b[1] == "CAPS" then
        if firstThisFrame("caps") then
            toggleCaps()
        end
    elseif b[1] == "F8" then
        takeSnapshot()
    elseif b[1] == "F9" then
        goBackToSnapshot()
    else
        holding[id] = b[2]
        pressKey(b[2], true)
    end
end

func release(id)
    var name = holding[id]
    if name <> nil then
        pressKey(name, false)
        holding[id] = nil
    end
end

func keyboard.pressed(key)
    if choosing() and (key == "delete" or key == "backspace") and entries[choice][4] <> nil then
        forgetTape(entries[choice][4])
        entries = menuEntries()
        choice = math.min(choice, #entries)
    elseif not menuKey(key, ["tab"]) then
        if key == "f2" then
            toggleCaps()
        else
            snapshotKey(key)
        end
    end
end

func keyboard.typed(text)
    if playing() then
        typeText(text)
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
