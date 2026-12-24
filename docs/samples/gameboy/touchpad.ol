## The controls on a touch screen: a direction pad that follows a thumb, the A and B buttons, Select and Start as two slanted pills in the middle, above a row at the foot for the program (the menu, the snapshots, pause, start over, fast forward).
## Several fingers work at once, and a finger that slides from A to B lets go of one and holds the other. What the fingers hold is `touchMask`, in the bits of `machineButtons`.
##
## The layout follows the shape of the area: upright, the picture is at the top at the full width and the controls fill what is under it; held sideways, the picture is as large as
## the height allows, in the middle, and the controls go beside it (over its lower corners where the sides are too narrow). Either way the row of the program's buttons is at the foot, above the home bar, and the pills are right above it.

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

const DPAD_RGB = [0.3, 0.3, 0.33]
const BUTTON_RGB = [0.7, 0.13, 0.4]       ## the magenta of the console's A and B
const RIM_RGB = [0.38, 0.05, 0.2]
const PILL_ANGLE = -15                    ## the two small buttons slope up to the right, as on the console
const ZONE_LEAST = 190         ## upright, the room under the picture for the pad and the buttons is at least this (less on a short area), even if the picture must be smaller than the width allows

global touchMask = 0
global touchFast = false       ## a finger is on the fast forward button
global paused = false          ## the machine is stopped (by the button or the key): the picture stays, and the button is lit

## Select and Start side by side in the middle of their row, as on the console, and not two keys that share it: `row` is the cell the row gives the first.
func pillRects(row)
    var w = math.min(row.h * 2.4, W * 0.22)
    var gap = row.h * 0.4
    var x = W / 2 - gap / 2 - w
    return [rectOf(x, row.y, w, row.h), rectOf(x + w + gap, row.y, w, row.h)]
end

## The A and B buttons, B lower than A and to its left as on the console. Beside a picture that leaves little room they stand more under one another, as far apart.
func roundButtons(g)
    var r = g.r
    var dx = r * 2.2
    var dy = r * 0.9
    if g.side <> nil and g.side - r * 2.1 < dx then
        var apart = math.sqrt(dx * dx + dy * dy)
        dx = g.side - r * 2.1
        dy = math.sqrt(apart * apart - dx * dx)
    end
    var cy = math.min(g.cy, g.upper[1].y - dy / 2 - r)
    var ax = g.right - r * 1.1
    return {x: ax, y: cy - dy / 2, r: r}, {x: ax - dx, y: cy + dy / 2, r: r}
end

## Where everything is, for the area as it is: the picture (x, y, w, h and the scale of a pixel), the direction pad (centre and radius), the A and B buttons (centre and
## radius) and the buttons, the pills first and then the program's row at the foot.
func padLayout()
    var g = thumbLayout(PIC_W, PIC_H, #UPPER, ZONE_LEAST, #STRIP)
    var a, b = roundButtons(g)
    var strip = []
    var pills = pillRects(g.upper[1])
    for i = 1, #STRIP do
        strip.push({name: STRIP[i], rect: pills[i]})
    end
    for i = 1, #UPPER do
        strip.push({name: UPPER[i], rect: g.cells[i]})
    end
    return {landscape: g.landscape, pic: g.pic, stick: g.stick, a: a, b: b, strip: strip}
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

## The four arms of the cross: the direction the arm points to (as a unit step) and the console's bit for it.
const ARMS = [[0, -1, PAD_UP], [1, 0, PAD_RIGHT], [0, 1, PAD_DOWN], [-1, 0, PAD_LEFT]]

## The direction pad as a cross of four arms around a square, each with an arrow, the arms that are held lit. `c` is the disc a thumb may go down on.
func drawDpad(c, mask)
    var long = c.r
    var half = c.r * 0.28
    var reach = (long + half) / 2
    var body = Color(DPAD_RGB[1], DPAD_RGB[2], DPAD_RGB[3], 0.75)
    gfx.push()
    gfx.rectMode("center")
    gfx.noStroke()
    gfx.fill(body)
    gfx.rect(c.x, c.y, half * 2, half * 2)
    for arm in ARMS do
        var along = (long - half)
        var w = arm[1] <> 0 and along or half * 2
        var h = arm[2] <> 0 and along or half * 2
        var x = c.x + arm[1] * reach
        var y = c.y + arm[2] * reach
        gfx.fill(body)
        gfx.rect(x, y, w, h)
        if (mask & arm[3]) <> 0 then
            gfx.fill(Color(1, 1, 1, 0.3))
            gfx.rect(x, y, w, h)
        end
        var t = half * 0.5
        var px = -arm[2]
        var py = arm[1]
        var bx = x - arm[1] * t * 0.5
        var by = y - arm[2] * t * 0.5
        gfx.fill(Color(0, 0, 0, 0.6))
        gfx.polygon([x + arm[1] * t, y + arm[2] * t, bx + px * t, by + py * t, bx - px * t, by - py * t])
    end
    gfx.pop()
end

## A button of the console: magenta in a darker rim, brighter while held, its letter beside it at the lower right as the console prints it.
func drawGbButton(c, held, text)
    var alpha = held and 0.95 or 0.6
    gfx.push()
    gfx.noStroke()
    gfx.fill(Color(RIM_RGB[1], RIM_RGB[2], RIM_RGB[3], alpha))
    gfx.circle(c.x, c.y, c.r)
    var lit = held and 1.25 or 1
    gfx.fill(Color(math.min(1, BUTTON_RGB[1] * lit), math.min(1, BUTTON_RGB[2] * lit), math.min(1, BUTTON_RGB[3] * lit), alpha))
    gfx.circle(c.x, c.y, c.r * 0.84)
    gfx.pop()
    label(text, c.x + c.r * 0.95, c.y + c.r * 1.1, 22, Color(1, 1, 1, 0.85), "center")
end

## Select or Start: a slanted pill, its name on it. `r` is the rectangle a finger may go down in.
func drawPill(r, text, held)
    gfx.push()
    gfx.translate(r.x + r.w / 2, r.y + r.h / 2)
    gfx.rotate(PILL_ANGLE)
    gfx.rectMode("center")
    gfx.strokeSize(1)
    gfx.fill(held and Color(0.9) or Color(0.62))
    gfx.stroke(Color(0.75))
    gfx.rect(0, 0, r.w * 0.82, r.h * 0.48, r.h * 0.24)
    gfx.noStroke()
    label(text, 0, 0, 10, Color(0.05), "center")
    gfx.pop()
end

func drawPad()
    if not touchSeen then
        return
    end
    var l = padLayout()
    var edge = Color(1, 1, 1, 0.55)
    drawDpad(l.stick, touchMask)
    drawGbButton(l.a, (touchMask & PAD_A) <> 0, "A")
    drawGbButton(l.b, (touchMask & PAD_B) <> 0, "B")
    for b in l.strip do
        var mask = STRIP_MASK[b.name]
        if mask <> nil then
            drawPill(b.rect, b.name, (touchMask & mask) <> 0)
        else
            var lit = (b.name == "FAST" and touchFast) or (b.name == "PAUSE" and paused)
            drawTouchKey(b.rect.x, b.rect.y, b.rect.w, b.rect.h, b.name, "", "", lit, edge)
        end
    end
end
