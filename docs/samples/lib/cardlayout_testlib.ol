## What the layout of every patience game must satisfy, whatever its piles: call checkCardLayout for each area of TEST_AREAS.

import "cardlayout.ol"

const TEST_AREAS = [[390, 844], [360, 640], [844, 390], [667, 375], [768, 1024], [1024, 768], [1280, 720], [1920, 1080], [320, 480]]

func overlap(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

## `lay` is the layout for w x h, of `piles` piles; those from the `firstColumn`-th show their cards, and hold `rows` of them.
func checkCardLayout(lay, w, h, piles, firstColumn, rows)
    var name = "{w}x{h}"
    var cardH = lay.w * CARD_RATIO
    assert(#lay.spots == piles, "{name}: a place for each pile")
    var rects = [lay.bar]
    for i, spot in lay.spots do
        var column = i >= firstColumn
        rects.push(rectOf(spot.x, spot.y, lay.w, cardH))
        assert((spot.fan > 0) == column, "{name}: only the columns show their cards")
        var most = cardH + (column and (rows - 1) * cardH * FAN_LEAST or 0)
        assert(spot.y + most <= lay.reach + 0.001 and lay.reach < lay.bar.y, "{name}: a column of {rows} cards holds above the bar")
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
