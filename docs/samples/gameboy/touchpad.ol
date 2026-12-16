## The controls on a touch screen: a direction pad that follows a thumb, the A and B buttons, a row at the foot for Select and Start and a row above it for the program (the menu, the snapshots, pause, start over, fast forward).
## Several fingers work at once, and a finger that slides from A to B lets go of one and holds the other. What the fingers hold is `touchMask`, in the bits of `machineButtons`.
##
## The layout follows the shape of the area: upright, the picture is at the top at the full width and the controls fill what is under it; held sideways, the picture is as large as
## the height allows, in the middle, and the controls sit over its lower corners. Either way the row of buttons is at the foot, above the home bar.

import "machine.ol"
import "video.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/thumbpad.ol"
import "../lib/touchscreen.ol"

const SAVE_BUTTON = "SAVE"      ## what the buttons that keep a snapshot and go back to it say (the program tells the shell: saveLabel and loadLabel)
const LOAD_BUTTON = "LOAD"
const STRIP = ["SELECT", "START"]
const UPPER = ["MENU", LOAD_BUTTON, SAVE_BUTTON, "PAUSE", "RESET", "FAST"]
const STRIP_MASK = {SELECT: PAD_SELECT, START: PAD_START}      ## the buttons that the console has: the others are the program's

const BUTTON_RGB = [0.8, 0.2, 0.3]
const ZONE_LEAST = 190         ## upright, the room under the picture for the pad and the buttons is at least this (less on a short area), even if the picture must be smaller than the width allows

global touchMask = 0
global touchFast = false       ## a finger is on the fast forward button
global paused = false          ## the machine is stopped (by the button or the key): the picture stays, and the button is lit

## Where everything is, for the area as it is: the picture (x, y, w, h and the scale of a pixel), the direction pad (centre and radius), the A and B buttons (centre and
## radius) and the buttons, the foot row first.
func padLayout()
    var g = thumbLayout(PIC_W, PIC_H, #STRIP, ZONE_LEAST, #UPPER)
    var r = g.r
    var strip = []
    for i = 1, #STRIP do
        strip.push({name: STRIP[i], rect: g.cells[i]})
    end
    for i = 1, #UPPER do
        strip.push({name: UPPER[i], rect: g.upper[i]})
    end
    return {landscape: g.landscape, pic: g.pic, stick: g.stick, a: {x: g.right - r * 1.1, y: g.cy - r * 0.45, r: r}, b: {x: g.right - r * 3.3, y: g.cy + r * 0.45, r: r}, strip: strip}
end

## What is at the point: ["stick"], ["button", mask] for A or B, ["strip", name] or nil.
func padHit(x, y)
    var l = padLayout()
    for b in l.strip do
        if inRect(x, y, b.rect) then
            return ["strip", b.name]
        end
    end
    if inCircle(x, y, l.a) then
        return ["button", PAD_A]
    end
    if inCircle(x, y, l.b) then
        return ["button", PAD_B]
    end
    if inStickZone(x, y, l.stick) then
        return ["stick"]
    end
    return nil
end

## What the fingers hold, worked out again.
func padSync()
    touchMask = 0
    touchFast = false
    var r = padLayout().stick.r
    for id, h in fingers do
        if h[1] == "stick" then
            touchMask = touchMask | stickToMask(stickDirs(h[2], h[3], r))
        elseif h[1] == "fast" then
            touchFast = true
        else
            touchMask = touchMask | h[2]
        end
    end
end

## The directions of `stickDirs` (bit 0 up, 1 right, 2 down, 3 left) in the console's bits.
func stickToMask(dirs)
    var mask = 0
    if (dirs & 1) <> 0 then
        mask = mask | PAD_UP
    end
    if (dirs & 2) <> 0 then
        mask = mask | PAD_RIGHT
    end
    if (dirs & 4) <> 0 then
        mask = mask | PAD_DOWN
    end
    if (dirs & 8) <> 0 then
        mask = mask | PAD_LEFT
    end
    return mask
end

func padReset()
    fingers = {}
    padSync()
end

## A finger goes down at (x, y). Returns the button that it is on, when that is one of the program's that acts at once (a button of the console is held, and so is fast forward:
## it lasts as long as the finger).
func padPress(id, x, y)
    if not touchSeen then
        return nil
    end
    var hit = padHit(x, y)
    if hit == nil then
        return nil
    end
    if hit[1] == "strip" then
        var mask = STRIP_MASK[hit[2]]
        if hit[2] == "FAST" then
            fingers[id] = ["fast"]
        elseif mask == nil then
            return hit[2]
        else
            fingers[id] = ["button", mask]
        end
    elseif hit[1] == "stick" then
        holdStick(id, x, y, padLayout().stick)
    else
        fingers[id] = hit
    end
    padSync()
    return nil
end

func padMove(id, x, y)
    var h = fingers[id]
    if h == nil then
        return
    end
    if h[1] == "stick" then
        holdStick(id, x, y, padLayout().stick)
        padSync()
    elseif h[1] == "button" then
        var hit = padHit(x, y)
        if hit <> nil and hit[1] == "button" and hit[2] <> h[2] then
            fingers[id] = hit
            padSync()
        end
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
    drawStick(l.stick, heldKnob(), base, edge)
    drawRoundButton(l.a, (touchMask & PAD_A) <> 0, BUTTON_RGB, "A", edge)
    drawRoundButton(l.b, (touchMask & PAD_B) <> 0, BUTTON_RGB, "B", edge)
    for b in l.strip do
        var mask = STRIP_MASK[b.name]
        var lit = (mask <> nil and (touchMask & mask) <> 0) or (b.name == "FAST" and touchFast) or (b.name == "PAUSE" and paused)
        drawTouchKey(b.rect.x, b.rect.y, b.rect.w, b.rect.h, b.name, "", "", lit, edge)
    end
end
