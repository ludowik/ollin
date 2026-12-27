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

## `picW` by `picH` is the picture, `strip` the buttons of the foot row and `upper` those of a row above it (nil for none), `keys` the keypad, row by row, and `fire` and `arm` what the two round buttons say.
## A button called KEYPAD opens the keypad.
func padSetup(picW, picH, strip, upper, keys, fire, arm)
    padSpec = {picW: picW, picH: picH, strip: strip, upper: upper, keys: keys, fire: fire, arm: arm}
end

## The rows of a keypad that every machine has.
const DIGIT_ROWS = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

## The controls are there: a touch screen, and no system keyboard, which takes their place.
global padWanted = func() return true end       ## whether the program leaves them their place, for one that has keys there too (keystick.ol)

func padShown()
    return touchSeen and not keyboardUp() and padWanted()
end

global keypadOpen = false
global touchDirs = 0
global touchFire = false
global touchArm = false
global touchKey = nil

## Where everything is, for the area as it is: the picture (x, y, w, h and the scale of a pixel), the joystick (centre and radius), the fire buttons (centre and
## radius), the keys of the keypad, and the row of buttons.
func padLayout()
    var g = thumbLayout(padSpec.picW, padSpec.picH, #padSpec.strip, padSpec.upper <> nil and #padSpec.upper or nil)
    var fire, arm = buttonPair(g, -1)
    var R = g.stick.r
    var kw = math.min(R * 0.66, W * 0.1)
    var keys = []
    for row, names in padSpec.keys do
        for col, name in names do
            keys.push({name: name, rect: rectOf(g.left + (col - 1) * (kw + 4), g.cy - R * 1.1 + (row - 1) * (kw * 0.85 + 4), kw, kw * 0.85)})
        end
    end
    var strip = namedRects(padSpec.strip, g.cells)
    if padSpec.upper <> nil then
        strip = strip.concat(namedRects(padSpec.upper, g.upper))
    end
    return {pic: g.pic, columns: g.columns, stick: g.stick, fire: fire, arm: arm, keys: keys, strip: strip}
end

## What is at the point: ["stick"], ["fire"], ["arm"], ["key", "5"], ["button", "MENU"] or nil.
func padHit(x, y)
    var l = padLayout()
    var name = namedRectAt(l.strip, x, y)
    if name <> nil then
        return ["button", name]
    end
    if inCircle(x, y, l.fire) then
        return ["fire"]
    end
    if inCircle(x, y, l.arm) then
        return ["arm"]
    end
    if keypadOpen then
        name = namedRectAt(l.keys, x, y)
        if name <> nil then
            return ["key", name]
        end
    elseif inStickZone(x, y, l.stick) then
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

## The names among `keys` that the controls hold: `keys` are what stands for up, right, down and left, then for the two buttons ("" for nothing), and a key of the keypad is itself.
func padKeys(keys)
    var held = touchDirs | (touchFire and 16 or 0) | (touchArm and 32 or 0)
    var names = keys.filter(func(name, i) return name <> "" and (held & (1 << (i - 1))) <> 0 end)
    if touchKey <> nil then
        names.push(touchKey)
    end
    return names
end

## Where the picture goes while the controls are there, for `fitPicture` (emushell.ol); nil without them.
func padPicture()
    return padShown() and padLayout().pic or nil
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
    else
        drawStick(l.stick, heldKnob(), base, edge)
    end
    drawRoundButton(l.fire, touchFire, [1, 0.3, 0.2], padSpec.fire, edge)
    drawRoundButton(l.arm, touchArm, [0.3, 0.5, 1], padSpec.arm, edge)
    for b in l.strip do
        drawNamedRect(b, b.name == "KEYPAD" and keypadOpen)
    end
end
