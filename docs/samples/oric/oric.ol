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

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(entryKey(entries[i]), func()
        powerOn(romBytes, entryBytes(entries[i]), entries[i][2])
        stickSetup(controlsOf(entries[i]), false)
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
    var x, y, w, h = stickPicture(SCREEN_W, SCREEN_H, pictureRoom())
    image.draw(vidImage, x, y, w, h)
    drawControls(x, y, w, nil, "type on the keyboard; F2 is the caps lock; F8 and F9 keep and go back to a snapshot; F10 starts over; tab is the program menu")
end

## The inputs

func press(id, x, y)
    stickPress(id, x, y)
end

func keyboard.pressed(key)
    if not shellKey(key, ["tab"]) and key == "f2" then
        toggleCaps()
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, stickRelease, padMove)
followTyping(hostType)
