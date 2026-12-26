## An Amstrad CPC 6128 in Ollin: the Z80, the 128 KB, the video chip and the gate array, the sound chip, the keyboard and the joystick, running the machine's own ROM and its BASIC 1.1.
## This file is the screen, the inputs and the sound output; README.md says what the other files are, which ROM it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/diskmenu.ol"
import "../lib/firepad.ol"

const ROM_FILE = "roms/cpc6128.rom"
const MAX_CYCLES_PER_FRAME = 160000     ## what one frame of the host may run: a slower machine plays in slow motion
const SHOWN_H = 2 * PIC_H               ## a line of the television is as high as two of the picture's pixels

const STRIP = ["MENU", "RESET", "F9", "F8", "KEYPAD", "KBD"]
const KEY_BUTTONS = {ESC: "escape", COPY: "f7", DEL: "backspace", SPACE: "space", RETURN: "return"}
const KEY_ROW = ["ESC", "COPY", "DEL", "SPACE", "RETURN"]

global vidImage = nil

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(entryKey(entries[i]), func()
        powerOn(romBytes, entryFile(entries[i]), entryKey(entries[i]), entries[i][4])
        padReset()
    end)
end

func setup()
    setupCanvas("Amstrad CPC 6128")
    loadBackdrop("menu.jpg")
    requireRom(ROM_FILE, loadRoms)
    onActivate = startProgram
    onRestored = padReset
    followDisk()
    padSetup(PIC_W, SHOWN_H, STRIP, KEY_ROW, TOUCH_KEYPAD, "1", "2")
    entries = menuEntries()
    machineReset()
    startSound(psgRate, psgFeed)
    vidImage = image.create(PIC_W, PIC_H)
end

func update()
    keepDiskLeft()
    updateMachine(MAX_CYCLES_PER_FRAME, func() stickTick(touchDirs, touchFire, touchArm, touchKey) end)
end

func renderPicture()
    if pictureReady then
        image.beginPixels(vidImage)
        eachBand(func(codes, runs, row, colours) image.setPixels(vidImage, codes, runs, row, colours) end)
        image.endPixels(vidImage)
    end
end

func draw()
    gfx.clear(palette.BLACK)
    if drawFront("Amstrad CPC 6128", inMenu and diskHint(entryKey(entries[choice])) or nil) then
        return
    end
    renderPicture()
    var x, y, w, h = fitPicture(PIC_W, SHOWN_H, visibleH(), padPicture())
    image.draw(vidImage, x, y, w, h)
    drawPad()
    drawOverPicture(y, besidePicture(x, w))
    if not touchSeen then
        drawHelp("type on the keyboard; in a game the arrows are the joystick, space and alt fire; F10 starts over; tab is the program menu")
    end
end

## The inputs

func press(id, x, y)
    var button = padPress(id, x, y)
    if button == "KBD" then
        keyboard.show()
    elseif button <> nil and KEY_BUTTONS[button] <> nil then
        fingerDown(id, KEY_BUTTONS[button])
    else
        shellButton(button)
    end
end

func release(id)
    padRelease(id)
    fingerUp(id)
end

func keyboard.pressed(key)
    if not forgetKey(key) then
        shellKey(key, ["tab"])
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, release, padMove)
followTyping(hostType)
