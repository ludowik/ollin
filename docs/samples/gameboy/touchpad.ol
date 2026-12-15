## The controls on a touch screen: a direction pad that follows a thumb, the A and B buttons, and a row of buttons for Select, Start and the program (the menu, the snapshots).
## Several fingers work at once, and a finger that slides from A to B lets go of one and holds the other. What the fingers hold is `touchMask`, in the bits of `machineButtons`.
##
## The layout follows the shape of the area: upright, the picture is at the top at the full width and the controls fill what is under it; held sideways, the picture is as large as
## the height allows, in the middle, and the controls sit over its lower corners. Either way the row of buttons is at the foot, above the home bar.

import "machine.ol"
import "video.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"
import "../lib/thumbpad.ol"

const STRIP = ["MENU", "F9", "F8", "SELECT", "START"]
const STRIP_MASK = {SELECT: PAD_SELECT, START: PAD_START}      ## the buttons of the row that the console has: the others are the program's

const ZONE_LEAST = 190         ## upright, the room under the picture for the pad and the buttons is at least this (less on a short area), even if the picture must be smaller than the width allows

global touchSeen = false
global fingers = {}             ## finger -> what it holds: ["stick", dx, dy] or ["button", mask] (A, B, Select or Start)
global touchMask = 0

## Where everything is, for the area as it is: the picture (x, y, w, h and the scale of a pixel), the direction pad (centre and radius), the A and B buttons (centre and
## radius) and the row of buttons.
func padLayout()
    var room = visibleH()
    var sh = math.clamp(math.min(W, room) * 0.09, 32, 46)
    var stripTop = room - sh
    var landscape = W >= stripTop * 1.25
    var s = math.min(W / PIC_W, stripTop / PIC_H)
    if not landscape then
        s = math.min(s, (stripTop - math.min(stripTop * 0.3, ZONE_LEAST)) / PIC_H)
    end
    var pw = PIC_W * s
    var ph = PIC_H * s
    var py = 0
    if landscape then
        py = (stripTop - ph) / 2
    end
    var left = safeLeft() + 8
    var right = W - safeRight() - 8
    var zoneTop = py + ph
    var zoneH = stripTop - zoneTop
    var R = 0
    var cy = 0
    if landscape then
        R = math.clamp(stripTop * 0.2, 30, 90)
        cy = stripTop - R * 1.2 - 6
    else
        R = math.clamp(math.min(zoneH * 0.42, W * 0.2), 24, 110)
        cy = zoneTop + zoneH / 2
    end
    var r = R * 0.62
    var a = {x: right - r * 1.1, y: cy - r * 0.45, r: r}
    var b = {x: right - r * 3.3, y: cy + r * 0.45, r: r}
    var stick = {x: left + R * 1.1, y: cy, r: R}
    var strip = []
    var cells = rowOf(safeLeft() + 4, stripTop + 2, W - safeLeft() - safeRight() - 8, sh - 4, #STRIP, 6)
    for i = 1, #STRIP do
        strip.push({name: STRIP[i], rect: cells[i]})
    end
    return {landscape: landscape, pic: {x: (W - pw) / 2, y: py, w: pw, h: ph, s: s}, stick: stick, a: a, b: b, strip: strip}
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
    var dx = x - l.stick.x
    var dy = y - l.stick.y
    if dx * dx + dy * dy <= l.stick.r * l.stick.r * 2.25 then
        return ["stick"]
    end
    return nil
end

## What the fingers hold, worked out again.
func padSync()
    touchMask = 0
    var r = padLayout().stick.r
    for id, h in fingers do
        if h[1] == "stick" then
            touchMask = touchMask | stickToMask(stickDirs(h[2], h[3], r))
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

## A finger goes down at (x, y). Returns the button of the row that it is on, when that is one of the program's (a button of the console is held, not returned).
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
        if mask == nil then
            return hit[2]
        end
        fingers[id] = ["button", mask]
    elseif hit[1] == "stick" then
        var c = padLayout().stick
        fingers[id] = ["stick", x - c.x, y - c.y]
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
        var c = padLayout().stick
        fingers[id] = ["stick", x - c.x, y - c.y]
        padSync()
    else
        var hit = padHit(x, y)
        if hit <> nil and hit[1] == "button" and hit[2] <> h[2] then
            fingers[id] = hit
            padSync()
        end
    end
end

func padRelease(id)
    if fingers[id] <> nil then
        fingers[id] = nil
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
    var held = nil
    for id, f in fingers do
        if f[1] == "stick" then
            held = [f[2], f[3]]
        end
    end
    drawStick(l.stick, held, base, edge)
    drawDisc(l.a, (touchMask & PAD_A) <> 0 and Color(0.8, 0.2, 0.3, 0.7) or Color(0.8, 0.2, 0.3, 0.35), edge)
    drawDisc(l.b, (touchMask & PAD_B) <> 0 and Color(0.8, 0.2, 0.3, 0.7) or Color(0.8, 0.2, 0.3, 0.35), edge)
    label("A", l.a.x, l.a.y, 16, Color(1), "center")
    label("B", l.b.x, l.b.y, 16, Color(1), "center")
    for b in l.strip do
        var mask = STRIP_MASK[b.name]
        var lit = mask <> nil and (touchMask & mask) <> 0
        drawTouchKey(b.rect.x, b.rect.y, b.rect.w, b.rect.h, b.name, "", "", lit, edge)
    end
end
