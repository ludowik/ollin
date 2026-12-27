## An Oric Atmos in Ollin: the 6502, the 6522 VIA, the sound chip, the video chip and the keyboard of the 48 KB machine, running the BASIC 1.1 ROM
## (roms/atmos.rom). This file is the screen, the keyboard and the sound output; README.md says what the other files are, which ROM it runs on and what is
## verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/diskmenu.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/keystick.ol"

const ROM_FILE = "roms/atmos.rom"
const MAX_CYCLES_PER_FRAME = 100000 ## what one frame of the host may run: a slower machine plays in slow motion

const COLORS = [Color(0, 0, 0), Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1), Color(1, 0, 1), Color(0, 1, 1), Color(1, 1, 1)]

global vidImage = nil

## The controls for a touch screen. Upright, under the picture: two rows of keys the system keyboard has not, the one that raises it, F9 and F8, which go back to a snapshot and
## keep one (the same keys of the keyboard), and RESET, which starts over (F10).
const ROWS = [["KBD", "ESC", "CTRL", "DEL", "RET", "MENU", "F9", "F8"], ["<", "^", "v", ">", "SPACE", "CAPS", "RESET"]]
const STRIP_KEYS = {"ESC": "escape", "CTRL": "ctrl", "DEL": "backspace", "RET": "return", "<": "left", "^": "up", "v": "down", ">": "right", "SPACE": "space"}
## Sideways, the same beside the picture, with the joystick in place of the arrows.
const LEFT_BUTTONS = ["ESC", "CTRL", "DEL", "RET", "SPACE", "CAPS"]
const RIGHT_BUTTONS = ["MENU", "RESET", "F9", "F8", "KBD"]

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(entryKey(entries[i]), func()
        powerOn(romBytes, entryBytes(entries[i]), entries[i][2])
        stickSetup(stickOf(entries[i]), RIGHT_BUTTONS, LEFT_BUTTONS, pressStrip)
    end)
end

func setup()
    setupCanvas("Oric Atmos")
    loadBackdrop("menu.jpg")
    requireRom(ROM_FILE, loadRom)
    onActivate = startProgram
    followDisk()
    entries = menuEntries()
    tapeWritten = programSaved
    machineReset()
    startSound(psgRate, psgFeed)
    vidImage = image.create(SCREEN_W, SCREEN_H)
end

func update()
    stickTick()
    keepDiskLeft()
    updateMachine(MAX_CYCLES_PER_FRAME)
end

## The picture

func paintLine(x, y, w, h, colour)
    gfx.fill(COLORS[colour + 1])
    gfx.rect(x, y, w, h)
end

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
    for row = 1, 2 do
        for n, r in stripRow(row) do
            var name = ROWS[row][n]
            drawTouchKey(r.x, r.y, r.w, r.h, name, "", "", fingerOn(STRIP_KEYS[name]), nil)
        end
    end
end

## The picture's place: as large as the area above the controls allows, the pixels all the same size, in the middle.
func pictureRect()
    return stickPicture(SCREEN_W, SCREEN_H, roomAbove(2 * stripHeight() + 10))
end

func draw()
    if drawFront("Oric Atmos", inMenu and entryHint(entries[choice]) or nil) then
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
    drawControls(x, y, w, drawStrip, "type on the keyboard; F2 is the caps lock; F8 and F9 keep and go back to a snapshot; F10 starts over; tab is the program menu")
end

## The inputs

func pressStrip(id, name)
    if name <> "CAPS" then
        pressButton(id, name, STRIP_KEYS[name])
    elseif firstThisFrame("caps") then
        toggleCaps()
    end
end

## A press on the machine's screen: a button of the strip holds its key while it is down, the others act; anything else raises the system keyboard.
func press(id, x, y)
    if stickPress(id, x, y) then
        return
    end
    var b = keyPressed(x, y, buttonAt)
    if b <> nil then
        pressStrip(id, b)
    end
end

func keyboard.pressed(key)
    if not forgetKey(key) and not shellKey(key, ["tab"]) and key == "f2" then
        toggleCaps()
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, stickRelease, padMove)
followTyping(hostType)
