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
assert(not speedAlarm, "a machine at its real speed has no indicator")
assert(speedWall == 0 and speedEmu == 0 and speedSpent == 0, "the next reading starts from zero")

## A machine that cannot keep up: it works the whole frame and gets through three quarters of what it should.
for i = 1, 50 do
    speedAdd(0.015, 0.02, 0.02)
end
assert(near(speedShown[1], 0.75) and near(speedShown[2], 0.75), "slow motion: speed 75%, margin 0.75: got {speedShown}")
assert(speedText() == "speed 75%  margin x0.8", "rounded to a tenth: {speedText()}")
assert(speedAlarm, "a machine in slow motion has the indicator")

## It goes away by itself, but not at the first reading that is a little better: from 95% up to 98% it stays, so that it does not blink.
for i = 1, 50 do
    speedAdd(0.0194, 0.02, 0.02)
end
assert(near(speedShown[1], 0.97) and speedAlarm, "at 97% the indicator is still there")
for i = 1, 50 do
    speedAdd(0.0199, 0.02, 0.02)
end
assert(speedShown[1] > 0.98 and not speedAlarm, "at 99% it has gone")
for i = 1, 50 do
    speedAdd(0.0194, 0.02, 0.02)
end
assert(not speedAlarm, "and a reading of 97% does not bring it back: it comes when the speed falls below 95%")
for i = 1, 50 do
    speedAdd(0.0188, 0.02, 0.02)
end
assert(speedAlarm, "94% brings it back")
for i = 1, 50 do
    speedAdd(0.015, 0.02, 0.02)
end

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
