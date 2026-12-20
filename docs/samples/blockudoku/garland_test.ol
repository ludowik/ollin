## The garland of the Blockudoku sample: a bulb stays between its dim and full light, its sparkle between 0 and 1,
## two bulbs on different phases do not light together, and the switch is kept between two runs.

import "garland.ol"

var cell = {}
for n = 1, 50 do
    lightBulb(cell)
    assert(cell.hue >= 1 and cell.hue <= len(garland.colours), "hue {cell.hue} out of the palette")
    assert(cell.phase >= 0 and cell.phase < math.TAU)
end

var sparked = false
var apart = false
for step = 0, 400 do
    var t = step * 0.05
    var a, spark = twinkle(0, t)
    var b = twinkle(2, t)
    assert(a >= garland.dim and a <= 1, "light {a} at t = {t}")
    assert(spark >= 0 and spark <= 1, "sparkle {spark} at t = {t}")
    sparked = sparked or spark > 0.9
    apart = apart or math.abs(a - b) > 0.2
end
assert(sparked, "a bulb never sparkles")
assert(apart, "two phases light together")

var was = data.get(garland.key, false)
restoreGarland()
assert(garland.on == was)
assert(switchGarland() == not was and data.get(garland.key) == not was, "the switch is kept")
switchGarland()
assert(data.get(garland.key) == was)
print("blockudoku garland ok")
