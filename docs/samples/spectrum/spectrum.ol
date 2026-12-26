## A Sinclair ZX Spectrum 48K in Ollin: the Z80, the memory, the keyboard, the loudspeaker and the video chip's timing run the machine's own 16 KB ROM, with its BASIC.
## This file is the screen, the keyboard and the menu; README.md says what the other files are, which ROM it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/tapemenu.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/keystick.ol"

const ROM_FILE = "roms/spectrum.rom"
const MAX_CYCLES_PER_FRAME = 140000     ## what one frame of the host may run: a slower machine plays in slow motion

global vidImage = nil

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(entryKey(entries[i]), func()
        var tape, snapshot = entryMedia(entries[i])
        powerOn(romBytes, tape, snapshot)
        stickSetup(stickOf(entries[i]))
    end)
end

func setup()
    setupCanvas("Sinclair ZX Spectrum")
    loadBackdrop("menu.jpg")
    requireRom(ROM_FILE, loadRom)
    onActivate = startProgram
    entries = menuEntries()
    tapeWritten = programSaved
    machineReset()
    startSound(AUDIO_RATE, func(stream) beeperFeed(stream, totalCycles) end)
    vidImage = image.create(256, 192)
end

func update()
    stickTick()
    kempston = kempstonOf(touchDirs, touchFire)
    updateMachine(MAX_CYCLES_PER_FRAME)
end

## The picture

## A cell of the picture: its paper, then the runs of ink over it.
func paintCell(cell, x, y, paper, ink)
    gfx.fill(COLOURS[paper])
    gfx.rect(x, y, 8, 8)
    gfx.fill(COLOURS[ink])
    for line = 0, 7 do
        var v = mem[cellAddr(cell, line) + 1]
        if v <> 0 then
            drawRuns(RUNS[v + 1], x, y + line)
        end
    end
end

func renderPicture()
    if pictureDirty() then
        image.beginDraw(vidImage)
        gfx.noStroke()
        pictureRender(paintCell)
        image.endDraw()
    end
end

## The keyboard for a touch screen

const KEYS = touchKeys("symbol", {"return": "ENTER", "shift": "CAPS", "symbol": "SYM"}, {})
## The buttons of the last row: [what is written on it, the key it holds, a small word over it]. F8 and F9 are the keys of the host that keep and bring back a snapshot.
const BUTTONS = [["KBD", "", ""], ["BREAK", "escape", ""], ["MENU", "", ""], ["RESET", "", ""], ["F8", "", "snapshot"], ["F9", "", "go back"]]

## The layout

## The picture's place: as large as the area above the keys allows, with room around it for the border, the pixels all the same size, in the middle.
## The border colour is the machine's: it fills a band round the picture, whose width comes last, and not the whole screen.
const STICK_BORDER = 10         ## that band beside the joystick, in pixels of the machine
func pictureRect()
    return stickPicture(256, 192, roomHeight(), math.min(W, roomHeight()) * 0.05, STICK_BORDER)
end

## The height the picture may use: the area, less the keys of the screen when they are out.
func roomHeight()
    return roomAbove(keyboardHeight())
end

func draw()
    if drawFront("Sinclair ZX Spectrum", savedHint(entries[choice])) then
        return
    end
    renderPicture()
    var x, y, w, h, m = pictureRect()
    gfx.noStroke()
    gfx.fill(COLOURS[border + 1])
    gfx.rect(x - m, y - m, w + 2 * m, h + 2 * m)
    image.draw(vidImage, x, y, w, h)
    drawControls(x - m, y, w + 2 * m, func() drawKeyboard(KEYS, BUTTONS, Color(1, 0.5, 0.4)) end, "type on the keyboard (P is PRINT); F10 starts over; tab is the program menu")
end

## The inputs

func press(id, x, y)
    if stickPress(id, x, y) then
        return
    end
    pressKeyboard(id, x, y, KEYS, BUTTONS, ["shift", "symbol"])
end

func keyboard.pressed(key)
    if not forgetKey(key) then
        shellKey(key, ["tab"])
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, stickRelease, padMove)
followTyping(hostType)
