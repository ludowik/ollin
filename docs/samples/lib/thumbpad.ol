## The parts of a touch controller that a joystick and a pad of buttons share: where the picture, the joystick, the row of buttons and the two round buttons go for the shape of the
## area, the fingers (one on the joystick, others on buttons), a thumb on a disc worked out as the directions it holds, the test of a point in a disc, and the drawing of a disc and of
## a joystick with its knob. Imported with a path relative to the importing file, "../lib/thumbpad.ol".

import "area.ol"
import "touchkeys.ol"
import "gamekit.ol"

const STICK_DEAD = 0.3          ## a joystick reads nothing inside this part of its radius
const BESIDE = 8               ## the room left between the picture and the controls beside it
const BESIDE_LEAST = 0.65      ## to fit beside the picture the joystick may shrink to this part of its size, no further
const STICK_SIDE = 0.38         ## a direction is held from this part of the way across (the sine of 22.5 degrees: eight sectors)

global fingers = {}             ## finger -> what it holds: ["stick", dx, dy] for the joystick, anything the program puts there for its buttons

## Where the shared parts go, for the area as it is: upright, the picture is at the top at the full width (less, when the controls need `zoneLeast` pixels under it) and the
## controls fill what is under it; held sideways, the picture is as large as the height allows, in the middle, and the controls go beside it, or over its lower corners where the sides are too narrow. Either way the row of
## `stripCount` buttons is at the foot, above the home bar, and a program that has more buttons than one row holds asks for a second row, `upperCount` buttons, right above it.
## Gives the picture (x, y, w, h and the scale of a pixel), the joystick (centre and radius), the cells of the foot row (`cells`) and of the upper one (`upper`, nil when none was
## asked for), the width `side` that the controls have beside the picture (nil when they do not go there), the radius `r` of a round button and the margins `left` and `right`, `cy` being the height the controls are centred on.
func thumbLayout(picW, picH, stripCount, zoneLeast, upperCount = nil)
    var room = visibleH()
    var sh = math.clamp(math.min(W, room) * 0.09, 32, 46)
    var rows = 1
    if upperCount <> nil then
        rows = 2
    end
    var stripTop = room - sh * rows
    var landscape = W >= stripTop * 1.25
    var s = math.min(W / picW, stripTop / picH)
    if not landscape and zoneLeast <> nil then
        s = math.min(s, (stripTop - math.min(stripTop * 0.3, zoneLeast)) / picH)
    end
    var pw = picW * s
    var ph = picH * s
    var py = 0
    if landscape then
        py = (stripTop - ph) / 2
    end
    var left = safeLeft() + 8
    var right = W - safeRight() - 8
    var zoneTop = py + ph
    var zoneH = stripTop - zoneTop
    var R = 0
    var cy = 0
    var side = nil
    if landscape then
        R = math.clamp(stripTop * 0.2, 30, 90)
        var beside = (W - pw) / 2 - math.max(safeLeft(), safeRight()) - 8 - BESIDE
        if beside / 2.1 >= R * BESIDE_LEAST then
            side = beside
            R = math.min(R, side / 2.1)
        end
        cy = stripTop - R * 1.2 - 6
    else
        R = math.clamp(math.min(zoneH * 0.42, W * 0.2), 24, 110)
        cy = zoneTop + zoneH / 2
    end
    var rowW = W - safeLeft() - safeRight() - 8
    var upper = nil
    if upperCount <> nil then
        upper = rowOf(safeLeft() + 4, stripTop + 2, rowW, sh - 4, upperCount, 6)
    end
    return {landscape: landscape, pic: {x: (W - pw) / 2, y: py, w: pw, h: ph, s: s}, stick: {x: left + R * 1.1, y: cy, r: R}, r: R * 0.62, side: side, left: left, right: right, cy: cy,
        cells: rowOf(safeLeft() + 4, stripTop + sh * (rows - 1) + 2, rowW, sh - 4, stripCount, 6), upper: upper}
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
