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

## The buttons
for size in [[390, 844], [844, 390], [480, 640]] do
    area(size[1], size[2])
    var discs = padLayout().discs
    for n, c in discs do
        assert(discInside(c), "button {n} is inside a {W} x {H} area")
        check("a finger at the centre of button {n} is on it ({W} x {H})", buttonAt(c.x, c.y), n)
        for m = n + 1, 4 do
            assert(apart(c, discs[m]), "buttons {n} and {m} do not overlap ({W} x {H})")
        end
    end
    check("a finger far from them is on none", buttonAt(10, 10), nil)
end

## The picture and the program's buttons

touchSeen = true
for size in [[970, 1250], [1366, 922], [1024, 660], [390, 740], [390, 844], [844, 340], [932, 430], [667, 375], [1000, 802], [700, 652]] do
    area(size[1], size[2])
    var l = padLayout()
    var controls = l.discs.concat([l.stick])
    var rects = l.strip.map(func(b) return b.rect end)
    check("{W} x {H}: the picture is in the area", l.pic.x >= -0.001 and l.pic.y >= -0.001 and l.pic.x + l.pic.w <= W + 0.001 and l.pic.y + l.pic.h <= H + 0.001, true)
    check("{W} x {H}: it keeps its shape", math.abs(l.pic.w / l.pic.h - SCREEN_W / SCREEN_H) < 0.001, true)
    for c in controls do
        check("{W} x {H}: a control is clear of it, and in the area", discClearOf(c, l.pic) and discInside(c), true)
    end
    check("{W} x {H}: the program's buttons are clear of everything", columnsClear(rects, l.pic, controls), true)
    for b in l.strip do
        check("{W} x {H}: a finger on {b.name} is on it", stripButtonAt(b.rect.x + b.rect.w / 2, b.rect.y + b.rect.h / 2), b.name)
    end
end
area(390, 844)
check("upright, the picture is at the top and the program's buttons at the foot", padLayout().pic.y == 2 and padLayout().strip[1].rect.y > 780, true)
fresh()
var menu = padLayout().strip[1].rect
check("the program's buttons are not there before the first touch", stripButtonAt(menu.x + 5, menu.y + 5), nil)

area(390, 844)
var x4 = padLayout().discs[4].x
var y4 = padLayout().discs[4].y
var x3 = padLayout().discs[3].x
var y3 = padLayout().discs[3].y
assert(x4 > x3 and y4 == y3, "button 4 is to the right of 3, on the same row")
var first = padLayout().discs[1]
assert(first.y < y3 and first.x == x3, "the first row is above the second")
check("a finger just outside the drawn disc still takes the button", buttonAt(x4 + padLayout().discs[4].r * 1.1, y4), 4)
check("but not one well outside it", buttonAt(x4 + padLayout().discs[4].r * 1.4, y4), nil)

## Fingers and buttons
fresh()
check("nothing is held at first", buttonHeld(4), false)
padPressed(7, x4, y4)
check("a finger on a button holds it", buttonHeld(4), true)
check("only that one", buttonHeld(3), false)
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

## The stick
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
gamepad = {stick: func(side) return 0.5, -1 end}
check("the stick of a controller is the console's, up being positive", [stickX(), stickY()].join(","), "64,127")
gamepad = {stick: func(side) return 0, 0 end}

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
padPressed(6, first.x, first.y)
check("the stick and a button work together", buttonHeld(1), true)
check("with the stick still held", padId, 5)

print("vectrex touchpad: ALL GREEN")
