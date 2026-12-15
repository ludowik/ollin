## The parts of a touch controller that a joystick and a pad of buttons share: a thumb on a disc worked out as the directions it holds, the test of a point in a disc, and the
## drawing of a disc and of a joystick with its knob. Imported with a path relative to the importing file, "../lib/thumbpad.ol".

const STICK_DEAD = 0.3          ## a joystick reads nothing inside this part of its radius
const STICK_SIDE = 0.38         ## a direction is held from this part of the way across (the sine of 22.5 degrees: eight sectors)

func inCircle(x, y, c)
    var dx = x - c.x
    var dy = y - c.y
    return dx * dx + dy * dy <= c.r * c.r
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
