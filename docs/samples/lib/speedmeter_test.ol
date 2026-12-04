## The speed indicator (docs/samples/lib/speedmeter.ol): what a reading says of a machine that keeps up, of one that has room to spare, and of one in slow motion.

import "speedmeter.ol"

func near(a, b)
    return math.abs(a - b) < 0.0001
end

speedReset()
assert(speedShown == nil and speedText() == "", "nothing is shown before a reading")

## Frames of a fiftieth of a second, the machine run for a fiftieth of its own time in a fifth of that in work: real speed, and a margin of 5.
for i = 1, 49 do
    speedAdd(0.02, 0.004, 0.02)
end
assert(speedShown == nil, "a reading needs a second of the program")
speedAdd(0.02, 0.004, 0.02)
assert(near(speedShown[1], 1) and near(speedShown[2], 5), "real speed with a margin of 5: got {speedShown}")
assert(speedText() == "speed 100%  margin x5", "as text: {speedText()}")
assert(speedWall == 0 and speedEmu == 0 and speedSpent == 0, "the next reading starts from zero")

## A machine that cannot keep up: it works the whole frame and gets through three quarters of what it should.
for i = 1, 50 do
    speedAdd(0.015, 0.02, 0.02)
end
assert(near(speedShown[1], 0.75) and near(speedShown[2], 0.75), "slow motion: speed 75%, margin 0.75: got {speedShown}")
assert(speedText() == "speed 75%  margin x0.8", "rounded to a tenth: {speedText()}")

## A frame that took longer than the machine's time (the host lagged) is a slower reading, not a faster one.
for i = 1, 11 do
    speedAdd(0.02, 0.004, 0.1)
end
assert(near(speedShown[1], 0.2), "a lagging host gives a speed below 100%: got {speedShown}")

## No work measured: the margin is capped, not infinite.
speedReset()
speedAdd(1, 0, 1)
assert(speedShown[2] == 99, "no measurable work gives the cap, not a division by zero")

assert(speedColor() <> nil)
speedReset()
print("speedmeter: ALL GREEN")
