## An Oric Atmos in Ollin: the 6502, the 6522 VIA, the sound chip, the video chip and the keyboard of the 48 KB machine, running the BASIC 1.1 ROM
## (roms/atmos.rom). This file is the screen, the keyboard and the sound output; README.md says what the other files are, which ROM it runs on and what is
## verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/diskmenu.ol"
import "../lib/tapemenu.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/keystick.ol"

const ROM_FILE = "roms/atmos.rom"
const MAX_CYCLES_PER_FRAME = 100000 ## what one frame of the host may run: a slower machine plays in slow motion

const COLORS = [Color(0, 0, 0), Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1), Color(1, 0, 1), Color(0, 1, 1), Color(1, 1, 1)]

global vidImage = nil

## The buttons of a touch screen: those of every machine, and the keys that the system keyboard has not. Upright they are rows under the picture, from the foot up; sideways the first two are on
## both sides of it, with the joystick in place of the arrows.
const FOOT_BUTTONS = SHELL_BUTTONS.concat(["CAPS", "KBD"])
const KEY_BUTTONS = ["ESC", "DEL", "SPACE", "RETURN", "CTRL"]
const ROWS = [FOOT_BUTTONS, ["<", "^", "v", ">"], KEY_BUTTONS]
const STRIP_KEYS = {"ESC": "escape", "CTRL": "ctrl", "DEL": "backspace", "RETURN": "return", "<": "left", "^": "up", "v": "down", ">": "right", "SPACE": "space"}

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(entryKey(entries[i]), func()
        powerOn(romBytes, entryBytes(entries[i]), entries[i][2])
        stickSetup(stickOf(entries[i]), FOOT_BUTTONS, KEY_BUTTONS, pressStrip)
    end)
end

func setup()
    setupCanvas("Oric Atmos")
    requireRom(ROM_FILE, loadRom)
    onActivate = startProgram
    followDisk()
    openMenu(menuEntries)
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

## The buttons of all the rows, as `namedRects`.
func stripButtons()
    var list = []
    for up, names in ROWS do
        list = list.concat(namedRects(names, up == 1 and footRow(#names) or wideRow(#names, up - 1)))
    end
    return list
end

func buttonAt(x, y)
    return namedRectAt(stripButtons(), x, y)
end

func drawStrip()
    for b in stripButtons() do
        drawNamedRect(b, fingerOn(STRIP_KEYS[b.name]))
    end
end

## The picture's place: as large as the area above the controls allows, the pixels all the same size, in the middle.
func pictureRect()
    return stickPicture(SCREEN_W, SCREEN_H, roomAbove(#ROWS * footHeight()))
end

func draw()
    if drawFront() then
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
    if not shellKey(key, ["tab"]) and key == "f2" then
        toggleCaps()
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, stickRelease, padMove)
followTyping(hostType)
