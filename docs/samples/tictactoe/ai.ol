## The computer's play at tic-tac-toe: the game is small enough to be looked at to its end, each of its 5 478 positions being valued once and remembered.

import "board.ol"
import "../lib/gamekit.ol"

const SLICE = 200               ## positions between two turns given back to the screen

## The computer never loses at the last level: the others play at random now and then (`blunder`: lib/duel.ol).
const LEVELS = [
    {name: "Easy",   blunder: 0.6},
    {name: "Medium", blunder: 0.2},
    {name: "Hard",   blunder: 0.0}
]

global values = {}              ## what each position met is worth to the player to move

## What the position is worth to the player to move: 0 for a draw, more for a win, and the more the sooner it comes, less for a loss, and the less the sooner.
func valueOf(b)
    if justWon(b) then
        return -(CELLS + 1 - b.count)       ## the move before this one made the line
    elseif isFull(b) then
        return 0
    end
    var key = b.mine[1] << CELLS | b.mine[2]
    if values.has(key) then
        return values[key]
    end
    if #values % SLICE == SLICE - 1 then
        checkpoint()
    end
    var best = -CELLS
    for cell in openMoves(b) do
        playMove(b, cell)
        best = math.max(best, -valueOf(b))
        undo(b)
    end
    values[key] = best
    return best
end

## The best square for the player to move; among those that are equally good, one at random.
func bestMove(b, level, rng)
    var best = -CELLS - 1
    var ties = []
    for cell in openMoves(b) do
        playMove(b, cell)
        var v = -valueOf(b)
        undo(b)
        if v > best then
            best = v
            ties = []
        end
        if v == best then
            ties.push(cell)
        end
    end
    return ties[rng.randInt(1, #ties)]
end
