## Where everything is on the table of FreeCell (docs/samples/freecell/layout.ol), on the areas it is played in.

import "layout.ol"

func overlap(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

for area in [[390, 844], [360, 640], [844, 390], [667, 375], [768, 1024], [1024, 768], [1280, 720], [1920, 1080], [320, 480]] do
    var w = area[1]
    var h = area[2]
    var lay = freecellLayout(w, h)
    var name = "{w}x{h}"
    var cardH = lay.w * CARD_RATIO
    assert(#lay.spots == 16, name)
    var rects = [lay.bar]
    for i, spot in lay.spots do
        rects.push(rectOf(spot.x, spot.y, lay.w, cardH))
        assert(spot.y + cardH + (i > 8 and 10 * cardH * FAN_LEAST or 0) <= lay.reach + 0.001 and lay.reach < lay.bar.y, "{name}: a column of {ROWS_SHOWN} cards holds above the bar")
        assert((spot.fan > 0) == (i > 8), "{name}: only the columns show their cards")
    end
    for i, a in rects do
        assert(a.x >= 0 and a.x + a.w <= w and a.y >= 0 and a.y + a.h <= h, "{name}: {i} is in the area")
        for j = i + 1, #rects do
            assert(not overlap(a, rects[j]), "{name}: {i} and {j} are apart")
        end
    end
    for _, r in lay.buttons do
        assert(r.x >= lay.bar.x + 100 and r.x + r.w <= lay.bar.x + lay.bar.w + 0.001 and r.w >= 44, "{name}: the buttons are in the bar, large enough for a finger")
    end
end

var phone = freecellLayout(390, 844)
assert(phone.spots[1].y == phone.spots[8].y and phone.spots[9].y > phone.spots[1].y and phone.w >= 42, "a phone that stands has the cells above the columns")
var lying = freecellLayout(844, 390)
assert(lying.spots[1].x == lying.spots[4].x and lying.spots[9].y == lying.spots[1].y and lying.w >= 50, "one that lies has them beside")

print("freecell layout: ALL GREEN")
