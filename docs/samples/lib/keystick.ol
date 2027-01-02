## The controls of a touch screen for a machine that has a keyboard (Oric, ZX81, Spectrum, CPC): the joystick, the round buttons and the keypad of firepad.ol hold the keys that the program running is
## played with, and the keys it needs besides are buttons with the name of what they do. On a machine that has its keys on the screen too (touchkeys.ol), KEYS changes from one to the other. The program that
## imports it has emushell.ol too, for the buttons of the shell.
##
## The programs.ol of each machine describes the controls of its programs (`controlsOf`), as a map of:
##   stick    the keys for up, right, down, left and the two round buttons, "" for none; false for a program that has no use for a joystick; ARROW_STICK when it is not there
##   names    what the round buttons say, when it is not the name of their key; "" is a button that is not there
##   buttons  the other buttons, eight at the most, so that they fit beside the picture: [what it says, the key it holds, or the keys together, or a function to call]
##   keypad   true for a program that asks for digits (or yes and no)
##   typed    true for a program that is played by typing: it starts with the keyboard

import "touchkeys.ol"
import "keymatrix.ol"
import "firepad.ol"

const KEY_LABELS = {"": "", "return": "ENTER", "escape": "ESC"}
const TOUCH_KEYPAD = DIGIT_ROWS.concat([["y", "0", "n"]])

global controls = {}            ## those of the program that is running
global stickKeys = ARROW_STICK
global keysBackAt = nil         ## when KEYS was last touched

padWanted = func() return keysHidden end

func stickLabel(i)
    if controls.names <> nil then
        return controls.names[i]
    end
    var key = stickKeys[4 + i]
    return KEY_LABELS[key] or key.upper()
end

## The controls of the program that starts, `own` telling whether the machine has its keys on the screen. The size of the picture comes with each drawing (`stickPicture`).
func stickSetup(described, own)
    controls = described
    stickKeys = controls.stick or ARROW_STICK
    ownSetup()
    keysHidden = not (own and controls.typed)
    ## A machine with its keys on the screen has the digits there: with a KEYPAD too the buttons beside the picture would need a row more.
    var extras = if own then KEY_EXTRAS elseif controls.keypad then ["KEYPAD", "KBD"] else ["KBD"]
    padSetup(4, 3, (controls.buttons or []).map(func(k) return k[1] end), extras, TOUCH_KEYPAD, stickLabel(1), stickLabel(2), controls.stick <> false)
    padReset()
    if controls.typed and not own then
        raiseKeyboard()
    end
end

func raiseKeyboard()
    if touchSeen and keyboard and keyboard.show then
        keyboard.show()
    end
end

## What the button `name` of the program holds or does, nil when it is not one of its own.
func ownKey(name)
    for k in controls.buttons or [] do
        if k[1] == name then
            return k[2]
        end
    end
    return nil
end

padLit = func(name)
    var key = ownKey(name)
    if typeof(key) == "array" then
        return fingerOn(key[#key])
    end
    return typeof(key) == "string" and fingerOn(key)
end

## The buttons of a game controller that are left once it has the joystick and the two round buttons: START begins a game, with the button of the program that says so or with return, and the
## others are the first buttons of the program, in this order.
const START_NAMES = ["START", "PLAY"]
const OWN_BUTTONS = ["x", "y", "select"]
global ownButtons = []          ## [the button of the controller, what it says on the screen, what it holds], for the program that is running
global ownHeld = []             ## those that are down

func ownSetup()
    var own = controls.buttons or []
    var starts = own.filter(func(k) return START_NAMES.has(k[1]) end)
    ownButtons = [["start", "START", if #starts > 0 then starts[1][2] else "return"]]
    for i, k in own.filter(func(k) return not START_NAMES.has(k[1]) end) do
        if i <= #OWN_BUTTONS then
            ownButtons.push([OWN_BUTTONS[i], k[1], k[2]])
        end
    end
end

## Once a frame: the keys of what the fingers and the controller hold are down, and no other.
func stickTick()
    fingerHolds("stick", padKeys(stickKeys))
    for b in ownButtons do
        var name = b[1]
        var down = playing() and hostButtonHeld(name)
        if down == ownHeld.has(name) then
            continue
        end
        if down then
            ownHeld.push(name)
            pressButton("pad {name}", b[2], b[3])
        else
            ownHeld = ownHeld.filter(func(held) return held <> name end)
            fingerUp("pad {name}")
        end
    end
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
    if controls.typed and padHit(x, y) == nil then
        raiseKeyboard()
        return true
    end
    var button = padPress(id, x, y)
    if button == "KEYS" then
        hideKeysToggle()
        padReset()
        keysBackAt = elapsedTime
    elseif button <> nil then
        pressButton(id, button, ownKey(button))
    end
    return true
end

func stickRelease(id)
    fingerUp(id)
    padRelease(id)
end

## The place of the picture: that of `fitBetweenKeys`, or the one the controls leave, with a border of `border` of its own pixels. Gives x, y, width, height and the width of the border.
func stickPicture(picW, picH, room, inset = 0, border = 0)
    if not padShown() then
        var x, y, w, h = fitBetweenKeys(picW, picH, room, inset)
        return x, y, w, h, inset
    end
    padSpec.picW = picW + 2 * border
    padSpec.picH = picH + 2 * border
    var pic = padLayout().pic
    var m = border * pic.s
    return pic.x + m, pic.y + m, pic.w - 2 * m, pic.h - 2 * m, m
end

## What is over and around the picture (at `x`, `y`, `w` wide): the speed, then the controls, the keys (`drawKeys`, for a machine that has them) or, with neither, the help.
func drawControls(x, y, w, drawKeys, help)
    drawOverPicture(y, if padShown() then besidePicture(x, w) else 0)
    if padShown() then
        drawPad()
    elseif keysOut() then
        drawKeys()
    else
        drawHelp(help)
    end
end
