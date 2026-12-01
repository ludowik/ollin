## The march's tempo (docs/samples/invaders/sounds.ol, play.ol): the delay between two notes follows the arcade's table of the
## number of aliens remaining, and never the fleet's speed.

import "sprites.ol"
import "sounds.ol"
import "field.ol"
import "state.ol"
import "shields.ol"
import "ufo.ol"
import "play.ol"

assert(#MARCH_ALIVE == #MARCH_DELAY, "one delay for each threshold")

## The first row a count reaches wins: the edges of every row, taken from the ROM's lists.
func delays(count, expected)
    assert(marchDelay(count) == expected, "{count} aliens: {marchDelay(count)} ticks, not {expected}")
end

delays(55, 52)
delays(50, 52)
delays(49, 46)
delays(43, 46)
delays(42, 39)
delays(36, 39)
delays(35, 34)
delays(28, 34)
delays(27, 28)
delays(22, 28)
delays(21, 24)
delays(17, 24)
delays(16, 21)
delays(13, 21)
delays(12, 19)
delays(10, 19)
delays(9, 16)
delays(8, 16)
delays(7, 14)
delays(6, 13)
delays(5, 12)
delays(4, 11)
delays(3, 9)
delays(2, 7)
delays(1, 5)

## With no alien left the wait is the last row's: the table never answers nothing (marchBeat does not ask then, but a caller may).
assert(marchDelay(0) == 5, "no alien left still has a wait")

## The beat only ever speeds up as the fleet thins out.
var last = marchDelay(55)
for n = 54, 1, -1 do
    assert(marchDelay(n) <= last, "the beat slowed down at {n} aliens")
    last = marchDelay(n)
end

## The point of the table: the last alien walks sixty steps a second, but the beat stays an audible twelve notes a second.
assert(60.0 / marchDelay(1) <= 12.0, "the last alien's beat is no rattle")
## A note is cut before the next one starts, even at the fastest beat (five ticks): no overlap, so no rattle.
assert(MARCH_HOLD < marchDelay(1) / 60.0, "a note outlasts the shortest wait between two notes")
## ── marchBeat: one call is one tick ───────────────────────────────────────────────────────────────

## The ticks, among the next `count` ones, on which a note sounds.
func noteTicks(count)
    var notes = []
    for t = 1, count do
        var before = marchStep
        marchBeat()
        if marchStep <> before then
            notes.push(t)
        end
    end
    return notes
end

buildSounds()

## A game starts with its countdown at zero: the first tick sounds, then one note every 52 ticks while the fleet is whole.
marchStep = 0
marchWait = 0
alive = 55
assert(noteTicks(160).join(",") == "1,53,105,157", "a whole fleet marches at 52 ticks a note")

## The four notes come round: one step each, back to the first after the fourth.
marchStep = 0
marchWait = 0
var steps = []
for i = 1, 5 do
    marchWait = 0
    marchBeat()
    steps.push(marchStep)
end
assert(steps.join(",") == "1,2,3,4,1", "four notes, then round again")

## The wait is read when a note sounds, not before: a fleet thinned during a wait finishes it at the old pace, and the
## next one comes at the new.
marchStep = 0
marchWait = 0
alive = 55
assert(noteTicks(1).join(",") == "1")
alive = 3
assert(noteTicks(61).join(",") == "52,61", "the old wait ends at tick 52, the next note is nine ticks later")

## The last alien: a note every five ticks.
marchWait = 0
alive = 1
marchBeat()
assert(marchWait == 5)

print("invaders march: ALL GREEN")
