## The rules of Klondike (docs/samples/klondike/rules.ol).

import "rules.ol"
import "../lib/patience_testlib.ol"

## Deal 3 won, found by a search: the steps, each with its moves as from>to, and xN for a run of N cards.
const SOLUTION = "12>3+12>4 12>11 11>13x2 1>2 2>13 8>13+8>4 1>2 1>2 2>11 1>2 1>2 1>2 1>2 1>2+2>5+2>5 1>2 1>2 2>11 11>5 1>2 1>2 1>2 2>13 1>2 1>2 2>8 1>2 2>12 1>2 1>2+2>3+13>3 2>13 9>12 11>3 1>2 9>12 1>2 2>12 11>12 11>7 11>10 1>2 1>2 1>2 1>2+2>6 2>1x12 1>2 2>3 9>8 11>3 1>2 2>10 1>2 1>2 2>7 1>2 2>12 1>2+2>6+13>6 1>2 1>2 2>3 1>2 12>6 2>7 2>7 13>7x5 1>2 2>11 13>8+13>5+2>5 13>9 10>8x3 13>9 13>11 1>2+2>4+7>4+7>6+7>5+12>4+12>6 10>13 1>2+2>4+7>6+12>4+7>4 12>10x3 12>9 10>11x4+10>5+8>6+11>3+8>4+12>5+7>3+11>5+8>3+13>6+7>4+11>6+8>4+13>5+7>6+9>3+7>4+11>5+8>6+9>5+7>6+11>3+8>4+9>3+11>5"
## Deal 34 won with three cards at a time.
const SOLUTION_3 = "10>3 13>10+13>4 13>12 13>8 10>13x2 10>9 8>10x2 1>2x3 1>2x3 1>2x3 2>12+2>5 2>12 1>2x3 2>12 13>12x3+13>6 1>2x3+2>4 2>7 12>7x8 11>13 2>9 2>11 12>11 12>9 11>9x3 1>2x3+2>3 11>8 13>3 1>2x3 8>3 2>4 13>4 8>4 9>8x7+9>6 11>9 7>6 1>2x3 2>13 7>13x9 2>1x13 1>2x3 2>7+2>5+10>5+10>6+13>5+10>5+13>6 2>5 8>5 13>4 9>4 1>2x3 1>2x3 2>10+2>3 1>2x3+2>3+2>3+8>3 12>10 1>2 2>3 2>1x5 1>2x3 9>8 2>3 2>10+2>6+13>6+8>6+13>4 13>6 11>7 1>2x2+2>4+2>5+8>5+8>6+12>5+10>5+13>4+8>4+12>6+10>6+13>3+7>4+8>3+10>4+13>5+7>6+8>5+13>3"
const STOCK = 1
const WASTE = 2
const GOAL = 3              ## to 6
const COLUMN = 7            ## to 13

var table = newKlondike(1)
assert(#table.piles == 13 and table.first("waste") == WASTE and table.first("goal") == GOAL and table.first("column") == COLUMN)
for i = 0, 6 do
    assert(#table.piles[COLUMN + i].cards == i + 1 and table.piles[COLUMN + i].down == i, "column {i + 1} hides all its cards but the last")
end
assert(#table.piles[STOCK].cards == 24 and #table.piles[WASTE].cards == 0)
var order = numberedDeal(1)
assert(table.piles[COLUMN].cards[1] == order[1] and table.piles[COLUMN + 6].cards[1] == order[7] and table.piles[COLUMN + 1].cards[2] == order[8], "the cards are dealt across the columns")

table.play(table.stockStep())
assert(#table.piles[WASTE].cards == 1 and table.piles[WASTE].cards[1] == order[52] and #table.piles[STOCK].cards == 23, "the stock gives one card at a time, the top one")
for i = 1, 23 do
    table.play(table.stockStep())
end
assert(#table.piles[STOCK].cards == 0)
table.play(table.stockStep())
assert(#table.piles[STOCK].cards == 24 and #table.piles[WASTE].cards == 0 and table.piles[STOCK].cards.last() == order[52], "the waste goes back to the stock, in the same order")

layOut(table, {[WASTE]: "5C KH", [GOAL]: "AS 2S", [7]: "3H", [8]: "4S", [9]: "8D 7C"})
assert(table.canMove(WASTE, 10, 1) and not table.canMove(8, 10, 1), "an empty column only takes a king")
assert(not table.canMove(7, WASTE, 1) and not table.canMove(7, STOCK, 1), "nothing is put on the waste, nor on the stock")
assert(table.canMove(GOAL, 7, 1), "a card can come down from its goal")
layOut(table, {})
assert(table.stockStep() == nil, "with no card on either side the stock cannot be turned")

## Plays the steps of a solution on a table that has just been dealt: they win it, and not before the last.
func checkSolution(table, solution)
    var steps = solution.split(" ").map(func(step)
        return step.split("+").map(func(move)
            var ends = move.split(">")
            var run = ends[2].split("x")
            return [ends[1].number(), run[1].number(), #run > 1 and run[2].number() or 1]
        end)
    end)
    assert(table.replay({past: steps, future: []}), "every step is allowed")
    assert(table.isWon(), "the deal is won")
    table.undo()
    assert(not table.isWon() and table.hasMoves(), "and not one step before")
end

checkSolution(newKlondike(3), SOLUTION)
checkSolution(newKlondike(34, 2), SOLUTION_3)
assert(tableText(newKlondike(3)) == tableText(newKlondike(3, 2)), "a deal has the same cards whatever the stock gives")

checkRandomGames("klondike", newKlondike, 40)

print("klondike rules: ALL GREEN")
