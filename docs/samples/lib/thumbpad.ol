## The parts of a touch controller that a joystick and a pad of buttons share: where the picture, the joystick, the row of buttons and the two round buttons go for the shape of the
## area, the fingers (one on the joystick, others on buttons), a thumb on a disc worked out as the directions it holds, the test of a point in a disc, and the drawing of a disc and of
## a joystick with its knob. Imported with a path relative to the importing file, "../lib/thumbpad.ol".

import "area.ol"
import "touchkeys.ol"
import "gamekit.ol"

const STICK_DEAD = 0.3          ## a joystick reads nothing inside this part of its radius
const MARGIN = 8                ## between the controls and the edge of the area, and between them and the picture beside them
const STICK_WIDTH = 2.1         ## what the joystick takes from the margin inwards, in radii: a tenth of one is left at the edge
const STICK_LEAST = 0.75        ## to leave a larger picture beside it the joystick may shrink to this part of its size, no further
const ZONE_LEAST = 190          ## the room under the picture for the controls is at least this (less on a short area), even if the picture must be smaller than the width allows
const STICK_SIDE = 0.38         ## a direction is held from this part of the way across (the sine of 22.5 degrees: eight sectors)

global fingers = {}             ## finger -> what it holds: ["stick", dx, dy] for the joystick, anything the program puts there for its buttons

const KEY_LEAST = 34            ## a button beside the picture is at least this high, or there are no buttons there
const KEY_MOST = 46

## The layout with the buttons beside the picture, nil when they do not fit there.
func columnLayout(picW, picH, stripCount, upperCount)
    var room = visibleH()
    var full = pictureRoom()
    var left = safeLeft() + MARGIN
    var right = W - safeRight() - MARGIN
    var taken = math.max(left, W - right) + MARGIN
    var R = math.clamp(room * 0.2, 30, 90)
    var s = math.min((W - 2 * (taken + R * STICK_LEAST * STICK_WIDTH)) / picW, full / picH)
    var pw = picW * s
    var ph = picH * s
    var side = (W - pw) / 2 - taken
    R = math.min(R, side / STICK_WIDTH)
    var cy = room - R * 1.2 - 12
    var g = {pic: {x: (W - pw) / 2, y: (full - ph) / 2, w: pw, h: ph, s: s}, stick: {x: left + R * (STICK_WIDTH - 1), y: cy, r: R}, r: R * 0.62, side: side, left: left,
        right: right, cy: cy, foot: room - MARGIN, upper: nil, columns: true}
    var one, other = buttonPair(g, 1)
    var top = math.min(cy - R, math.min(one.y, other.y) - g.r)
    var rows = math.ceil(math.max(stripCount, upperCount or 0) / 2)
    var first = safeTop() + MARGIN
    var h = math.min(KEY_MOST, (top - first) / rows - MARGIN)
    if h < KEY_LEAST then
        return nil
    end
    g.cells = pairsOf(right - side, first, side, h, stripCount, 6)
    if upperCount <> nil then
        g.upper = pairsOf(left, first, side, h, upperCount, 6)
    end
    return g
end

## Where the shared parts go, for the area as it is. The controls are never over the picture. On an area wider than it is tall they are beside it, and it is in the middle, in width and in height. Otherwise they are beside it or under it, the picture being at the top (below what the page has there, `safeTop`); whichever leaves the picture larger. The row of `stripCount` buttons is at the foot, above the home bar, and a program that has more buttons
## than one row holds asks for a second row, `upperCount` buttons, right above it. On an area that is wide and low those rows would cost the picture its height: when it is larger without them, and always on one wider than it is tall if they are high enough there, the buttons
## stand in rows of two above the controls instead (`columns`), the second row's on the left and the others on the right, and the picture has the whole height.
## Gives the picture (x, y, w, h and the scale of a pixel), the joystick (centre and radius), the cells of the foot row (`cells`) and of the upper one (`upper`, nil when none was
## asked for), the top of the rows (`foot`), where the round controls end at the lowest, the radius `r` of a round button, the margins `left` and `right`, the width `side` that the controls have between a margin and the picture
## beside them (nil when they are under it), `cy` being the height they are centred on.
func thumbLayout(picW, picH, stripCount, upperCount = nil)
    var room = visibleH()
    var sh = math.clamp(math.min(W, room) * 0.09, 32, 46)
    var rows = 1
    if upperCount <> nil then
        rows = 2
    end
    var foot = room - sh * rows
    var left = safeLeft() + MARGIN
    var right = W - safeRight() - MARGIN
    var R = math.clamp(foot * 0.2, 30, 90)
    var taken = math.max(left, W - right) + MARGIN
    var middle = foot / 2
    var most = foot
    if isLandscape() then
        middle = pictureRoom() / 2
        most = 2 * (foot - middle)
    end
    var beside = math.min((W - 2 * (taken + R * STICK_LEAST * STICK_WIDTH)) / picW, most / picH)
    var above = math.min(W / picW, (foot - safeTop() - math.min(foot * 0.3, ZONE_LEAST)) / picH)
    var sideways = isLandscape() or beside >= above
    var s = sideways and beside or above
    var columns = columnLayout(picW, picH, stripCount, upperCount)
    if columns <> nil and (isLandscape() or columns.pic.s > s * 1.01) then
        return columns
    end
    var pw = picW * s
    var ph = picH * s
    var py = safeTop()
    var side = nil
    var cy = 0
    if sideways then
        py = middle - ph / 2
        side = (W - pw) / 2 - taken
        R = math.min(R, side / STICK_WIDTH)
        cy = foot - R * 1.2 - 6
    else
        var zoneH = foot - py - ph
        R = math.clamp(math.min(zoneH * 0.42, W * 0.2), 24, 110)
        cy = py + ph + zoneH / 2
    end
    var rowW = W - safeLeft() - safeRight() - 8
    var upper = nil
    if upperCount <> nil then
        upper = rowOf(safeLeft() + 4, foot + 2, rowW, sh - 4, upperCount, 6)
    end
    return {pic: {x: (W - pw) / 2, y: py, w: pw, h: ph, s: s}, stick: {x: left + R * (STICK_WIDTH - 1), y: cy, r: R}, r: R * 0.62, side: side, left: left,
        right: right, cy: cy, foot: foot, cells: rowOf(safeLeft() + 4, foot + sh * (rows - 1) + 2, rowW, sh - 4, stripCount, 6), upper: upper, columns: false}
end

## The two round buttons of the layout `g`, on the right: the outer one, then the inner one, which is lower (`lean` 1) or higher (-1). Beside a picture that leaves little room they
## stand more under one another, as far apart.
func buttonPair(g, lean)
    var r = g.r
    var dx = r * 2.2
    var dy = r * 0.9
    if g.side <> nil and g.side - r * 2.1 < dx then
        var apart = math.hypot(dx, dy)
        dx = g.side - r * 2.1
        dy = math.sqrt(apart * apart - dx * dx)
    end
    var cy = math.min(g.cy, g.foot - dy / 2 - r)
    var outer = g.right - r * 1.1
    return {x: outer, y: cy - lean * dy / 2, r: r}, {x: outer - dx, y: cy + lean * dy / 2, r: r}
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

func inCircle(x, y, c)
    var dx = x - c.x
    var dy = y - c.y
    return dx * dx + dy * dy <= c.r * c.r
end

## Whether the point is where a thumb may go down for the joystick `c`: the disc, and half as much again around it.
func inStickZone(x, y, c)
    var dx = x - c.x
    var dy = y - c.y
    return dx * dx + dy * dy <= c.r * c.r * 2.25
end

## The finger `id` is on the joystick `c`, at (x, y).
func holdStick(id, x, y, c)
    fingers[id] = ["stick", x - c.x, y - c.y]
end

## Where the thumb on the joystick is from its centre, as [dx, dy], or nil when none is.
func heldKnob()
    for id, f in fingers do
        if f[1] == "stick" then
            return [f[2], f[3]]
        end
    end
    return nil
end

## The finger `id` lets go: whether it held something.
func liftFinger(id)
    if fingers[id] == nil then
        return false
    end
    fingers[id] = nil
    return true
end

## The directions held (bits 0-3: up, right, down, left) when the thumb is `dx`, `dy` from the centre of a joystick of radius `radius`.
func stickDirs(dx, dy, radius)
    var m = math.sqrt(dx * dx + dy * dy)
    if m < radius * STICK_DEAD then
        return 0
    end
    var ux = dx / m
    var uy = -dy / m
    var dirs = 0
    if uy > STICK_SIDE then
        dirs = dirs | 1
    end
    if ux > STICK_SIDE then
        dirs = dirs | 2
    end
    if uy < -STICK_SIDE then
        dirs = dirs | 4
    end
    if ux < -STICK_SIDE then
        dirs = dirs | 8
    end
    return dirs
end

func drawDisc(c, fill, stroke)
    gfx.strokeSize(2)
    gfx.fill(fill)
    gfx.stroke(stroke)
    gfx.circle(c.x, c.y, c.r)
    gfx.noStroke()
end

## A joystick of the disc `c`, its knob at `held` (the thumb's distance from the centre as [dx, dy]) or in the middle when `held` is nil.
func drawStick(c, held, base, edge)
    drawDisc(c, base, edge)
    var kx = c.x
    var ky = c.y
    if held <> nil then
        var d = math.sqrt(held[1] * held[1] + held[2] * held[2])
        if d > 0 then
            var m = math.min(d, c.r)
            kx += held[1] / d * m
            ky += held[2] / d * m
        end
    end
    drawDisc({x: kx, y: ky, r: c.r * 0.38}, Color(1, 1, 1, 0.45), edge)
end

## A round button of the disc `c` with its letter, brighter when `held`; `rgb` is its colour as [red, green, blue].
func drawRoundButton(c, held, rgb, text, edge)
    var alpha = 0.35
    if held then
        alpha = 0.7
    end
    drawDisc(c, Color(rgb[1], rgb[2], rgb[3], alpha), edge)
    label(text, c.x, c.y, 16, Color(1), "center")
end
