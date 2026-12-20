## The garland: an option that lights the placed blocks like the bulbs of a Christmas tree, each in a colour of its
## own, breathing on its own phase, with now and then a short sparkle. Off by default, kept between two runs.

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
    speed: 2.2,                         ## radians per second of a bulb's breath
    dim: 0.5,                           ## how bright a bulb is at the bottom of its breath
    sparkRate: 0.45,                    ## the sparkle runs on a slower wave than the breath, so it skips most breaths
    sparkSharp: 24                      ## the higher, the shorter the sparkle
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

func restoreGarland()
    garland.on = data.get(garland.key, false)
end

## Flips the garland and keeps the choice. Says whether it is on now.
func switchGarland()
    garland.on = not garland.on
    data.set(garland.key, garland.on)
    return garland.on
end
