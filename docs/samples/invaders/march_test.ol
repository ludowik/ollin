## The march's tempo (docs/samples/invaders/sounds.ol): the delay between two notes follows the arcade's table of the
## number of aliens remaining, and never the fleet's speed.

import "sounds.ol"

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
print("invaders march: ALL GREEN")
