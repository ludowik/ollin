## The base of the patience games (docs/samples/lib/patience.ol), on a Klondike described here: cards face down, a stock that is turned, a waste. FreeCell, which has none of
## them, has its own tests.

import "patience.ol"
import "patience_testlib.ol"

const STOCK = 1
const WASTE = 2
const GOAL = 3              ## to 6
const COLUMN = 7            ## to 13

func turnStock(table)
    var left = #table.piles[STOCK].cards
    var turned = #table.piles[WASTE].cards
    if left > 0 then
        return [{from: STOCK, to: WASTE, n: math.min(3, left)}]
    elseif turned > 0 then
        return [{from: WASTE, to: STOCK, n: turned}]
    end
    return nil
end

const KLONDIKE = {
    decks: 1,
    piles: [["stock", 1], ["waste", 1], ["goal", 4], ["column", 7]],
    kinds: {
        stock: {faceDown: true, turn: turnStock},
        waste: {gives: true},
        goal: {first: 1, step: 1, suits: Follow.SAME_SUIT, goal: true, gives: true, want: [1, 1]},
        column: {first: 13, step: -1, suits: Follow.OTHER_COLOUR, run: Follow.OTHER_COLOUR, gives: true, want: [2, 3]}
    },
    deal: func(table, order)
        var next = 1
        for column = 1, 7 do
            for i = 1, column do
                table.put(COLUMN + column - 1, order[next], i < column)
                next += 1
            end
        end
        for i = next, #order do
            table.put(STOCK, order[i])
        end
    end,
    safe: safeByColours
}

func newKlondike(seed)
    return Patience(KLONDIKE, newDeck().shuffle(Random(seed)))
end

## ── The deal ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
var table = newKlondike(1)
assert(#table.piles == 13 and table.first("stock") == STOCK and table.first("waste") == WASTE and table.first("goal") == GOAL and table.first("column") == COLUMN)
assert( #table.piles[STOCK].cards == 24 and table.piles[STOCK].down == 24, "the stock is face down")
assert(#table.piles[COLUMN + 6].cards == 7 and table.piles[COLUMN + 6].down == 6, "a column shows its last card")
assert(table.runLength(STOCK) == 0 and table.runLength(WASTE) == 0 and table.runLength(COLUMN + 6) == 1, "only what shows can be taken")

## ── The columns ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
layOut(table, {[7]: "2C KH QS JD", [8]: "KS", [9]: "QD", [10]: "JC", [11]: "4D 3C", [12]: "5S"})
table.piles[7].down = 1
assert(table.runLength(7) == 3, "a run stops at the cards that are face down")
layOut(table, {[7]: "KC QH JS"})
table.piles[7].down = 1
assert(table.runLength(7) == 2, "even when they would go on")

layOut(table, {[7]: "2C KH QS JD", [8]: "KS", [9]: "QD", [10]: "JC", [11]: "4D 3C", [12]: "5S"})
table.piles[7].down = 1
assert(table.canMove(9, 8, 1) and not table.canMove(10, 8, 1), "a queen goes on a king, a jack does not")
assert(table.canMove(10, 9, 1) and not table.canMove(9, 7, 1), "the colours alternate, the ranks go down")
assert(table.canMove(11, 12, 2) and not table.canMove(11, 12, 1), "a run moves as one")
assert(not table.canMove(11, 12, 3) and not table.canMove(11, 12, 0) and not table.canMove(11, 11, 1), "and not more than there is, nor less than a card, nor on itself")
assert(table.canMove(7, 13, 3) and not table.canMove(7, 13, 1) and not table.canMove(9, 13, 1), "an empty column takes a king alone, or what a king leads")
assert(table.isUseful(7, 13, 3) and not table.isUseful(8, 13, 1), "a king that leads its column has nothing to gain by moving")

var before = tableText(table)
table.play([{from: 7, to: 13, n: 3}])
assert(pileText(table, 13) == "KH QS JD" and pileText(table, 7) == "2C" and table.piles[7].down == 0, "the run keeps its order, and the card under it is turned up")
table.undo()
assert(tableText(table) == before, "and is face down again when the move is undone")
table.redo()
assert(pileText(table, 13) == "KH QS JD" and table.redo() == nil)

## ── The goals ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
layOut(table, {[3]: "AS 2S", [7]: "3S", [8]: "3C", [9]: "AD", [10]: "KH 4H 3S"})
assert(table.canMove(7, 3, 1) and not table.canMove(8, 3, 1), "a goal goes up by suit")
assert(table.canMove(9, 4, 1) and not table.canMove(8, 4, 1), "and starts from an ace")
assert(table.canMove(3, 7, 1) == false and table.runLength(3) == 1, "its last card can be taken back")
assert(table.bestMove(7, 1).to == 3 and table.bestMove(8, 1) == nil, "a card sent without a place goes where it is wanted most")
layOut(table, {[7]: "KH 4H 3S", [8]: "2H"})
assert(table.bestMove(8, 1).to == 7, "or where it can")

layOut(table, {[3]: "AS 2S", [4]: "AC 2C", [5]: "AH 2H", [7]: "4C 3H 2S"})
assert(table.runLength(7) == 3 and not table.canMove(7, 5, 2), "a goal takes one card at a time")
assert(safeByColours(table, cardsOf("3H")[1]) and not safeByColours(table, cardsOf("4H")[1]), "both black twos are out: nothing needs a red three")
layOut(table, {[3]: "AS 2S", [4]: "AC", [7]: "3H", [8]: "2D", [9]: "AD"})
assert(not safeByColours(table, cardsOf("3H")[1]), "the two of clubs may need the three of hearts")
assert(safeByColours(table, cardsOf("2D")[1]) and safeByColours(table, cardsOf("AD")[1]), "nothing needs an ace, nor a two")
assert(safeByColours(newKlondike(1), cardsOf("2D")[1]), "even when the black aces are not out")
var safe = table.safeMove()
assert(safe.from == 9 and safe.to == 5, "a safe card goes to its goal")
table.play([safe])
assert(table.safeMove().from == 8)
table.follow(table.safeMove())
assert(pileText(table, 5) == "AD 2D" and table.safeMove() == nil)
table.undo()
assert(pileText(table, 9) == "AD" and pileText(table, 8) == "2D", "what followed from a step is undone with it")

layOut(table, {[7]: "KS", [8]: "QD", [9]: "AS", [10]: "5C 2H"})
table.play([{from: 8, to: 7, n: 1}])
table.play([{from: 9, to: 10, n: 1}])
table.undo()
table.follow(table.safeMove())
assert(table.redo() == nil and pileText(table, 3) == "AS", "and nothing undone before it can be played again")
layOut(table, {[7]: "AD"})
table.follow(table.safeMove())
table.undo()
assert(pileText(table, 7) == "AD", "a card that goes before anything was played is a step")

## ── The stock ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
layOut(table, {[1]: "2C 3C 4C 5C"})
table.play(table.stockStep())
assert(pileText(table, WASTE) == "5C 4C 3C" and pileText(table, STOCK) == "2C" and table.piles[WASTE].down == 0, "three cards are turned over, the last on top")
table.play(table.stockStep())
assert(pileText(table, WASTE) == "5C 4C 3C 2C" and table.runLength(WASTE) == 1, "then what is left")
table.play(table.stockStep())
assert(pileText(table, STOCK) == "2C 3C 4C 5C" and table.piles[STOCK].down == 4, "the waste turned over is the stock again")
table.undo()
assert(table.piles[STOCK].down == 0 and pileText(table, WASTE) == "5C 4C 3C 2C", "and the waste when that is undone")
table.undo()
table.undo()
assert(pileText(table, STOCK) == "2C 3C 4C 5C" and table.piles[STOCK].down == 4 and pileText(table, WASTE) == "")
assert(table.hasMoves(), "a stock that can be turned is a move")
var turn = table.stockStep()
table.play(turn)
assert(turn[1].fromDown == nil, "a step belongs to the one that gave it")
assert(startsWith(turn, turn) and not startsWith([], turn), "a step shorter than the turn is not one")
layOut(table, {[7]: "9C", [8]: "9S"})
assert(not table.hasMoves(), "two nines have nowhere to go")

## ── Whole games ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
checkRandomGames("klondike", newKlondike, 40)

## ── A store that cannot be trusted ───────────────────────────────────────────────────────────────────────────────────────────────
for kept in [nil, 3, {}, {past: []}, {past: 1, future: []}, {past: [[]], future: []}, {past: [[[1, 2]]], future: []}, {past: [[[1, 99, 1]]], future: []}, {past: [[["1", 2, 1]]], future: []}] do
    assert(not newKlondike(1).replay(kept), "not a game")
end
assert(not newKlondike(1).replay({past: [[[1, 2, 2]]], future: []}), "a stock turned otherwise than the rules say")
assert(not newKlondike(1).replay({past: [[[1, 2, 3], [1, 7, 1]]], future: []}), "nor with something more")
assert(not newKlondike(1).replay({past: [[[1, 7, 1]]], future: []}), "a card taken from the stock to a column")
assert(newKlondike(1).replay({past: [], future: []}), "a game that has not started is one")

print("patience: ALL GREEN")
