## The rectangles of a screen, the area they were laid out for, and the height of a field (docs/samples/lib/area.ol).

import "area.ol"

var r = rectOf(10, 20, 30, 40)
assert(r.x == 10 and r.y == 20 and r.w == 30 and r.h == 40)
assert(inRect(10, 20, r) and inRect(40, 60, r) and inRect(25, 40, r), "the edges belong to the rectangle")
assert(not inRect(9, 40, r) and not inRect(41, 40, r) and not inRect(25, 19, r) and not inRect(25, 61, r))

var list = [{name: "a", x: 0, y: 0, w: 10, h: 10}, {name: "b", x: 20, y: 0, w: 10, h: 10}]
assert(rectAt(list, 5, 5).name == "a" and rectAt(list, 25, 5).name == "b", "the rectangle that holds the point")
assert(rectAt(list, 15, 5) == nil and rectAt([], 5, 5) == nil, "none when the point is in no rectangle")

assert(rectIndexAt(list, 25, 5) == 2 and rectIndexAt(list, 5, 5) == 1 and rectIndexAt(list, 15, 5) == nil and rectIndexAt([], 5, 5) == nil, "and its place in the list")

var row = rowOf(10, 20, 100, 30, 3, 5)
assert(#row == 3 and row[1].x == 10 and row[1].w == 30 and row[2].x == 45 and row[3].x == 80 and row[3].x + row[3].w == 110, "three of 30 and two gaps of 5 fill 100, with the remainder at the right edge")
assert(row[1].y == 20 and row[3].h == 30 and rowOf(0, 0, 10, 4, 1, 3)[1].w == 10, "a row of one is the whole width")

var cache = {w: -1, h: -1}
assert(areaChanged(cache) and cache.w == W and cache.h == H, "the first look at an area is a change")
assert(not areaChanged(cache), "and the same area is none")
cache.w = W + 1
assert(areaChanged(cache) and not areaChanged(cache), "a different width is one change")
assert(fitHeight(400, 400, 800, 600, 900) == 800 and fitHeight(400, 390, 844, 600, 780) == 780 and fitHeight(400, 1000, 500, 600, 780) == 600, "as tall as the shape asks, within the bounds")
assert(fitHeight(224, 224, 300, 0, 1000) == 300 and typeof(fitHeight(400, 390, 700, 0, 1000)) == "int", "a whole number of pixels")
assert(fitHeight(400, 0, 0, 600, 800) == 600, "no width yet: the lowest height, not a division by zero")
## A picture goes to the room where it is the larger, whole and in the middle.
var px, py, pw, ph, ps = fitLargest(100, 50, [rectOf(0, 0, 100, 400), rectOf(10, 20, 300, 100)])
assert(ps == 2 and pw == 200 and ph == 100 and px == 60 and py == 20, "the second room holds it twice as large")
px, py, pw, ph, ps = fitLargest(100, 50, [rectOf(5, 0, 100, 50), rectOf(500, 0, 100, 50)])
assert(px == 5 and ps == 1, "of two that are as good, the first")
px, py, pw, ph, ps = fitLargest(100, 50, [rectOf(0, 0, -20, 50), rectOf(0, 0, 50, 50)])
assert(ps == 0.5 and py == 12.5, "a room with no width is never the one")

## The page's button at the top right: the picture is under it or beside it, whichever leaves it larger.
window = {safeTop: 30}
W = 400
H = 800
px, py, pw, ph = fitClearOf(100, 50, 800)
assert(pw == 396 and px == 2 and py == 40, "upright, the picture keeps the whole width, less two pixels on each side, and is lower")
W = 900
H = 400
px, py, pw, ph = fitClearOf(100, 100, 400)
assert(ph == 396 and py == 2 and px + pw <= 900 - CORNER, "sideways, it keeps the whole height, less two pixels above and below, beside the button")
window = nil
W = 400
H = 800
px, py, pw, ph = fitClearOf(100, 100, 800)
assert(pw == 396 and py == 10, "without the button it has everything")
px, py, pw, ph = fitClearOf(80, 100, 800)
assert(ph == 400 and px == 40, "one that is taller than it is wide is as high as the area is wide, in the middle")
px, py, pw, ph = fitClearOf(100, 50, 800, 10)
assert(pw == 376 and px == 12 and py == 20, "a border counts as the picture")

print("area ok")
