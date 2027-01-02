## The controls on a touch screen of a machine that is played with a joystick and two fire buttons (ColecoVision, CPC): a joystick that follows a thumb, the buttons, a keypad that comes up over the
## joystick, and rows of buttons for the program (the menu, the snapshots, the keypad). Several fingers work at once: one on the joystick, another on a button. What a finger holds is `touchDirs`,
## `touchFire`, `touchArm` and `touchKey`, which the program puts together with the host's keys. The program gives the picture and the names of the buttons to `padSetup`. Imported with a path relative
## to the importing file, "../lib/firepad.ol".
##
## The layout is `thumbLayout`'s (thumbpad.ol): the controls are under the picture or beside it, never over it. The buttons of the program are at the foot, above the home bar, or beside the picture on a low area.

import "area.ol"
import "touchkeys.ol"
import "thumbpad.ol"
import "touchscreen.ol"

global padSpec = nil

## `picW` by `picH` is the picture. The buttons are those of every machine, then `own`, those of the program, and `extras`, the ones that go with the former when they are beside the picture; one called KEYPAD
## opens the keypad `keys`, row by row. `fire` and `arm` are what the two round buttons say, "" for a button that is not there; without a `stick` there is neither them nor the joystick.
func padSetup(picW, picH, own, extras, keys, fire, arm, stick = true)
    padSpec = {picW: picW, picH: picH, upper: own.concat(extras), aside: #extras, keys: keys, fire: fire, arm: arm, stick: stick}
end

## The rows of a keypad that every machine has.
const DIGIT_ROWS = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

## The controls are there: a touch screen, and no system keyboard, which takes their place.
global padWanted = func() return true end       ## whether the program leaves them their place, for one that has keys there too (keystick.ol)

func padShown()
    return touchSeen and not keyboardUp() and padWanted()
end

global padLit = nil             ## function(name): whether a button of the rows is lit, for the program
global keypadOpen = false
global touchDirs = 0
global touchFire = false
global touchArm = false
global touchKey = nil

## Where everything is, for the area as it is: the picture (x, y, w, h and the scale of a pixel), the joystick (centre and radius), the fire buttons (centre and
## radius), the keys of the keypad, and the row of buttons.
func padLayout()
    var g = thumbLayout(padSpec.picW, padSpec.picH, #SHELL_BUTTONS, #padSpec.upper, padSpec.aside)
    var fire, arm = buttonPair(g, -1)
    var R = g.stick.r
    var kw = math.min(R * 0.66, W * 0.1)
    var keys = []
    for row, names in padSpec.keys do
        for col, name in names do
            keys.push({name: name, rect: rectOf(g.left + (col - 1) * (kw + 4), g.cy - R * 1.1 + (row - 1) * (kw * 0.85 + 4), kw, kw * 0.85)})
        end
    end
    var strip = namedRects(SHELL_BUTTONS, g.cells).concat(namedRects(padSpec.upper, g.upper))
    return {pic: g.pic, columns: g.columns, stick: g.stick, fire: fire, arm: arm, keys: keys, strip: strip}
end

func hasFire()
    return padSpec.stick and padSpec.fire <> ""
end

func hasArm()
    return padSpec.stick and padSpec.arm <> ""
end

## What is at the point: ["stick"], ["fire"], ["arm"], ["key", "5"], ["button", "MENU"] or nil.
func padHit(x, y)
    var l = padLayout()
    var name = namedRectAt(l.strip, x, y)
    if name <> nil then
        return ["button", name]
    end
    if hasFire() and inCircle(x, y, l.fire) then
        return ["fire"]
    end
    if hasArm() and inCircle(x, y, l.arm) then
        return ["arm"]
    end
    if keypadOpen then
        name = namedRectAt(l.keys, x, y)
        if name <> nil then
            return ["key", name]
        end
    elseif padSpec.stick and inStickZone(x, y, l.stick) then
        return ["stick"]
    end
    return nil
end

## What the fingers hold, worked out again.
func padSync()
    touchDirs = 0
    touchFire = false
    touchArm = false
    touchKey = nil
    var r = padLayout().stick.r
    for id, h in fingers do
        if h[1] == "stick" then
            touchDirs = touchDirs | stickDirs(h[2], h[3], r)
        elseif h[1] == "fire" then
            touchFire = true
        elseif h[1] == "arm" then
            touchArm = true
        elseif h[1] == "key" then
            touchKey = h[2]
        end
    end
end

## What is held, by the fingers and by a game controller together: the directions, then the two round buttons.
func dirsHeld()
    return touchDirs | controllerDirs()
end

func fireHeld()
    return touchFire or hostButtonHeld("a")
end

func armHeld()
    return touchArm or hostButtonHeld("b")
end

## The names among `keys` that the controls hold: `keys` are what stands for up, right, down and left, then for the two buttons ("" for nothing), and a key of the keypad is itself.
func padKeys(keys)
    var held = dirsHeld() | (if fireHeld() then 16 else 0) | (if armHeld() then 32 else 0)
    var names = keys.filter(func(name, i) return name <> "" and (held & (1 << (i - 1))) <> 0 end)
    if touchKey <> nil then
        names.push(touchKey)
    end
    var digit = controllerDigit()
    if digit <> nil then
        names.push(digit)
    end
    return names
end

## Where the picture goes while the controls are there, for `fitPicture` (emushell.ol); nil without them.
func padPicture()
    return if padShown() then padLayout().pic else nil
end

func padReset()
    fingers = {}
    keypadOpen = false
    padSync()
end

## A finger goes down at (x, y). Returns the button of the rows that it was on, if it was on one that is for the program to act on.
func padPress(id, x, y)
    if not padShown() then
        return nil
    end
    var hit = padHit(x, y)
    if hit == nil then
        return nil
    end
    if hit[1] == "button" then
        if hit[2] == "KEYPAD" then
            if firstThisFrame("keypad") then
                keypadOpen = not keypadOpen
            end
            return nil
        end
        return hit[2]
    end
    if hit[1] == "stick" then
        holdStick(id, x, y, padLayout().stick)
    else
        fingers[id] = hit
    end
    padSync()
    return nil
end

func padMove(id, x, y)
    stickMoved(id, x, y)
end

## ── The drawing ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func drawPad()
    if not padShown() then
        return
    end
    var l = padLayout()
    var edge = Color(1, 1, 1, 0.55)
    var base = Color(0, 0, 0, 0.35)
    if keypadOpen then
        for k in l.keys do
            drawNamedRect(k, touchKey == k.name, k.name.upper())
        end
    elseif padSpec.stick then
        drawStick(l.stick, heldKnob(), base, edge)
    end
    if hasFire() then
        drawRoundButton(l.fire, touchFire, [1, 0.3, 0.2], padSpec.fire, edge)
    end
    if hasArm() then
        drawRoundButton(l.arm, touchArm, [0.3, 0.5, 1], padSpec.arm, edge)
    end
    for b in l.strip do
        drawNamedRect(b, b.name == "KEYPAD" and keypadOpen or (padLit?(b.name) or false))
    end
end
