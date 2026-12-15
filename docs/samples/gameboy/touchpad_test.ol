## The controls on a touch screen (gameboy/touchpad.ol): where everything is for an upright and a sideways area, what a finger on each part holds, and several fingers at once.

import "touchpad.ol"
import "../lib/emu_testlib.ol"

func inside(r, w, h)
    return r.x >= 0 and r.y >= 0 and r.x + r.w <= w + 0.001 and r.y + r.h <= h + 0.001
end

func discInside(c, w, h)
    return c.x - c.r >= 0 and c.y - c.r >= 0 and c.x + c.r <= w + 0.001 and c.y + c.r <= h + 0.001
end

func apart(a, b)
    var dx = a.x - b.x
    var dy = a.y - b.y
    return dx * dx + dy * dy >= (a.r + b.r) * (a.r + b.r)
end

## ── The layout ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
for shape in [[420, 800], [390, 844], [800, 390], [844, 390], [1024, 768], [900, 800], [1000, 850], [884, 832], [700, 700]] do
    W = shape[1]
    H = shape[2]
    var l = padLayout()
    var name = "{W}x{H}"
    check("{name}: the picture keeps its shape", math.abs(l.pic.w / l.pic.h - 160 / 144) < 0.001, true)
    check("{name}: the picture is in the area", inside(rectOf(l.pic.x, l.pic.y, l.pic.w, l.pic.h), W, H), true)
    check("{name}: the direction pad is in the area", discInside(l.stick, W, H), true)
    check("{name}: so are the two buttons", discInside(l.a, W, H) and discInside(l.b, W, H), true)
    check("{name}: the buttons do not overlap each other", apart(l.a, l.b), true)
    check("{name}: or the pad", apart(l.stick, l.a) and apart(l.stick, l.b), true)
    var strip = l.strip[1].rect
    var last = l.strip[#l.strip].rect
    check("{name}: the row of buttons is in the area, at the foot", inside(strip, W, H) and inside(last, W, H) and strip.y > H / 2, true)
    check("{name}: the picture does not run into the row of buttons", l.pic.y + l.pic.h <= strip.y + 0.001, true)
    check("{name}: the pad is clear of the row of buttons", l.stick.y + l.stick.r <= strip.y + 0.001, true)
    check("{name}: and the buttons too", l.a.y + l.a.r <= strip.y + 0.001 and l.b.y + l.b.r <= strip.y + 0.001, true)
    check("{name}: the pad is big enough to use", l.stick.r >= 40 or l.landscape, true)
end
W = 420
H = 800
check("upright, the picture is at the top and as wide as the area", padLayout().pic.w, 420)
check("and the controls are under it", padLayout().stick.y > padLayout().pic.y + padLayout().pic.h, true)
W = 844
H = 390
check("sideways, the picture is in the middle", math.abs(padLayout().pic.x + padLayout().pic.w / 2 - W / 2) < 0.001, true)
check("the pad is on the left and the buttons on the right", padLayout().stick.x < W / 2 and padLayout().a.x > W / 2, true)
window = {safeLeft: 47, safeRight: 47, safeBottom: 21}
check("the notch is kept clear: the pad is inside the left margin", padLayout().stick.x - padLayout().stick.r >= 47, true)
check("and the buttons inside the right one", padLayout().a.x + padLayout().a.r <= W - 47, true)
window = {}

## ── The fingers ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
W = 420
H = 800
padReset()
touchSeen = false
check("with no touch screen a press is nothing", padPress("a", 10, 10), nil)
touchSeen = true
var l = padLayout()
padPress(1, l.stick.x, l.stick.y)
check("a finger on the pad holds nothing yet", touchMask, 0)
padMove(1, l.stick.x + l.stick.r, l.stick.y)
check("and moved to the right it holds right", touchMask, PAD_RIGHT)
padMove(1, l.stick.x + l.stick.r * 3, l.stick.y - l.stick.r * 3)
check("it goes on following the thumb beyond the disc: up and right", touchMask, PAD_UP | PAD_RIGHT)
padPress(2, l.a.x, l.a.y)
check("a second finger on A", (touchMask & PAD_A) <> 0, true)
check("does not disturb the first", (touchMask & (PAD_UP | PAD_RIGHT)) == (PAD_UP | PAD_RIGHT), true)
padPress(3, l.b.x, l.b.y)
check("a third on B", (touchMask & PAD_B) <> 0, true)
padRelease(2)
check("a finger lifted lets go of its button", (touchMask & PAD_A), 0)
check("and of that one only", (touchMask & PAD_B) <> 0, true)
padMove(3, l.a.x, l.a.y)
check("a finger that slides from B to A holds A", touchMask & (PAD_A | PAD_B), PAD_A)
padMove(3, l.a.x, l.a.y - l.a.r * 4)
check("and goes on holding it when it leaves the buttons", touchMask & (PAD_A | PAD_B), PAD_A)
padRelease(1)
padRelease(3)
check("nothing held", touchMask, 0)

var select = l.strip[4].rect
var start = l.strip[5].rect
check("a press on Select holds it", padPress(4, select.x + 3, select.y + 3) == nil and touchMask == PAD_SELECT, true)
padPress(5, start.x + 3, start.y + 3)
check("and on Start, together", touchMask, PAD_SELECT | PAD_START)
padRelease(4)
padRelease(5)
check("a press on a button of the program is given back", padPress(6, l.strip[1].rect.x + 3, l.strip[1].rect.y + 3), "MENU")
check("and holds nothing", touchMask, 0)
check("a press where nothing is does nothing", padPress(7, 3, l.pic.y + 3), nil)
padPress(8, l.a.x, l.a.y)
padReset()
check("a reset lets go of everything", touchMask, 0)

print("gameboy touchpad: ALL GREEN")
