## A Game Boy in Ollin: the SM83 processor, the picture chip, the sound chip, the timers and the cartridges' circuits, running the games of a choice of the No-Intro set (library.ol)
## behind a boot ROM of our own. This file is the screen, the keys and the sound output; README.md says what the other files are, what is checked and what is not.

import "session.ol"
import "programs.ol"
import "touchpad.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"

const MAX_CYCLES_PER_FRAME = 140000     ## what one frame of the host may run (two frames of the console): a slower machine plays in slow motion

## What the host's keys hold: [key, button].
const HOST_KEYS = [["right", PAD_RIGHT], ["left", PAD_LEFT], ["up", PAD_UP], ["down", PAD_DOWN], ["c", PAD_A], ["x", PAD_B], ["backspace", PAD_SELECT], ["return", PAD_START]]
## The same for a game controller, whose lower button is B as on the console.
const HOST_PAD = [["a", PAD_B], ["b", PAD_A], ["x", PAD_B], ["y", PAD_A], ["select", PAD_SELECT], ["start", PAD_START]]

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(entryKey(entries[i]), func()
        powerOn(file.read(entries[i][2]), entryKey(entries[i]), bootWanted())
        padReset()
    end)
end

## Once the machine runs, the first letter of a button of the program's row acts as the button does; whether `key` was one of them. Fast forward is not: it is held (`fastKeys`).
func buttonKey(key)
    for name in SHELL_BUTTONS do
        if name <> "FAST" and name.lower().startsWith(key) then
            shellButton(name, "key")
            return true
        end
    end
    return false
end

func setup()
    setupCanvas("Nintendo Game Boy")
    onActivate = startProgram
    onRestored = padReset
    fastKeys.push("f")
    gameSaved = hasGameSave
    snapshotOutdated = savedSinceQuick
    bootRom = file.read("roms/boot.rom")
    openMenu(menuEntries)
    vidImage = image.create(PIC_W, PIC_H)
    renderLcd()
    startSound(APU_RATE, machineAudio)
end

## The player goes straight to the game, with the keys that are down not yet its own, nor the tap: the engine gives a finger twice in an image, as the mouse and as
## a touch (`problemTap`).
func cutBoot()
    skipBoot()
    changedAt = elapsedTime
    holdOff()
end

## Once a frame: the buttons are what the host's keys, its game controller and the fingers hold together.
func buttonsTick()
    var pad = stickToMask(controllerDirs())
    for button in HOST_PAD do
        if hostButtonHeld(button[1]) then
            pad = pad | button[2]
        end
    end
    machineButtons(touchMask | pad | hostMask(HOST_KEYS))
end

func update()
    if updateMachine(MAX_CYCLES_PER_FRAME, buttonsTick) then
        keepRam(deltaTime)
    else
        flushRam()
    end
end

func draw()
    if drawFront() then
        return
    end
    var x, y, w, h = fitPicture(PIC_W, PIC_H, if touchSeen then padLayout().pic else nil)
    image.draw(vidImage, x, y, w, h)
    drawAround(x, y, w, drawPad, "arrows move; c is A; x is B; return is start; backspace is select; m is the menu; s keeps a snapshot; l goes back to it; p pauses; r starts over; f held goes fast")
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A press the menu did not take: the boot ROM is cut short; the program's own buttons act, and the rest is what the fingers hold.
func press(id, x, y)
    var button = padPress(id, x, y)
    if button <> nil then
        shellButton(button, id)
    elseif booting then
        padRelease(id)
        cutBoot()
    end
end

global lettersForMenu = true    ## the last key went down on the menu: the letter that has just brought it up, and goes on repeating while it is held, does not choose a title

func keyboard.pressed(key)
    lettersForMenu = choosing()
    if playing() and buttonKey(key) then
        return
    end
    if not shellKey(key, ["tab"]) and booting then
        cutBoot()
    end
end

func gamepad.pressed(button)
    if playing() and booting then
        cutBoot()
    end
end

## On the menu a letter or a digit goes to the first title that begins with it.
func keyboard.typed(text)
    if choosing() and lettersForMenu then
        typeAhead(text)
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, padRelease, padMove)
