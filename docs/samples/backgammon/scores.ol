## The scores of backgammon, with no screen: wins, losses, the run of wins that is going and the best one, and how many of the wins were gammons and
## backgammons, at each level against the computer, and one more row for two players at one screen, where a "win" is White's and a
## "loss" is Black's. They are kept by the book of docs/samples/lib/scorebook.ol, written when a game ends and read back at the start.

import "ai.ol"
import "../lib/scorebook.ol"

const SCORES_KEY = "backgammon.scores"
const SCORES_VERSION = 1
const TWO_ROW = #LEVELS + 1         ## the row of the games between two people

global book = newBook(SCORES_KEY, SCORES_VERSION, #LEVELS + 1, {gammons: [0, COUNT_MAX], backgammons: [0, COUNT_MAX]})

## A game ended in row `row` ("win" or "loss" for the player whose row it is, which is the human's against the computer), worth `value`
## (1, 2 for a gammon, 3 for a backgammon, see gameValue).
func recordResult(row, result, value)
    var s = countResult(book, row, result)
    if result == "win" and value == 2 then
        s.gammons += 1
    elseif result == "win" and value == 3 then
        s.backgammons += 1
    end
    saveBook(book)
end
