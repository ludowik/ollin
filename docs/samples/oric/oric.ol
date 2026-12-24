## An Oric Atmos in Ollin: the 6502, the 6522 VIA, the sound chip, the video chip and the keyboard of the 48 KB machine, running the BASIC 1.1 ROM
## (atmos.rom). This file is the screen, the keyboard and the sound output; README.md says what the other files are, which ROM it runs on and what is
## verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"

const ROM_FILE = "roms/atmos.rom"
const MAX_CYCLES_PER_FRAME = 100000 ## what one frame of the host may run: a slower machine plays in slow motion

const COLORS = [Color(0, 0, 0), Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1), Color(1, 0, 1), Color(0, 1, 1), Color(1, 1, 1)]

global romBytes = nil
global audioOut = nil
global vidImage = nil
global holding = {}                 ## finger -> the button it holds

func keepRom(bytes)
    romBytes = bytes
    loadRom(bytes)
end

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(func()
        powerOn(romBytes, entryBytes(entries[i]), entries[i][2])
        quickOpen(entries[i][1])
    end)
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

## The program has written on its disk (session.ol).
func diskSaved(ok)
    showNotice(ok and "game saved" or "could not keep the saved game")
end

func setup()
    setupCanvas("Ollin Oric")
    loadBackdrop("menu.jpg")
    gfx.antialias(false)
    requireFile(ROM_FILE, keepRom)
    onActivate = startProgram
    snapshotSave = quickSave
    snapshotLoad = quickLoad
    snapshotOutdated = savedSinceQuick
    diskKept = diskSaved
    entries = menuEntries()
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

## The picture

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

## The rectangles of the buttons of row `row` (1 or 2), which share the width.
func stripRow(row)
    var h = stripHeight()
    return rowOf(safeLeft() + 2, visibleH() - (3 - row) * h - 4, W - safeLeft() - safeRight() - 4, h - 4, #ROWS[row], 4)
end

func buttonAt(x, y)
    for row = 1, 2 do
        var n = rectIndexAt(stripRow(row), x, y)
        if n <> nil then
            return ROWS[row][n]
        end
    end
    return nil
end

func drawStrip()
    var held = holding.values()
    for row = 1, 2 do
        for n, r in stripRow(row) do
            var key = ROWS[row][n]
            drawTouchKey(r.x, r.y, r.w, r.h, key[1], "", "", key[2] <> "" and held.has(key[2]), nil)
        end
    end
end

## The picture's place: as large as the area above the controls allows, the pixels all the same size, in the middle.
func pictureRect()
    var room = visibleH()
    if keysOut() then
        room -= 2 * stripHeight() + 10
    end
    return fitClearOfHide(SCREEN_W, SCREEN_H, room)
end

func draw()
    gfx.clear(palette.BLACK)
    if drawFront("OLLIN ORIC", inMenu and entryHint(entries[choice]) or nil) then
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
    drawOverPicture(y)
    drawHideKeys()
    if keysOut() then
        drawStrip()
    else
        drawHelp("type on the keyboard; F2 is the caps lock; F8 and F9 keep and go back to a snapshot; tab is the program menu")
    end
end

## The inputs

## A press on the machine's screen: a button of the strip holds its key while it is down, the others act; anything else raises the system keyboard.
func press(id, x, y)
    var b = keyPressed(x, y, buttonAt)
    if b == nil then
        return
    end
    if b[1] == "KBD" then
        keyboard.show()
    elseif b[1] == "CAPS" then
        if firstThisFrame("caps") then
            toggleCaps()
        end
    elseif not shellButton(b[1]) then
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
    if choosing() and (key == "delete" or key == "backspace") then
        forgetEntry(entries[choice])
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
        hostType(text)
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, release, nil)
