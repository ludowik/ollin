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
for shape in [[420, 800], [390, 844], [800, 390], [844, 390], [1024, 768], [900, 800], [1000, 850], [884, 832], [700, 700], [1366, 922], [1194, 740], [1024, 660]] do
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
    check("{name}: there is a button for each of the eight names", #l.strip, #STRIP + #UPPER)
    var top = H
    var inAll = true
    for b in l.strip do
        inAll = inAll and inside(b.rect, W, H)
        top = math.min(top, b.rect.y)
    end
    var strip = l.strip[#STRIP + 1].rect
    check("{name}: the buttons are in the area, the program's row at the foot", inAll and strip.y > H / 2, true)
    check("{name}: the pills are right above the program's row", l.strip[1].rect.y + l.strip[1].rect.h <= strip.y + 0.001, true)
    var overlap = false
    for i = 1, #l.strip do
        for j = i + 1, #l.strip do
            var p = l.strip[i].rect
            var q = l.strip[j].rect
            overlap = overlap or (p.x < q.x + q.w and q.x < p.x + p.w and p.y < q.y + q.h and q.y < p.y + p.h)
        end
    end
    check("{name}: no two buttons overlap", overlap, false)
    var pills = [l.strip[1].rect, l.strip[2].rect]
    check("{name}: Select and Start are side by side in the middle of their row", math.abs((pills[1].x + pills[2].x + pills[2].w) / 2 - W / 2) < 0.001 and pills[1].x + pills[1].w < pills[2].x and pills[1].y == pills[2].y, true)
    check("{name}: the picture does not run into the buttons", l.pic.y + l.pic.h <= top + 0.001, true)
    check("{name}: the pad is clear of the buttons", l.stick.y + l.stick.r <= top + 0.001, true)
    check("{name}: and the round buttons too", l.a.y + l.a.r <= top + 0.001 and l.b.y + l.b.r <= top + 0.001, true)
    check("{name}: the pad is big enough to use", l.stick.r >= 40 or l.landscape, true)
end
for shape in [[1366, 922], [1194, 740], [1024, 660], [844, 390]] do
    W = shape[1]
    H = shape[2]
    var l = padLayout()
    var clear = l.stick.x + l.stick.r <= l.pic.x and l.a.x - l.a.r >= l.pic.x + l.pic.w and l.b.x - l.b.r >= l.pic.x + l.pic.w
    check("{W}x{H}: a tablet or a phone held sideways has its controls beside the picture", clear, true)
    check("{W}x{H}: B is to the left of A and lower", l.b.x < l.a.x and l.b.y > l.a.y, true)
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

func buttonRect(name)
    for b in padLayout().strip do
        if b.name == name then
            return b.rect
        end
    end
    return nil
end

var select = buttonRect("SELECT")
var start = buttonRect("START")
check("a press on Select holds it", padPress(4, select.x + 3, select.y + 3) == nil and touchMask == PAD_SELECT, true)
padPress(5, start.x + 3, start.y + 3)
check("and on Start, together", touchMask, PAD_SELECT | PAD_START)
padRelease(4)
padRelease(5)
for name in ["MENU", LOAD_BUTTON, SAVE_BUTTON, "PAUSE", "RESET"] do
    var r = buttonRect(name)
    check("a press on {name} is given back", padPress(6, r.x + 3, r.y + 3), name)
    check("and holds nothing", touchMask == 0 and not touchFast, true)
end
var fastKey = buttonRect("FAST")
check("a press on fast forward is not given back: it is held", padPress(9, fastKey.x + 3, fastKey.y + 3), nil)
check("while the finger is on it fast forward is on", touchFast, true)
padMove(9, l.a.x, l.a.y)
check("a finger that slides from it onto A does not press A", touchMask & PAD_A, 0)
check("and goes on holding fast forward", touchFast, true)
padRelease(9)
check("lifted, it ends", touchFast, false)
check("a press where nothing is does nothing", padPress(7, 3, l.pic.y + 3), nil)
padPress(8, l.a.x, l.a.y)
padReset()
check("a reset lets go of everything", touchMask, 0)

print("gameboy touchpad: ALL GREEN")
