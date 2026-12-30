## The controls on a touch screen (firepad.ol): where everything is for an upright and a sideways area, what a finger on each part holds, and several fingers
## at once.

import "firepad.ol"
import "emu_testlib.ol"

padSetup(256, 192, [], ["KEYPAD"], [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"], ["*", "0", "#"]], "L", "R")

## ── The layout ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
for shape in [[420, 800], [390, 844], [800, 390], [844, 390], [1024, 768], [1366, 922]] do
    W = shape[1]
    H = shape[2]
    var l = padLayout()
    var name = "{W}x{H}"
    check("{name}: the picture keeps its shape", math.abs(l.pic.w / l.pic.h - 256 / 192) < 0.001, true)
    check("{name}: the picture is in the area", inside(l.pic), true)
    check("{name}: the joystick is in the area", discInside(l.stick), true)
    check("{name}: so are the fire buttons", discInside(l.fire) and discInside(l.arm), true)
    check("{name}: the buttons do not overlap each other", apart(l.fire, l.arm), true)
    check("{name}: or the joystick", apart(l.stick, l.fire) and apart(l.stick, l.arm), true)
    var strip = l.strip[1].rect
    if l.columns then
        check("{name}: the buttons beside the picture are clear of everything", columnsClear(l.strip.map(func(b) return b.rect end), l.pic, [l.stick, l.fire, l.arm]), true)
    else
        check("{name}: the row of buttons is in the area, at the foot", inside(strip) and strip.y > H / 2, true)
        check("{name}: the picture does not run into it", l.pic.y + l.pic.h <= strip.y + 0.001, true)
    end
    for k in l.keys do
        check("{name}: key {k.name} is in the area", inside(k.rect), true)
        check("{name}: and clear of the picture", k.rect.x + k.rect.w <= l.pic.x or k.rect.y >= l.pic.y + l.pic.h, true)
    end
end
W = 420
H = 800
check("upright, the picture is at the top and as wide as the area, less two pixels on each side", padLayout().pic.w, 416)
check("and the controls are under it", padLayout().stick.y > padLayout().pic.y + padLayout().pic.h, true)
W = 844
H = 390
check("sideways, the picture is in the middle", math.abs(padLayout().pic.x + padLayout().pic.w / 2 - W / 2) < 0.001, true)
check("the joystick is on the left and the fire buttons on the right", padLayout().stick.x < W / 2 and padLayout().fire.x > W / 2, true)
window = {safeLeft: 47, safeRight: 47, safeBottom: 21}
check("the notch is kept clear: the joystick is inside the left margin", padLayout().stick.x - padLayout().stick.r >= 47, true)
check("and the fire buttons inside the right one", padLayout().fire.x + padLayout().fire.r <= W - 47, true)
check("the home bar too: the row of buttons ends above it", padLayout().strip[1].rect.y + padLayout().strip[1].rect.h <= H - 21, true)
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
check("a finger on the joystick holds nothing yet", touchDirs, 0)
padMove(1, l.stick.x + l.stick.r, l.stick.y)
check("and moved to the right it holds right", touchDirs, 2)
padMove(1, l.stick.x + l.stick.r * 3, l.stick.y - l.stick.r * 3)
check("it goes on following the thumb beyond the disc: up and right", touchDirs, 3)
padPress(2, l.fire.x, l.fire.y)
check("a second finger on a fire button", touchFire, true)
check("does not disturb the first", touchDirs, 3)
padPress(3, l.arm.x, l.arm.y)
check("a third on the other", touchArm, true)
padRelease(2)
check("a finger lifted lets go of its button", touchFire, false)
check("and of that one only", touchArm, true)
padRelease(1)
check("the joystick goes back to the middle", touchDirs, 0)
padRelease(3)
check("nothing held", touchArm, false)

check("a press on a button of the row is given back", padPress(4, l.strip[1].rect.x + 3, l.strip[1].rect.y + 3), "MENU")
check("and holds nothing", touchDirs + (if touchFire then 1 else 0), 0)
func pressKeypadButton()
    elapsedTime += 1
    check("KEYPAD is not the program's", padPress(4, l.strip[#l.strip].rect.x + 3, l.strip[#l.strip].rect.y + 3), nil)
end
pressKeypadButton()
check("it opens the keypad", keypadOpen, true)
pressKeypadButton()
check("and shuts it", keypadOpen, false)
check("a press where nothing is does nothing", padPress(5, 3, l.pic.y + 3), nil)

check("with the keypad shut there is no key to touch", padHit(l.keys[5].rect.x + 3, l.keys[5].rect.y + 3) == nil or padHit(l.keys[5].rect.x + 3, l.keys[5].rect.y + 3)[1] <> "key", true)
keypadOpen = true
for k in l.keys do
    var hit = padHit(k.rect.x + k.rect.w / 2, k.rect.y + k.rect.h / 2)
    check("key {k.name} is found where it is", hit[2], k.name)
end
padPress(6, l.keys[5].rect.x + 3, l.keys[5].rect.y + 3)
check("a finger on a key holds it", touchKey, "5")
padRelease(6)
check("and lets it go", touchKey, nil)
keypadOpen = false
padReset()
check("a reset lets go of everything and shuts the keypad", touchDirs + (if touchFire then 1 else 0) + (if keypadOpen then 1 else 0), 0)

## Two rows
var one = padLayout()
padSetup(768, 272, ["ESC", "SPACE", "ENTER"], ["KBD"], [["1"]], "1", "")
var two = padLayout()
check("the upper row is right above the other", [two.strip[7].name, two.strip[7].rect.y < two.strip[1].rect.y, math.abs(two.strip[1].rect.y - one.strip[1].rect.y) < 0.001].join(","), "ESC,true,true")
check("its buttons are given back too", padPress(7, two.strip[8].rect.x + 3, two.strip[8].rect.y + 3), "SPACE")
check("a round button that says nothing is not there", padHit(two.arm.x, two.arm.y), nil)
W = 844
H = 390
var aside = padLayout().strip
check("beside the picture the program's own buttons are on the left, and the extras with those of every machine", aside.filter(func(b) return b.rect.x < W / 2 end).map(func(b) return b.name end).join(","), "ESC,SPACE,ENTER")
padSetup(768, 272, [], ["KBD"], [["1"]], "1", "2", false)
check("without a joystick there is nothing but the buttons", [padHit(padLayout().stick.x, padLayout().stick.y), padHit(padLayout().fire.x, padLayout().fire.y)].join(","), "nil,nil")
keyboard = {isUp: func() return true end}
check("with the system keyboard up the controls are not there", padPress(7, aside[1].rect.x + 3, aside[1].rect.y + 3), nil)

print("firepad: ALL GREEN")
