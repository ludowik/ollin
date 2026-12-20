## The garland: an option that, each time a piece is placed, lights the blocks of the board like the bulbs of a
## Christmas tree for a moment, then turns them blue again. A block keeps its bulb as long as it stays on the board,
## so it lights in the same colour every time. Off by default, kept between two runs.

import "../lib/draw.ol"
import "../lib/menu.ol"

global garland = {
    on: false,
    key: "blockudoku.garland",
    colours: [                          ## the bulbs: red, green, gold, blue, white
        [0.86, 0.16, 0.18],
        [0.12, 0.62, 0.30],
        [0.95, 0.72, 0.12],
        [0.20, 0.45, 0.90],
        [0.92, 0.92, 0.96]
    ],
    duration: 1.5,                      ## seconds the garland lights after a piece is placed
    fade: 0.3,                          ## the last seconds of it, over which the blocks go back to the blue
    speed: 5,                           ## radians per second of a bulb's breath
    dim: 0.5,                           ## how bright a bulb is at the bottom of its breath
    sparkRate: 0.45,                    ## the sparkle runs on a slower wave than the breath, so it skips most breaths
    sparkSharp: 24,                     ## the higher, the shorter the sparkle
    at: -1000                           ## the time the last piece was placed
}

## A bulb for a cell that has just been filled: a colour and a phase drawn at random.
func lightBulb(cell)
    cell.hue = math.randInt(1, len(garland.colours))
    cell.phase = math.rand() * math.TAU
end

## How bright a bulb of phase `phase` is at time t (from garland.dim to 1), and how strong its sparkle (0 to 1).
func twinkle(phase, t)
    var breath = 0.5 + 0.5 * math.sin(t * garland.speed + phase)
    var spark = math.max(0, math.sin(t * garland.speed * garland.sparkRate + phase * 1.7)) ^ garland.sparkSharp
    return math.lerp(garland.dim, 1, breath), spark
end

## The garland starts lighting: a piece has just been placed.
func garlandStart()
    garland.at = elapsedTime
end

## Where the garland is this frame: the seconds since the last piece was placed, and the weight of the bulbs against the
## blue (1 while it lights, falling to 0 over its last `fade` seconds, 0 once it is over or switched off).
func garlandGlow()
    var age = elapsedTime - garland.at
    if not garland.on then
        return age, 0
    end
    return age, math.clamp((garland.duration - age) / garland.fade, 0, 1)
end

## The colour of a block `age` seconds after a piece was placed, its bulb weighing w against `blue`, and the strength of
## its sparkle.
func garlandTint(cell, age, w, blue)
    var light, spark = twinkle(cell.phase, age)
    var bulb = garland.colours[cell.hue]
    return mixColours([bulb[1] * light, bulb[2] * light, bulb[3] * light], blue, 1 - w), spark * w
end

## The sparkle of a block of size s at (x, y): a white dot near its top-left corner, too faint to draw below 0.02.
func drawSpark(x, y, s, spark)
    if spark > 0.02 then
        gfx.fill(1, 1, 1, spark)
        gfx.circle(x + s * 0.3, y + s * 0.28, s * 0.12)
    end
end

func restoreGarland()
    garland.on = data.get(garland.key, false)
end

## Flips the garland and keeps the choice. Says whether it is on now.
func switchGarland()
    garland.on = not garland.on
    return keepSwitch(garland)
end
