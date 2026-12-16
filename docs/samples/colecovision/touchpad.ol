## The controllers on a touch screen: a joystick that follows a thumb, the two fire buttons, a keypad that comes up over the joystick, and a row of buttons for the
## program (the menu, the snapshots, the keypad). Several fingers work at once: one on the joystick, another on a button. What a finger holds is `touchDirs`, `touchFire`,
## `touchArm` and `touchKey`, which the program puts together with the host's keys (colecovision.ol).
##
## The layout follows the shape of the area: upright, the picture is at the top at the full width and the controls fill what is under it; held sideways, the picture is
## as large as the height allows, in the middle, and the controls sit over its lower corners. Either way the row of buttons is at the foot, above the home bar.

import "video.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/thumbpad.ol"
import "../lib/touchscreen.ol"

const PAD_KEYS = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "#"]]
const STRIP = ["MENU", "F9", "F8", "KEYPAD"]

global keypadOpen = false
global touchDirs = 0
global touchFire = false
global touchArm = false
global touchKey = nil

## Where everything is, for the area as it is: the picture (x, y, w, h and the scale of a pixel), the joystick (centre and radius), the fire buttons (centre and
## radius), the keys of the keypad, and the row of buttons.
func padLayout()
    var g = thumbLayout(PIC_W, PIC_H, #STRIP, nil)
    var r = g.r
    var R = g.stick.r
    var kw = math.min(R * 0.72, W * 0.1)
    var keys = []
    for row = 1, 4 do
        for col = 1, 3 do
            keys.push({k: PAD_KEYS[row][col], rect: rectOf(g.left + (col - 1) * (kw + 4), g.cy - R * 1.1 + (row - 1) * (kw * 0.85 + 4), kw, kw * 0.85)})
        end
    end
    var strip = []
    for i = 1, #STRIP do
        strip.push({name: STRIP[i], rect: g.cells[i]})
    end
    return {landscape: g.landscape, pic: g.pic, stick: g.stick, fire: {x: g.right - r * 1.1, y: g.cy + r * 0.45, r: r}, arm: {x: g.right - r * 3.3, y: g.cy - r * 0.45, r: r}, keys: keys,
        strip: strip}
end

## What is at the point: ["stick"], ["fire"], ["arm"], ["key", "5"], ["button", "MENU"] or nil.
func padHit(x, y)
    var l = padLayout()
    for b in l.strip do
        if inRect(x, y, b.rect) then
            return ["button", b.name]
        end
    end
    if inCircle(x, y, l.fire) then
        return ["fire"]
    end
    if inCircle(x, y, l.arm) then
        return ["arm"]
    end
    if keypadOpen then
        for k in l.keys do
            if inRect(x, y, k.rect) then
                return ["key", k.k]
            end
        end
    else
        if inStickZone(x, y, l.stick) then
            return ["stick"]
        end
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

func padReset()
    fingers = {}
    keypadOpen = false
    padSync()
end

## A finger goes down at (x, y). Returns the button of the row it was on, if it was on one.
func padPress(id, x, y)
    if not touchSeen then
        return nil
    end
    var hit = padHit(x, y)
    if hit == nil then
        return nil
    end
    if hit[1] == "button" then
        return hit[2]
    end
    if hit[1] == "stick" then
        holdStick(id, x, y, padLayout().stick)
    elseif hit[1] == "key" then
        fingers[id] = ["key", hit[2]]
    else
        fingers[id] = [hit[1]]
    end
    padSync()
    return nil
end

func padMove(id, x, y)
    var h = fingers[id]
    if h <> nil and h[1] == "stick" then
        holdStick(id, x, y, padLayout().stick)
        padSync()
    end
end

func padRelease(id)
    if liftFinger(id) then
        padSync()
    end
end

## ── The drawing ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func drawPad()
    if not touchSeen then
        return
    end
    var l = padLayout()
    var edge = Color(1, 1, 1, 0.55)
    var base = Color(0, 0, 0, 0.35)
    if keypadOpen then
        for k in l.keys do
            var held = touchKey == k.k
            drawTouchKey(k.rect.x, k.rect.y, k.rect.w, k.rect.h, k.k, "", "", held, edge)
        end
    else
        drawStick(l.stick, heldKnob(), base, edge)
    end
    drawRoundButton(l.fire, touchFire, [1, 0.3, 0.2], "L", edge)
    drawRoundButton(l.arm, touchArm, [0.3, 0.5, 1], "R", edge)
    for b in l.strip do
        var lit = b.name == "KEYPAD" and keypadOpen
        drawTouchKey(b.rect.x, b.rect.y, b.rect.w, b.rect.h, b.name, "", "", lit, edge)
    end
end
