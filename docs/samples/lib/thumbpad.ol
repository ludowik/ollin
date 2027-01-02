## The parts of a touch controller that a joystick and a pad of buttons share: where the picture, the joystick, the row of buttons and the two round buttons go for the shape of the
## area, the fingers (one on the joystick, others on buttons), a thumb on a disc worked out as the directions it holds, the test of a point in a disc, and the drawing of a disc and of
## a joystick with its knob. Imported with a path relative to the importing file, "../lib/thumbpad.ol".

import "area.ol"
import "gamekit.ol"
import "hostkeys.ol"

const STICK_DEAD = 0.3          ## a joystick reads nothing inside this part of its radius
const MARGIN = 8                ## between the controls and the edge of the area, and between them and the picture beside them
const STICK_WIDTH = 2.1         ## what the joystick takes from the margin inwards, in radii: a tenth of one is left at the edge
const STICK_LEAST = 0.75        ## to leave a larger picture beside it the joystick may shrink to this part of its size, no further
const ZONE_LEAST = 190          ## the room under the picture for the controls is at least this (less on a short area), even if the picture must be smaller than the width allows
const STICK_SIDE = 0.38         ## a direction is held from this part of the way across (the sine of 22.5 degrees: eight sectors)

global fingers = {}             ## finger -> what it holds: ["stick", dx, dy] for the joystick, anything the program puts there for its buttons

const PAIR_HIGH = 2.48          ## what the two round buttons take of the height at the most, as steep as they come (`buttonPair`), in radii of the joystick
const KEY_LEAST = 26            ## a button beside the picture is at least this high, or there are no buttons there
const KEY_MOST = 46
const COLUMN_ROWS = 4           ## the rows of two that the buttons beside the picture are made to fit in, however many they are: they are at the same place on every machine

## The radius of a joystick beside the picture, before it shrinks, when the controls end at the height `foot`.
func fullRadius(foot)
    return math.clamp(foot * 0.2, 30, 90)
end

## The controls beside the picture, which is `most` high at most and in the middle of the height `middle`; the joystick ends `gap` above `foot`.
func besideLayout(picW, picH, most, middle, foot, gap)
    var left = safeLeft() + MARGIN
    var right = W - safeRight() - MARGIN
    var taken = math.max(left, W - right) + MARGIN
    var R = fullRadius(foot)
    var s = math.min((W - 2 * (taken + R * STICK_LEAST * STICK_WIDTH)) / picW, most / picH)
    var side = (W - picW * s) / 2 - taken
    R = math.min(R, side / STICK_WIDTH)
    return layoutOf(picW, picH, s, middle - picH * s / 2, R, foot - R * 1.2 - gap, foot, side)
end

## What `thumbLayout` gives, but for the buttons: the picture at the scale `s` and the height `py`, a joystick of the radius `R` centred on the height `cy`.
func layoutOf(picW, picH, s, py, R, cy, foot, side)
    var left = safeLeft() + MARGIN
    var w = picW * s
    return {pic: {x: (W - w) / 2, y: py, w: w, h: picH * s, s: s}, stick: {x: left + R * (STICK_WIDTH - 1), y: cy, r: R}, r: R * 0.62, side: side, left: left,
        right: W - safeRight() - MARGIN, cy: cy, foot: foot, upper: nil, columns: false}
end

## The layout with the buttons beside the picture, nil when they do not fit there.
func columnLayout(picW, picH, stripCount, upperCount, aside)
    var g = besideLayout(picW, picH, pictureRoom() - 2 * PICTURE_GAP, pictureRoom() / 2, visibleH(), 12)
    g.foot = visibleH() - MARGIN
    g.columns = true
    ## The size of the buttons is that of the largest controls, whatever the picture.
    var R = fullRadius(visibleH())
    var rows = math.max(COLUMN_ROWS, math.ceil(math.max(stripCount + aside, (upperCount or 0) - aside) / 2))
    var h = math.min(KEY_MOST, (g.foot - R * PAIR_HIGH - buttonsTop()) / rows - 6)
    if h < KEY_LEAST then
        return nil
    end
    var w = R * STICK_LEAST * STICK_WIDTH
    var onRight = pairsOf(g.right - w, buttonsTop(), w, h, stripCount + aside, 6)
    g.cells = firstOf(onRight, stripCount)
    if upperCount <> nil then
        g.upper = pairsOf(g.left, buttonsTop(), w, h, upperCount - aside, 6).concat(onRight.filter(func(r, i) return i > stripCount end))
    end
    return g
end

## Where the shared parts go, for the area as it is. The controls are never over the picture. On an area wider than it is tall they are beside it, and it is in the middle, in width and in height, as
## high as the area unless that leaves them no room. Upright the picture is at the top, at `uprightScale`, with the controls under it; when the area is too low for that, they are under it or beside it, whichever
## leaves it larger. The row of `stripCount` buttons is at the foot, above the home bar, and a program that has more buttons than one row holds asks for `upperCount` more, in rows of at most FOOT_CELLS right above it.
## Beside the picture the buttons stand in rows of two above the controls instead (`columns`), if they are high enough there: the upper ones on the left, but for the last `aside` of them, which follow the others on the right.
## Gives the picture (x, y, w, h and the scale of a pixel), the joystick (centre and radius), the cells of the foot row (`cells`) and of the upper one (`upper`, nil when none was
## asked for), the top of the rows (`foot`), where the round controls end at the lowest, the radius `r` of a round button, the margins `left` and `right`, the width `side` that the controls have between a margin and the picture
## beside them (nil when they are under it), `cy` being the height they are centred on.
func thumbLayout(picW, picH, stripCount, upperCount = nil, aside = 0)
    var foot = visibleH() - footHeight() * (1 + footRowsFor(upperCount or 0))
    var middle = foot / 2
    var most = foot - 2 * PICTURE_GAP
    if isLandscape() then
        middle = pictureRoom() / 2
        most = 2 * (foot - middle - PICTURE_GAP)
    end
    var g = besideLayout(picW, picH, most, middle, foot, 6)
    var columns = columnLayout(picW, picH, stripCount, upperCount, aside)
    if columns <> nil and (isLandscape() or columns.pic.s > g.pic.s * 1.01) then
        g = columns
    end
    if not isLandscape() then
        var py = uprightTop()
        var full = uprightScale(picW, picH)
        var above = math.min(full, (foot - py - math.min(foot * 0.3, ZONE_LEAST)) / picH)
        if above == full or above > g.pic.s then
            var zoneH = foot - py - picH * above
            var R = math.clamp(math.min(zoneH * 0.42, W * 0.2), 24, 110)
            g = layoutOf(picW, picH, above, py, R, py + picH * above + zoneH / 2, foot, nil)
        end
    end
    if g.columns then
        return g
    end
    g.cells = footRow(stripCount)
    if upperCount <> nil then
        g.upper = wideRows(upperCount, aside)
    end
    return g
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

## Whether the point is in the disc `c`, or in one `reach` times as large.
func inCircle(x, y, c, reach = 1)
    return math.hypot(x - c.x, y - c.y) <= c.r * reach
end

## Whether the point is where a thumb may go down for the joystick `c`: the disc, and half as much again around it.
func inStickZone(x, y, c)
    return inCircle(x, y, c, 1.5)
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

## The same for the program: `padSync` works out what the fingers hold, and `padLayout` where the parts are.
func padRelease(id)
    if liftFinger(id) then
        padSync()
    end
end

## The finger `id` moved to (x, y): whether it is the one on the joystick, which follows it.
func stickMoved(id, x, y)
    if fingers[id] == nil or fingers[id][1] <> "stick" then
        return false
    end
    holdStick(id, x, y, padLayout().stick)
    padSync()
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

const CROSS = ["up", "right", "down", "left"]

## The same bits for what the cross and the left stick of a game controller hold.
func controllerDirs()
    var x, y = gamepad.stick("left")
    var dirs = stickDirs(x, y, 1)
    for i, name in CROSS do
        if hostButtonHeld(name) then
            dirs = dirs | (1 << (i - 1))
        end
    end
    return dirs
end

## The digit that the right stick of the controller holds, nil for none: many games ask for one before they begin. 1 is up, then 2, 3 and 4 go round as a clock does.
func controllerDigit()
    var x, y = gamepad.stick("right")
    var at = [1, 2, 4, 8].indexOf(stickDirs(x, y, 1))
    return if at <> nil then "{at}" else nil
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
    label(text, c.x, c.y, fittingSize(text, c.r * 1.8, 16), Color(1), "center")
end
