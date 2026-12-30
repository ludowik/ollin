## The rules of tic-tac-toe and the computer's play (docs/samples/tictactoe/board.ol, ai.ol): the lines, the lists that are no game, and a computer that never loses.

import "ai.ol"
import "../lib/duel.ol"

for line in LINES do
    var b = newBoard()
    var others = openMoves(b).filter(func(c) return not line.has(c) end)
    for i = 1, 3 do
        assert(not justWon(b), "two marks are no line")
        playMove(b, line[i])
        if i < 3 then
            playMove(b, others[i])
        end
    end
    assert(winner(b) == 1 and winningCells(b).join() == line.join(), "the line {line.join()}")
end
var b = replay([5, 1, 9])
assert(toMove(b) == 2 and cellAt(b, 5) == 1 and cellAt(b, 1) == 2 and cellAt(b, 2) == 0 and openMoves(b).join(",") == "2,3,4,6,7,8")
assert(not canPlay(b, 5) and not canPlay(b, 0) and not canPlay(b, 10) and not canPlay(b, "2") and not canPlay(b, 2.5) and canPlay(b, 2))
assert(undo(b) == 9 and b.count == 2 and canPlay(b, 9) and toMove(b) == 1, "a mark is taken back")
assert(undo(newBoard()) == nil)
assert(replay([5, 5]) == nil and replay([1, 4, 2, 5, 3, 6]) == nil and replay([12]) == nil, "a square twice, a move after the end, no such square")
var full = replay([1, 2, 3, 5, 4, 6, 8, 7, 9])
assert(isFull(full) and winner(full) == 0 and #winningCells(full) == 0, "a draw")

## The computer.
var rng = Random(5)
const HARD = LEVELS[#LEVELS]
assert(valueOf(newBoard()) == 0, "a game played well is a draw")
assert(bestMove(replay([1, 4, 2, 5]), HARD, rng) == 3, "the win is taken, and not the other's stopped")
assert(bestMove(replay([1, 5, 2]), HARD, rng) == 3, "the other's win is stopped")

## Against every way of playing, on both sides, the last level does not lose.
func neverLoses(b, me)
    if justWon(b) then
        return winner(b) == me
    elseif isFull(b) then
        return true
    end
    var moves = openMoves(b)
    if toMove(b) == me then
        moves = [bestMove(b, HARD, rng)]
    end
    for move in moves do
        playMove(b, move)
        var ok = neverLoses(b, me)
        undo(b)
        if not ok then
            return false
        end
    end
    return true
end
assert(neverLoses(newBoard(), 1) and neverLoses(newBoard(), 2), "the last level never loses")
print("tictactoe board ok")
