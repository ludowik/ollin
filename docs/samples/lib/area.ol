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

## The share of the area, from its foot, that the system covers with its keyboard or its bar.
func coveredShare()
    return keyboard and keyboard.covered and keyboard.covered() or 0
end

## The system keyboard of a phone is up: it has the letters, so the keys of the screen are put away and the picture takes their room.
func keyboardUp()
    return keyboard and keyboard.isUp and keyboard.isUp() or false
end

## The height that the picture and the keys share: above the system keyboard or its bar, above the home bar of the device otherwise.
func visibleH()
    return math.min(H * (1 - coveredShare()), H - safeBottom())
end

## The height that a picture may use with nothing under it: down to the edge of the device, the home bar being over it.
func pictureRoom()
    return H * (1 - coveredShare())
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

const PICTURE_GAP = 2           ## between a picture and the edges of the area

## Where a picture starts on an area taller than it is wide.
func uprightTop()
    return safeTop() + PICTURE_GAP
end

## The scale of a picture on an area taller than it is wide: it has all the width, less the gaps, and one that is taller than it is wide is as high as the area is wide.
func uprightScale(picW, picH)
    return if picW >= picH then (W - 2 * PICTURE_GAP) / picW else W / picH
end

## The place of a picture in the room `room` high, with a border of `inset` pixels round it that counts as the picture. Upright it is at the top, under the page's bar, at `uprightScale`, or smaller if
## the room is too low. On an area wider than it is tall it is in the middle, as large as the height allows, beside the button or under it, whichever leaves it larger. Gives what `fitLargest` does.
func fitClearOf(picW, picH, room, inset = 0)
    if not isLandscape() then
        var top = uprightTop()
        var full = uprightScale(picW, picH) * picW
        var s = math.min((full - 2 * inset) / picW, (room - top - PICTURE_GAP - 2 * inset) / picH)
        return (W - picW * s) / 2, top + inset, picW * s, picH * s, s
    end
    var gap = PICTURE_GAP + inset
    var beside = (if safeTop() > 0 then CORNER else 0) + gap
    var under = safeTop() + gap
    return fitLargest(picW, picH, [rectOf(beside, gap, W - 2 * beside, room - 2 * gap), rectOf(gap, under, W - 2 * gap, room - 2 * under)])
end

func firstOf(list, n)
    return list.filter(func(r, i) return i <= n end)
end

const FOOT_CELLS = 6            ## the places for buttons in a row at the foot of the area: a button is at the same one on every machine, however many it has

## The height of such a row, and the rectangles of the first `n` places of the lowest, over the home bar.
func footHeight()
    return math.clamp(math.min(W, visibleH()) * 0.1, 32, 50)
end

func footRow(n)
    return firstOf(wideRow(math.max(n, FOOT_CELLS), 0), n)
end

## The same row, `up` rows above the lowest, shared by `n` rectangles.
func wideRow(n, up)
    return rowOf(safeLeft() + 4, visibleH() - (up + 1) * footHeight() + 2, W - safeLeft() - safeRight() - 8, footHeight() - 4, n, 6)
end

## The rows that `n` more take above it, and their rectangles, at the same places: from the top left, but for the last `aside` of them, which end the lowest row.
func footRowsFor(n)
    return math.ceil(n / FOOT_CELLS)
end

func wideRows(n, aside = 0)
    var cells = []
    for up = footRowsFor(n), 1, -1 do
        cells = cells.concat(wideRow(FOOT_CELLS, up))
    end
    return cells.filter(func(r, i) return i <= n - aside or i > #cells - aside end)
end

## The top of the buttons that are beside the picture.
func buttonsTop()
    return safeTop() + 8
end

## `n` rectangles of the height `h` in rows of two, from the top left, in the width `w`.
func pairsOf(x, y, w, h, n, gap)
    var list = []
    for i = 1, n do
        list.push(rowOf(x, y + (i - 1) // 2 * (h + gap), w, h, 2, gap)[1 + (i - 1) % 2])
    end
    return list
end

## The rectangles `rects` with the names of the buttons they are: [{name, rect}].
func namedRects(names, rects)
    var list = []
    for i, name in names do
        list.push({name: name, rect: rects[i]})
    end
    return list
end

## The name of the button of `list` (`namedRects`) that the point is on, or nil.
func namedRectAt(list, x, y)
    for b in list do
        if inRect(x, y, b.rect) then
            return b.name
        end
    end
    return nil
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

## Rows of buttons, each [rectangles, action], the rectangles being nil for a row that is not shown: the action of the one that was hit is given its place in the row. Whether one was.
func pressRows(rows, x, y)
    for row in rows do
        var i = if row[1] <> nil then rectIndexAt(row[1], x, y) else nil
        if i <> nil then
            row[2](i)
            return true
        end
    end
    return false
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
