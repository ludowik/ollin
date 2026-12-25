## The checks and the cadence games share to keep themselves (docs/samples/lib/keep.ol).

import "keep.ol"

assert(isWhole(3, 1, 5) and not isWhole(0, 1, 5) and not isWhole(6, 1, 5) and not isWhole(2.5, 1, 5), "a whole number in its range")
assert(not isWhole("3", 1, 5) and not isWhole(nil, 1, 5) and not isWhole(true, 0, 5), "and nothing else")
assert(isNumber(2.5, 1, 5) and isNumber(2, 1, 5) and not isNumber(5.1, 1, 5) and not isNumber("2", 1, 5), "a number in its range")
assert(isOneOf("a", ["a", "b"]) and not isOneOf("c", ["a", "b"]) and not isOneOf(1, ["a", "b"]), "a text of a list")
assert(isBool(false) and not isBool(0) and not isBool(nil), "a boolean is not a number")

assert(isBytes([0, 255], 2) and not isBytes([0, 256], 2) and not isBytes([-1, 0], 2) and not isBytes([0, 1.5], 2) and not isBytes([0], 2) and not isBytes(nil, 2), "bytes, so many of them")
var positive = func(v) return isWhole(v, 1, 9) end
assert(isArrayOf([1, 2, 3], 0, 3, positive) and isArrayOf([], 0, 3, positive) and isArrayOf([1, 2], 2, 2, positive))
assert(not isArrayOf([1, 2, 3, 4], 0, 3, positive) and not isArrayOf([1], 2, 3, positive), "the number of entries is bounded both ways")
assert(not isArrayOf([1, 0], 0, 3, positive) and not isArrayOf("12", 0, 3, positive) and not isArrayOf(nil, 0, 3, positive))

var wholes = {score: [0, 100]}
var numbers = {wait: [-1, 2]}
assert(inRanges({score: 5, wait: 0.5}, wholes, numbers), "every field in its range")
assert(not inRanges({score: 5}, wholes, numbers), "a missing field")
assert(not inRanges({score: 5.5, wait: 0}, wholes, numbers), "a fraction where a whole number is wanted")
assert(not inRanges({score: 5, wait: -3}, wholes, numbers) and not inRanges({score: 101, wait: 0}, wholes, numbers), "out of range")

var written = {score: 500, wait: -9}
clampToRanges(written, wholes, numbers)
assert(written.score == 100 and written.wait == -1 and inRanges(written, wholes, numbers), "what a writer clamps is accepted")

assert(trusted(5, func(v) return v == 5 end) == 5 and trusted(6, func(v) return v == 5 end) == nil)
assert(wholeOr(7, 0, 10) == 7 and wholeOr("abc", 0, 10) == 0 and wholeOr(11, 0, 10) == 0 and wholeOr(nil, 0, 10) == 0 and wholeOr(true, 0, 10) == 0, "a stored best that is not a number is 0")

markKept("play")
assert(not keepDue(0.1, "play"), "nothing to keep a moment after a keeping")
assert(keepDue(KEEP_EVERY, "play"), "the time came")
markKept("play")
assert(keepDue(0.0, "over"), "a change of screen is kept at once")

## keepGoing keeps a game that changed screen at once and one that goes on every KEEP_EVERY seconds, and never the title.
var kept = 0
var keep = func() kept += 1 end
markKept("play")
keepGoing(0.1, "play", keep)
assert(kept == 0, "nothing to keep a moment after a keeping")
keepGoing(KEEP_EVERY, "play", keep)
assert(kept == 1, "a game that goes on is kept when the time comes")
keepGoing(KEEP_EVERY, "title", keep)
assert(kept == 1, "the title holds nothing worth keeping")
markKept("play")
keepGoing(0.0, "over", keep)
assert(kept == 2, "a change of screen is kept at once")

## loadKept hands the restorer what the check accepts, and only that.
var restored = nil
var restore = func(t) restored = t end
var accepts = func(t) return typeof(t) == "map" and isWhole(t.n, 0, 9) end
keepSaved("keep_test.save", {n: 3, state: "play"})
assert(loadKept("keep_test.save", accepts, restore) and restored.n == 3, "a save that is trusted is put back")
assert(not keepDue(0.0, "play"), "and what was put back counts as kept, on its own screen")
restored = nil
data.set("keep_test.save", {n: "three", state: "play"})
assert(not loadKept("keep_test.save", accepts, restore) and restored == nil, "a save that is not trusted is not")
assert(not loadKept("keep_test.never_written", accepts, restore) and restored == nil, "nor is a store with nothing in it")

print("keep ok")
