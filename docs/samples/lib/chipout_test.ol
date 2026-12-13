## The output stage shared by the sound chips (docs/samples/lib/chipout.ol).

import "chipout.ol"
import "emu_testlib.ol"

func near(a, b)
    return math.abs(a - b) < 0.000001
end

## A level held for long is taken out by the coupling, and the step at its start is heard: a first-order high pass.
var held = [1.0].repeat(2000)
var x1, y1 = highPassScale(held, 0.0, 0.0, 0.99, 0.5)
check("the filter keeps all the samples", #held, 2000)
assert(near(held[1], 0.5), "the first sample is the step, scaled by the gain")
assert(held[2000] < 0.0001, "a constant level fades out")
check("the memory of the filter is the last input", x1, 1.0)
assert(near(y1, held[2000] / 0.5), "and the last output before the gain")

## The memory carries from one call to the next: two halves are the same as the whole.
var whole = [0.0, 1.0, 1.0, 0.0, -1.0, 0.5].repeat(1)
var a = [0.0, 1.0, 1.0]
var b = [0.0, -1.0, 0.5]
var ax, ay = highPassScale(a, 0.0, 0.0, 0.9, 1.0)
highPassScale(b, ax, ay, 0.9, 1.0)
highPassScale(whole, 0.0, 0.0, 0.9, 1.0)
check("the first half of a split run is the first half of the whole", a.join(","), [whole[1], whole[2], whole[3]].join(","))
check("and the second half goes on from the memory", b.join(","), [whole[4], whole[5], whole[6]].join(","))

print("chipout: ALL GREEN")
