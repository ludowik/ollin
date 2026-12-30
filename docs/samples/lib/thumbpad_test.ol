## The parts of a touch controller that are shared (lib/thumbpad.ol): the directions a thumb holds and the test of a point in a disc.

import "thumbpad.ol"
import "emu_testlib.ol"

check("in the dead zone nothing is held", stickDirs(5, 5, 100), 0)
check("a thumb to the right holds right", stickDirs(80, 0, 100), 2)
check("to the left holds left", stickDirs(-80, 0, 100), 8)
check("up the screen (a smaller y) holds up", stickDirs(0, -80, 100), 1)
check("down holds down", stickDirs(0, 80, 100), 4)
check("a diagonal holds both: up and right", stickDirs(60, -60, 100), 3)
check("down and left", stickDirs(-60, 60, 100), 12)
check("a thumb a little off the axis holds the axis alone", stickDirs(80, -20, 100), 2)

var disc = {x: 50, y: 50, r: 10}
check("the middle is in the disc", inCircle(50, 50, disc), true)
check("its edge is", inCircle(60, 50, disc), true)
check("beyond it is not", inCircle(61, 50, disc), false)
check("a corner of its square is not", inCircle(58, 58, disc), false)

check("a thumb may go down a little outside the disc for the joystick", inStickZone(60 + 5, 50, disc) and inStickZone(50 + 14, 50, disc), true)
check("but not far from it", inStickZone(50 + 16, 50, disc), false)

check("nothing is held at first", heldKnob(), nil)
holdStick("a", 70, 40, disc)
check("a finger on the joystick is held from its centre", heldKnob().join(","), "20,-10")
check("another finger's lift holds nothing", liftFinger("b"), false)
check("the finger's lift does", liftFinger("a"), true)
check("and the joystick is free", heldKnob(), nil)

W = 420
H = 800
var up = thumbLayout(160, 144, 5)
check("upright, the picture is as wide as the area, less two pixels on each side", up.pic.w, 416)
check("and at the top", up.pic.y, 2)
check("one that is taller than it is wide is as high as the area is wide", [thumbLayout(33, 41, 4).pic.h, thumbLayout(33, 41, 4).pic.y].join(","), "420,2")
check("the joystick is under it", up.stick.y > up.pic.y + up.pic.h, true)
check("the row has a cell for each button", #up.cells, 5)

## Tablets, phones, a fold and windows of any shape, for the pictures of the three machines: nothing covers the picture or the rows, and nothing leaves the area.
for picture in [[160, 144], [256, 192], [768, 544]] do
    for shape in [[1366, 922], [1194, 740], [1024, 660], [1024, 1260], [820, 1100], [844, 340], [932, 376], [667, 328], [390, 740], [1000, 802], [884, 784], [900, 752], [700, 652], [600, 900], [500, 500], [480, 640]] do
        W = shape[1]
        H = shape[2]
        for rows in [nil, 2] do
            for lean in [1, -1] do
                var l = thumbLayout(picture[1], picture[2], 6, rows)
                var outer, inner = buttonPair(l, lean)
                var name = "{picture[1]}x{picture[2]} in {W}x{H}, rows {rows}, lean {lean}"
                for c in [l.stick, outer, inner] do
                    check("{name}: a control is clear of the picture", discClearOf(c, l.pic), true)
                    check("{name}: and in the area, above the rows", c.x - c.r >= 0 and c.x + c.r <= W and c.y - c.r >= 0 and c.y + c.r <= l.foot + 0.001, true)
                end
                check("{name}: the controls are apart", apart(outer, inner) and apart(l.stick, inner), true)
                check("{name}: the inner button leans the way that was asked", (inner.y - outer.y) * lean > 0, true)
                check("{name}: the picture is in the area, above the rows", l.pic.x >= -0.001 and l.pic.y >= 0 and l.pic.y + l.pic.h <= (if l.columns then H else l.foot) + 0.001, true)
                if l.columns then
                    check("{name}: the buttons beside the picture are clear of everything", columnsClear(l.cells.concat(l.upper or []), l.pic, [l.stick, outer, inner]), true)
                end
            end
        end
    end
end
W = 844
H = 390
var side = thumbLayout(160, 144, 5)
check("sideways, the picture is in the middle", math.abs(side.pic.x + side.pic.w / 2 - W / 2) < 0.001, true)
check("and the joystick is on the left, the buttons' margin on the right", side.stick.x < W / 2 and side.right > W / 2, true)

## The button that the page has at the top right (safeTop): the picture and the buttons are clear of it, whatever the shape.
window = {safeTop: 30}
for picture in [[160, 144], [256, 192], [768, 544], [33, 41]] do
    for shape in [[390, 844], [420, 800], [844, 390], [667, 375], [1194, 834], [834, 1194], [1024, 1000], [500, 500]] do
        W = shape[1]
        H = shape[2]
        var l = thumbLayout(picture[1], picture[2], 6)
        var corner = rectOf(W - CORNER, 0, CORNER, 30)
        var name = "{picture[1]}x{picture[2]} in {W}x{H}, under the page's button"
        check("{name}: the picture is clear of it", overlap(l.pic, corner), false)
        check("{name}: so are the buttons", #l.cells.filter(func(r) return overlap(r, corner) end), 0)
        check("{name}: and the picture is above the rows", l.pic.y >= 0 and l.pic.y + l.pic.h <= (if l.columns then H else l.foot) + 0.001, true)
        check("{name}: the joystick is clear of the picture", discClearOf(l.stick, l.pic), true)
    end
end
W = 390
H = 844
## Wider than tall, the picture is in the middle of the screen, the home bar or not.
for bar in [0, 21] do
    window = {safeTop: 30, safeBottom: bar}
    for picture in [[160, 144], [256, 192], [768, 544], [33, 41]] do
        for shape in [[844, 390], [932, 430], [667, 375], [1194, 834], [1366, 1024], [1024, 768], [1024, 1000]] do
            W = shape[1]
            H = shape[2]
            for rows in [nil, 5] do
                var l = thumbLayout(picture[1], picture[2], 6, rows)
                var name = "{picture[1]}x{picture[2]} in {W}x{H}, bar {bar}, rows {rows}"
                check("{name}: in the middle of the width and of the height", math.abs(l.pic.x + l.pic.w / 2 - W / 2) < 0.001 and math.abs(l.pic.y + l.pic.h / 2 - H / 2) < 0.001, true)
                check("{name}: with the buttons beside it", l.columns, true)
                check("{name}: and clear of the joystick", discClearOf(l.stick, l.pic), true)
            end
            var x, y, w, h = fitClearOf(picture[1], picture[2], pictureRoom())
            check("{W}x{H}: and so is it without the controls", math.abs(x + w / 2 - W / 2) < 0.001 and math.abs(y + h / 2 - H / 2) < 0.001, true)
        end
    end
end
window = {safeTop: 30}
W = 390
H = 844
check("upright the picture starts under it, still as wide", [thumbLayout(160, 144, 6).pic.y, thumbLayout(160, 144, 6).pic.w].join(","), "32,386")

window = {safeLeft: 59, safeRight: 59, safeBottom: 0}
W = 932
H = 376
var phone = thumbLayout(768, 544, 6, 5)
check("on a phone held sideways the picture has the whole height, less two pixels above and below", [phone.columns, math.abs(phone.pic.h - (H - 4)) < 0.001].join(","), "true,true")
check("the buttons are beside it, the second row's on the left and the others on the right, clear of the notch", phone.upper[1].x >= 59 and phone.upper[5].x < phone.pic.x and phone.cells[1].x >= phone.pic.x + phone.pic.w and phone.cells[6].x + phone.cells[6].w <= W - 59, true)
check("and high enough for a finger", phone.cells[1].h >= KEY_LEAST, true)
window = {}
check("with too many buttons for the sides they stay at the foot", thumbLayout(768, 544, 30, 5).columns, false)

W = 420
H = 800
var two = thumbLayout(160, 144, 2, 6)
var many = thumbLayout(160, 144, 4, 9, 2)
check("more buttons than a row holds take several, at the places of the foot row", #many.upper.filter(func(r) return math.abs(r.w - many.cells[1].w) < 0.001 end), 9)
check("the first from the top left, the last two at the end of the lowest", [many.upper[1].x, many.upper[7].x, many.upper[8].x, many.upper[9].x].map(func(x) return math.round((x - many.cells[1].x) / (many.cells[2].x - many.cells[1].x)) end).join(","), "0,0,4,5")
check("a second row has a cell for each of its buttons", #two.upper, 6)
check("and the foot row keeps its own", #two.cells, 2)
check("the second row is right above the foot row", two.upper[1].y + two.upper[1].h <= two.cells[1].y, true)
check("and both are in the area", two.upper[1].y >= 0 and two.cells[1].y + two.cells[1].h <= H, true)
check("without it there is no second row", thumbLayout(160, 144, 2).upper, nil)

print("thumbpad: ALL GREEN")
