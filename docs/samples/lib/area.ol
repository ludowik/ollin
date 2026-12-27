## The rectangles of a screen, the size of the area they were laid out for, and the height a field takes from the shape of the area.

func rectOf(x, y, w, h)
    return {x: x, y: y, w: w, h: h}
end

func inRect(x, y, r)
    return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
end

## Whether two rectangles have a part in common; side by side they have none.
func overlap(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

## How far the parts of the screen that the device may cut off (a notch, rounded corners, the home bar) reach into the area, which the host measures.
## A program draws over the whole area and keeps what must be touched out of these margins. Zero where the host says nothing (a desktop, a test).
func safeLeft()
    return window and window.safeLeft or 0
end

func safeRight()
    return window and window.safeRight or 0
end

func safeTop()
    return window and window.safeTop or 0
end

func safeBottom()
    return window and window.safeBottom or 0
end

## A picture of `picW` by `picH` as large as it can be in one of the `rooms`, a list of rectangles, and in the middle of it (the first of two that are as good): x, y, width, height
## and the scale.
func fitLargest(picW, picH, rooms)
    var best = nil
    var s = 0
    for r in rooms do
        var own = math.min(r.w / picW, r.h / picH)
        if best == nil or own > s then
            best = r
            s = own
        end
    end
    return best.x + (best.w - picW * s) / 2, best.y + (best.h - picH * s) / 2, picW * s, picH * s, s
end

## `n` rectangles side by side in a row `w` wide, `gap` apart, each as high as `h`: a pair of buttons, a choice of levels.
func rowOf(x, y, w, h, n, gap)
    var each = (w - (n - 1) * gap) // n
    var list = []
    for i = 1, n do
        list.push(rectOf(x + (i - 1) * (each + gap), y, each, h))
    end
    return list
end

func isLandscape()
    return W > H
end

const CORNER = 60               ## what the page's button takes of the width at the top right of the area, over the height safeTop() (docs/views/run.html)

## The place of a picture as large as the room `room` high allows, in the middle, `inset` pixels being left round it, and clear of what stands in the top corners: `side` wide and
## `top` high, besides the page's button. It is beside that or under it, whichever leaves the picture larger; on an area wider than it is tall it stays in the middle of the height too. Gives what `fitLargest` does.
func fitClearOf(picW, picH, room, side = 0, top = 0, inset = 0)
    if safeTop() > 0 then
        side = math.max(side, CORNER)
        top = math.max(top, safeTop())
    end
    var beside = side + inset
    var under = top + inset
    var foot = isLandscape() and under or inset
    return fitLargest(picW, picH, [rectOf(beside, inset, W - 2 * beside, room - 2 * inset), rectOf(inset, under, W - 2 * inset, room - under - foot)])
end

## `n` rectangles of the height `h` in rows of two, from the top left, in the width `w`.
func pairsOf(x, y, w, h, n, gap)
    var list = []
    for i = 1, n do
        list.push(rowOf(x, y + (i - 1) // 2 * (h + gap), w, h, 2, gap)[1 + (i - 1) % 2])
    end
    return list
end

## The place in a list of rectangles of the first that holds the point, or nil.
func rectIndexAt(list, x, y)
    for i, r in list do
        if inRect(x, y, r) then
            return i
        end
    end
    return nil
end

## The first of a list of rectangles that holds the point, or nil.
func rectAt(list, x, y)
    for r in list do
        if inRect(x, y, r) then
            return r
        end
    end
    return nil
end

## The height of a field `fieldW` wide for an area of w x h pixels: as tall as the shape of the area asks, within `low` and `high`, so that
## a tall screen is filled and a wide one is not stretched. An area with no width yet gets `low`.
func fitHeight(fieldW, w, h, low, high)
    if w <= 0 then
        return low
    end
    return math.floor(math.clamp(fieldW * h / w, low, high))
end

## True when W or H differ from the area `cache` (a map with w and h) was laid out for, which it then remembers: what depends
## on the area alone is computed again only then.
func areaChanged(cache)
    if W == cache.w and H == cache.h then
        return false
    end
    cache.w = W
    cache.h = H
    return true
end
