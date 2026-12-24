## The touch controls (docs/samples/vectrex/touchpad.ol): where the buttons are, which finger holds what, and what the stick gives.

import "touchpad.ol"
import "../lib/emu_testlib.ol"

## A phone held upright, then held sideways.
func area(w, h)
    W = w
    H = h
    CX = w / 2
    SIZE = math.min(w, h)       ## the engine publishes these together
end

func fresh()
    padId = nil
    holding = {}
    touchSeen = false
    pad.release()
end

## ── The buttons ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
for size in [[390, 844], [844, 390], [480, 640]] do
    area(size[1], size[2])
    var r = buttonRadius()
    for n = 1, 4 do
        var x, y = buttonCenter(n)
        assert(x - r >= 0 and x + r <= W and y - r >= 0 and y + r <= H, "button {n} is inside a {W} x {H} area")
        check("a finger at the centre of button {n} is on it ({W} x {H})", buttonAt(x, y), n)
        for m = n + 1, 4 do
            var ox, oy = buttonCenter(m)
            assert(math.hypot(x - ox, y - oy) > 2 * r, "buttons {n} and {m} do not overlap ({W} x {H})")
        end
    end
    check("a finger far from them is on none", buttonAt(10, 10), nil)
end

## ── The picture ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func clearOf(x, y, r, px, py, pw, ph)
    return math.hypot(x - math.clamp(x, px, px + pw), y - math.clamp(y, py, py + ph)) >= r
end

area(970, 1250)
touchSeen = false
var x0, y0, w0, h0 = picturePlace(33, 41)
check("with no controls the picture fills the area", math.abs(w0 - 970) < 0.001 or math.abs(h0 - 1250) < 0.001, true)
touchSeen = true
for size in [[970, 1250], [1366, 922], [1024, 660], [390, 740], [844, 340], [1000, 802], [700, 652]] do
    area(size[1], size[2])
    layoutPad()
    var px, py, pw, ph = picturePlace(33, 41)
    check("{W} x {H}: the picture is in the area", px >= -0.001 and py >= 0 and px + pw <= W + 0.001 and py + ph <= H + 0.001, true)
    check("{W} x {H}: it keeps its shape", math.abs(pw / ph - 33 / 41) < 0.001, true)
    check("{W} x {H}: the stick is clear of it", clearOf(pad.cx(), pad.cy(), pad.radius(), px, py, pw, ph), true)
    for n = 1, 4 do
        var bx, by = buttonCenter(n)
        check("{W} x {H}: and button {n}", clearOf(bx, by, buttonRadius(), px, py, pw, ph), true)
    end
    var cx, cy, cw, ch = touchButtonRect(3)
    check("{W} x {H}: and the corner's buttons", cx >= px + pw or cy + ch <= py, true)
end
fresh()

area(390, 844)
var x4, y4 = buttonCenter(4)
var x3, y3 = buttonCenter(3)
assert(x4 > x3 and y4 == y3, "button 4 is to the right of 3, on the same row")
var x1, y1 = buttonCenter(1)
assert(y1 < y3 and x1 == x3, "the first row is above the second")
check("a finger just outside the drawn disc still takes the button", buttonAt(x4 + buttonRadius() * 1.1, y4), 4)
check("but not one well outside it", buttonAt(x4 + buttonRadius() * 1.4, y4), nil)

## ── Fingers and buttons ──────────────────────────────────────────────────────────────────────────────────────────────────────
fresh()
check("nothing is held at first", buttonHeld(4), false)
padPressed(7, x4, y4)
check("a finger on a button holds it", buttonHeld(4), true)
check("only that one", buttonHeld(3), false)
check("the controls show from the first touch", touchSeen, true)
padMoved(7, x3, y3)
check("sliding to another button moves the hold", buttonHeld(3), true)
check("and lets go of the first", buttonHeld(4), false)
padMoved(7, 10, 10)
check("sliding off every button lets go", buttonHeld(3), false)
padReleased(7)
padPressed(8, x3, y3)
padPressed(9, x4, y4)
check("two fingers hold two buttons", buttonHeld(3) and buttonHeld(4), true)
padReleased(8)
check("lifting one keeps the other", buttonHeld(4), true)
check("and frees the first", buttonHeld(3), false)
padReleased(9)
check("all let go", buttonHeld(4), false)

## ── The stick ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
fresh()
area(390, 844)
check("the stick rests at zero", stickX() + stickY(), 0)
padPressed(1, 100, 600)
check("a finger down on the left half arms the stick where it lands", stickX() + stickY(), 0)
padMoved(1, 100 + pad.radius(), 600)
check("pushed right to the edge: full right", stickX(), 127)
padMoved(1, 100 - pad.radius(), 600)
check("pushed left to the edge: full left", stickX(), -128)
padMoved(1, 100, 600 - pad.radius())
check("pushed up: positive Y", stickY(), 127)
padMoved(1, 100, 600 + pad.radius())
check("pushed down: negative Y", stickY(), -128)
padMoved(1, 100 + pad.radius() * 3, 600)
check("beyond the disc it stays at the edge", stickX(), 127)
padMoved(1, 100 + pad.radius() * 0.55, 600)
var half = stickX()
assert(half > 30 and half < 100, "half way gives a position in between, not all or nothing: {half}")
padReleased(1)
check("lifting the finger centres the stick", stickX() + stickY(), 0)

fresh()
padPressed(2, 300, 600)
check("a finger on the right half does not take the stick", padId, nil)
padPressed(3, 60, 600)
padPressed(4, 100, 600)
check("a second finger does not take the stick from the first", padId, 3)
padReleased(4)
check("and lifting it does not free the stick", padId, 3)

fresh()
padPressed(5, 60, 600)
var bx, by = buttonCenter(1)
padPressed(6, bx, by)
check("the stick and a button work together", buttonHeld(1), true)
check("with the stick still held", padId, 5)

print("vectrex touchpad: ALL GREEN")
