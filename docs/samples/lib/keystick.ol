## A joystick for a machine that has a keyboard (Oric, ZX81, Spectrum): once the keys of the screen are put away (touchkeys.ol), the controls of ../lib/firepad.ol take their place, and what the thumb
## and the two round buttons hold is keys of the machine, those that the program running is played with. The program that imports it has emushell.ol too, for the buttons of the shell.

import "touchkeys.ol"
import "keymatrix.ol"
import "firepad.ol"

const STICK_BUTTONS = ["MENU", "RESET", "F9", "F8", "KEYS"]
const BUTTON_NAMES = {"": "FIRE", "return": "ENTER", "escape": "ESC"}

global stickKeys = ARROW_STICK
global keysBackAt = nil         ## when KEYS was last touched

func stickLabel(key)
    return BUTTON_NAMES[key] or key.upper()
end

## The keys of the program that starts. The size of the picture comes with each drawing (`stickPicture`).
func stickSetup(keys)
    stickKeys = keys
    padSetup(4, 3, STICK_BUTTONS, nil, [], stickLabel(keys[5]), stickLabel(keys[6]))
    padSpec.overKeys = true
    padReset()
end

## Once a frame: the keys of what the fingers hold are down, and no other.
func stickTick()
    var names = []
    for i = 1, 4 do
        if (touchDirs & (1 << (i - 1))) <> 0 then
            names.push(stickKeys[i])
        end
    end
    if touchFire then
        names.push(stickKeys[5])
    end
    if touchArm then
        names.push(stickKeys[6])
    end
    fingerHolds("stick", names.filter(func(name) return name <> "" end))
end

## A press while the controls are out: whether it was theirs.
func stickPress(id, x, y)
    ## A touch also comes as the mouse, which would find the keyboard that KEYS has just brought back.
    if keysBackAt == elapsedTime then
        return true
    end
    if not padShown() then
        return false
    end
    var button = padPress(id, x, y)
    if button == "KEYS" then
        hideKeysToggle()
        padReset()
        keysBackAt = elapsedTime
    else
        shellButton(button)
    end
    return true
end

func stickRelease(id)
    fingerUp(id)
    padRelease(id)
end

## The place of the picture: that of `fitClearOfHide`, or the one the controls leave, with a border of `border` of its own pixels. Gives x, y, width, height and the width of the border.
func stickPicture(picW, picH, room, inset = 0, border = 0)
    if not padShown() then
        var x, y, w, h = fitClearOfHide(picW, picH, room, inset)
        return x, y, w, h, inset
    end
    padSpec.picW = picW + 2 * border
    padSpec.picH = picH + 2 * border
    var pic = padLayout().pic
    var m = border * pic.s
    return pic.x + m, pic.y + m, pic.w - 2 * m, pic.h - 2 * m, m
end

## What is over and around the picture (at `x`, `y`, `w` wide): the speed, then the controls, the keys (`drawKeys`) or, with neither, the help.
func drawControls(x, y, w, drawKeys, help)
    drawOverPicture(y, padShown() and besidePicture(x, w) or 0)
    drawHideKeys()
    if padShown() then
        drawPad()
    elseif keysOut() then
        drawKeys()
    else
        drawHelp(help)
    end
end
