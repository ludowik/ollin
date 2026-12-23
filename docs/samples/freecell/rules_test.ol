## The rules of FreeCell (docs/samples/freecell/rules.ol).

import "rules.ol"
import "../lib/patience_testlib.ol"

## Deal 1 won one card at a time, found by a search.
const SOLUTION = "9>1 9>2 9>3 13>4 14>9 14>9 14>5 9>5 14>8 13>10 3>13 14>3 1>14 16>1 16>15 16>10 16>5 2>10 9>2 9>5 9>8 13>8 4>15 9>4 1>9 16>1 16>14 4>16 3>16 10>3 9>4 9>16 10>9 3>9 4>16 10>3 11>4 11>10 11>14 1>14 11>1 11>16 3>11 9>3 9>11 10>9 3>11 10>3 10>16 3>10 15>3 15>16 3>16 9>3 10>9 3>9 10>3 10>11 13>11 3>13 9>3 9>13 12>9 3>13 15>3 15>12 1>12 15>1 15>7 4>7 14>7 11>7 11>5 14>8 14>7 9>7 10>9 16>5 15>4 15>5 3>5 10>15 13>3 13>5 14>16 14>7 3>14 11>3 11>14 11>7 3>14 9>3 13>9 11>9 11>7 13>11 13>6 10>6 2>6 1>6 12>10 13>6 12>13 14>6 12>1 12>7 12>15 13>7 12>13 12>8 15>7 4>7 16>8 14>8 16>6 14>6 16>8 9>8 10>8 11>8 1>8 3>8 16>6 9>6 16>5 12>5 16>6 13>6 16>5 15>5 16>6"

## ── The deal ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
var table = newFreecell(1)
assert(#table.piles == 16 and pileText(table, table.first("column")) == "JD KD 2S 4C 3S 6D 6S", "the cards are dealt across the columns, from the left")
assert(pileText(table, table.first("column") + 7) == "5H 3H 3C 7S 7D TC", "and the last four columns have a card less")

## ── What may move ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
assert(table.canMove(9, 1, 1) and not table.canMove(9, 5, 1), "a cell takes any card, a goal only an ace")
layOut(table, {[1]: "9C", [5]: "AS", [9]: "KS QH JS TD", [10]: "KC QD", [11]: "2S", [12]: "3H 5C"})
assert(not table.canMove(10, 1, 1) and table.canMove(1, 2, 1) and not table.isUseful(1, 2, 1), "a cell holds one card")
assert(not table.canMove(9, 2, 2), "and never a run")
assert(table.canMove(9, 10, 2) and not table.canMove(9, 10, 3), "a run follows the rule of the columns")
assert(table.canMove(11, 5, 1) and not table.canMove(5, 11, 1) and table.runLength(5) == 0, "what is on a goal stays there")

## ── How many at once ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
var full = {[9]: "KS QH JS TD 9C 8H", [10]: "KC QD", [11]: "2S", [12]: "2C", [13]: "2D", [14]: "2H", [15]: "4C", [16]: "4S"}
layOut(table, full)
assert(FREECELL.atOnce(table, 10) == 5 and table.canMove(9, 10, 4), "a card for each free cell, and one more")
for i, cell in ["AC", "AD", "AH", "AS"] do
    full[i] = cell
    layOut(table, full)
    assert(FREECELL.atOnce(table, 10) == 5 - i)
end
assert(not table.canMove(9, 10, 4), "a run too long for them stays")
full[1] = ""
full[16] = ""
full[15] = ""
layOut(table, full)
assert(FREECELL.atOnce(table, 10) == 8 and FREECELL.atOnce(table, 16) == 4, "each empty column doubles it, but the one the cards go to")
assert(table.canMove(9, 10, 4) and table.canMove(9, 16, 4) and not table.canMove(9, 16, 5))

## ── Where a card goes by itself ──────────────────────────────────────────────────────────────────────────────────────────────────
layOut(table, {[5]: "AS", [9]: "KS 2S", [10]: "3H", [11]: "KD 9C", [12]: "TD", [13]: "4S", [14]: "5S", [15]: "6S"})
assert(table.bestMove(9, 1).to == 5, "to its goal first")
assert(table.bestMove(11, 1).to == 12, "then on another card")
assert(table.bestMove(12, 1).to == 1, "then to a cell")
layOut(table, {[1]: "4C", [2]: "4S", [3]: "4H", [4]: "4D", [9]: "KS 2S"})
assert(table.bestMove(9, 1).to == 10, "and to an empty column last")

## ── The end ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
layOut(table, {[1]: "9C", [2]: "9S", [3]: "8C", [4]: "8S", [9]: "7C", [10]: "7S", [11]: "6C", [12]: "6S", [13]: "5C", [14]: "5S", [15]: "4C", [16]: "4S"})
assert(not table.hasMoves() and not table.isWon(), "a blocked game")

table = newFreecell(1)
var steps = SOLUTION.split(" ").map(func(move)
    var ends = move.split(">")
    return [[ends[1].number(), ends[2].number(), 1]]
end)
assert(table.replay({past: steps, future: []}))
assert(table.isWon() and not table.hasMoves(), "deal 1 is won")
table.undo()
assert(not table.isWon() and table.hasMoves(), "and not one card before")

checkRandomGames("freecell", newFreecell, 40)

print("freecell rules: ALL GREEN")
