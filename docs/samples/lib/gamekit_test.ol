## What the board games share (docs/samples/lib/gamekit.ol): a sound that was not built, and the search a coroutine runs in slices.

import "gamekit.ol"

playSound(nil)

assert(not coroutine.isYieldable())
checkpoint()

var slices = 0
var search = coroutine.create(func()
    for i = 1, 3 do
        slices += 1
        checkpoint()
    end
    return "found"
end)
assert(thinkFor(search, 0.0) == nil and slices == 1, "a turn of no time runs one slice, and has no answer yet")
assert(thinkFor(search, 0.0) == nil and slices == 2)
assert(thinkFor(search, 1.0) == "found" and slices == 3, "given time, the thinker goes on to its answer")
assert(coroutine.status(search) == "dead" and thinkFor(search, 1.0) == nil, "a thinker that is dead has nothing more to say")

assert(dots().len() <= 3)
print("gamekit ok")
