## The scores of Connect Four, with no screen: wins, losses and draws at each level, the run of wins that is going and the best one, and
## the fewest moves a game was won in. They are kept by the book of docs/samples/lib/scorebook.ol, written when a game ends and read
## back at the start.

import "ai.ol"
import "../lib/scorebook.ol"

const SCORES_KEY = "connect4.scores"
const SCORES_VERSION = 1
const MOVES_MAX = (CELLS + 1) // 2   ## the most moves one player makes in a game

global book = newBook(SCORES_KEY, SCORES_VERSION, #LEVELS, {fastest: [0, MOVES_MAX]})    ## `fastest` is 0 until a game is won

## A game ended at `level` ("win", "loss" or "draw" for the human), after `humanMoves` discs of the human's.
func recordResult(level, result, humanMoves)
    var s = countResult(book, level, result)
    if result == "win" and (s.fastest == 0 or humanMoves < s.fastest) then
        s.fastest = humanMoves
    end
    saveBook(book)
end
