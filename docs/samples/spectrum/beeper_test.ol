## The loudspeaker of the Spectrum (docs/samples/spectrum/beeper.ol): the changes the processor makes to the speaker, turned into the samples of a stream.

import "beeper.ol"
import "../lib/emu_testlib.ol"

func reset()
    beeperReset(0)
    beepHz = 3500000
    beepFilter = false          ## the square wave as it is, but where the speaker's filters are what is tested
end

## A square wave of `hz` Hertz for `seconds`, as the edges the machine would note.
func square(hz, seconds)
    var half = beepHz / hz / 2
    var at = 0
    var level = 0
    while at < beepHz * seconds do
        level = 1 - level
        beeperEdge(at, level)
        at += half
    end
end

## The zero crossings of a list of samples, upwards.
func risings(samples)
    var n = 0
    for i = 2, #samples do
        if samples[i - 1] < 0 and samples[i] >= 0 then
            n += 1
        end
    end
    return n
end

reset()
var second = #beeperTake(3500000)
assert(second >= 44099 and second <= 44100, "a second of the clock is a second of samples, to the rounding of one: {second}")
reset()
var silent = beeperTake(350000)
var peak = 0
for v in silent do
    peak = math.max(peak, math.abs(v))
end
check("and the samples of silence are all 0", peak, 0)

reset()
square(440, 0.5)
var tone = beeperTake(beepHz * 0.5)
assert(#tone >= 22049 and #tone <= 22050, "half a second is 22050 samples, to the rounding of one: {#tone}")
var heard = risings(tone)
assert(heard >= 218 and heard <= 222, "440 Hz for half a second makes about 220 periods: {heard}")
peak = 0
for v in tone do
    peak = math.max(peak, math.abs(v))
end
assert(peak > 0.4 and peak <= 1, "the square wave is loud and does not clip: {peak}")

## A tone in several calls is the tone of one: the end of a sample is kept for the next.
reset()
square(1000, 0.4)
var whole = beeperTake(beepHz * 0.4)
reset()
square(1000, 0.4)
var parts = []
for k = 1, 8 do
    for v in beeperTake(beepHz * 0.05 * k) do
        parts.push(v)
    end
end
check("the same samples in eight calls as in one", #parts, #whole)
var apart = 0
for i = 1, #whole do
    if math.abs(parts[i] - whole[i]) > 0.000001 then
        apart += 1
    end
end
check("and the same values", apart, 0)

## A level that is held is not heard for ever: what is below the cut of the coupling goes.
reset()
beeperEdge(0, 1)
var held = beeperTake(beepHz * 1)
assert(math.abs(held[#held]) < 0.01, "a held level fades: {held[#held]}")
assert(held[3] > 0.2, "but it is heard when it begins: {held[3]}")

## An edge at a level that is the speaker's already is not an edge.
reset()
beeperEdge(100, 0)
check("a speaker already low does not change when it is set low", #beepEdges, 0)
beeperEdge(100, 1)
beeperEdge(200, 1)
check("nor one already high", #beepEdges, 2)

## A reset at a later clock: the samples start from there (the machine is not at zero when a snapshot is loaded in a run that has gone on for minutes).
reset()
beeperReset(3500000 * 600)
var later = beeperTake(3500000 * 600 + 35000)
check("after a reset at a late clock only the time since then is made into samples", len(later), 440)

## And if the clock jumps all the same, one call never makes more than a second of samples.
reset()
check("a clock far ahead of the samples gives a second of them at most", len(beeperTake(3500000 * 600)) <= AUDIO_RATE + 1, true)

## ── The speaker's filters ────────────────────────────────────────────────────────────────────────────────────────────────────

## The level (root mean square) of a square wave of `hz` Hertz, in the second half of a second (the filters have settled), with or without the filters.
func level(hz, filtered)
    reset()
    beepFilter = filtered
    square(hz, 1)
    var samples = beeperTake(beepHz)
    var sum = 0
    var n = 0
    for i = #samples // 2, #samples do
        sum += samples[i] * samples[i]
        n += 1
    end
    return math.sqrt(sum / n)
end

var low = level(80, true) / level(80, false)
var mid = level(1000, true) / level(1000, false)
var high = level(12000, true) / level(12000, false)
assert(low < 0.4, "the speaker gives little of a note below its range (what is left of a square wave is its higher harmonics): {low}")
assert(mid > 0.8 and mid < 1.05, "and keeps a note of the middle of its range: {mid}")
assert(high < 0.3, "and little of a very high one: {high}")
check("so the middle is the loudest of the three", mid > low and mid > high, true)

## The memory of the filters goes from one call to the next: a tone in eight calls is the tone of one, as without them.
reset()
beepFilter = true
square(1000, 0.4)
var filteredWhole = beeperTake(beepHz * 0.4)
reset()
beepFilter = true
square(1000, 0.4)
var filteredParts = []
for k = 1, 8 do
    for v in beeperTake(beepHz * 0.05 * k) do
        filteredParts.push(v)
    end
end
var drift = 0
for i = 1, #filteredWhole do
    if math.abs(filteredParts[i] - filteredWhole[i]) > 0.000001 then
        drift += 1
    end
end
check("the filtered samples are the same in eight calls as in one", drift, 0)

## And a reset forgets them: silence after a tone is silence.
reset()
beepFilter = true
square(1000, 0.1)
beeperTake(beepHz * 0.1)
beeperReset(beepHz * 0.1)
var after = beeperTake(beepHz * 0.2)
peak = 0
for v in after do
    peak = math.max(peak, math.abs(v))
end
check("after a reset the filters are empty", peak, 0)

## The level of a note is moderate: the square wave does not come out at the full scale.
reset()
beepFilter = true
square(1000, 0.5)
var moderate = beeperTake(beepHz * 0.5)
peak = 0
for v in moderate do
    peak = math.max(peak, math.abs(v))
end
assert(peak > 0.1 and peak < 0.6, "a note of the middle of the range is at a moderate level: {peak}")
beepFilter = true

print("spectrum beeper: ALL GREEN")
