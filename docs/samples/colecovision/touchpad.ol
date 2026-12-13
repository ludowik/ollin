## The controllers on a touch screen: a joystick that follows a thumb, the two fire buttons, a keypad that comes up over the joystick, and a row of buttons for the
## program (the menu, the snapshots, the keypad). Several fingers work at once: one on the joystick, another on a button. What a finger holds is `touchDirs`, `touchFire`,
## `touchArm` and `touchKey`, which the program puts together with the host's keys (colecovision.ol).
##
## The layout follows the shape of the area: upright, the picture is at the top at the full width and the controls fill what is under it; held sideways, the picture is
## as large as the height allows, in the middle, and the controls sit over its lower corners. Either way the row of buttons is at the foot, above the home bar.

import "../lib/area.ol"
import "../lib/touchkeys.ol"

const PAD_KEYS = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "#"]]
const STRIP = ["MENU", "F9", "F8", "KEYPAD"]
const STICK_DEAD = 0.3          ## the joystick reads nothing inside this part of its radius
const STICK_SIDE = 0.38         ## a direction is held from this part of the way across (the sine of 22.5 degrees: eight sectors)

global touchSeen = false
global keypadOpen = false
global fingers = {}             ## finger -> what it holds: ["stick", dx, dy], ["fire"], ["arm"] or ["key", k]
global touchDirs = 0
global touchFire = false
global touchArm = false
global touchKey = nil

## Where everything is, for the area as it is: the picture (x, y, w, h and the scale of a pixel), the joystick (centre and radius), the fire buttons (centre and
## radius), the keys of the keypad, and the row of buttons.
func padLayout()
    var room = visibleH()
    var sh = math.clamp(math.min(W, room) * 0.09, 32, 46)
    var stripTop = room - sh
    var s = math.min(W / 256, stripTop / 192)
    var pw = 256 * s
    var ph = 192 * s
    var landscape = W >= stripTop * 1.25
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
    var fire = {x: right - r * 1.1, y: cy + r * 0.45, r: r}
    var arm = {x: right - r * 3.3, y: cy - r * 0.45, r: r}
    var stick = {x: left + R * 1.1, y: cy, r: R}
    var kw = math.min(R * 0.72, W * 0.1)
    var keys = []
    for row = 1, 4 do
        for col = 1, 3 do
            keys.push({k: PAD_KEYS[row][col], rect: rectOf(left + (col - 1) * (kw + 4), cy - R * 1.1 + (row - 1) * (kw * 0.85 + 4), kw, kw * 0.85)})
        end
    end
    var strip = []
    var cells = rowOf(safeLeft() + 4, stripTop + 2, W - safeLeft() - safeRight() - 8, sh - 4, #STRIP, 6)
    for i = 1, #STRIP do
        strip.push({name: STRIP[i], rect: cells[i]})
    end
    return {landscape: landscape, pic: {x: (W - pw) / 2, y: py, w: pw, h: ph, s: s}, stick: stick, fire: fire, arm: arm, keys: keys, strip: strip}
end

func inCircle(x, y, c)
    var dx = x - c.x
    var dy = y - c.y
    return dx * dx + dy * dy <= c.r * c.r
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
        var dx = x - l.stick.x
        var dy = y - l.stick.y
        if dx * dx + dy * dy <= l.stick.r * l.stick.r * 2.25 then
            return ["stick"]
        end
    end
    return nil
end

## The directions held (bits 0-3: up, right, down, left) when the thumb is `dx`, `dy` from the centre of a joystick of radius `radius`.
func stickDirs(dx, dy, radius)
    var m = math.sqrt(dx * dx + dy * dy)
    if m < radius * STICK_DEAD then
        return 0
    end
    var ux = dx / m
    var uy = -dy / m
    var dirs = 0
    if uy > STICK_SIDE then
        dirs = dirs | 1
    end
    if ux > STICK_SIDE then
        dirs = dirs | 2
    end
    if uy < -STICK_SIDE then
        dirs = dirs | 4
    end
    if ux < -STICK_SIDE then
        dirs = dirs | 8
    end
    return dirs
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
        var c = padLayout().stick
        fingers[id] = ["stick", x - c.x, y - c.y]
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
        var c = padLayout().stick
        fingers[id] = ["stick", x - c.x, y - c.y]
        padSync()
    end
end

func padRelease(id)
    if fingers[id] <> nil then
        fingers[id] = nil
        padSync()
    end
end

## ── The drawing ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func drawDisc(c, fill, stroke)
    gfx.strokeSize(2)
    gfx.fill(fill)
    gfx.stroke(stroke)
    gfx.circle(c.x, c.y, c.r)
    gfx.noStroke()
end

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
        drawDisc(l.stick, base, edge)
        var h = nil
        for id, f in fingers do
            if f[1] == "stick" then
                h = f
            end
        end
        var m = h and math.min(math.sqrt(h[2] * h[2] + h[3] * h[3]), l.stick.r) or 0
        var kx = l.stick.x
        var ky = l.stick.y
        if h <> nil and m > 0 then
            var d = math.sqrt(h[2] * h[2] + h[3] * h[3])
            kx += h[2] / d * m
            ky += h[3] / d * m
        end
        drawDisc({x: kx, y: ky, r: l.stick.r * 0.38}, Color(1, 1, 1, 0.45), edge)
    end
    drawDisc(l.fire, touchFire and Color(1, 0.3, 0.2, 0.7) or Color(1, 0.3, 0.2, 0.35), edge)
    drawDisc(l.arm, touchArm and Color(0.3, 0.5, 1, 0.7) or Color(0.3, 0.5, 1, 0.35), edge)
    label("L", l.fire.x, l.fire.y, 16, Color(1), "center")
    label("R", l.arm.x, l.arm.y, 16, Color(1), "center")
    for b in l.strip do
        var lit = b.name == "KEYPAD" and keypadOpen
        drawTouchKey(b.rect.x, b.rect.y, b.rect.w, b.rect.h, b.name, "", "", lit, edge)
    end
end
