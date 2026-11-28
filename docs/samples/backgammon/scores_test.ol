## The scores of backgammon (docs/samples/backgammon/scores.ol): the gammons and backgammons on top of what the book of
## docs/samples/lib/scorebook.ol keeps (its own test), the row of two people, and that what is written is read back.

import "scores.ol"

func reset()
    data.delete(SCORES_KEY)
    resetBook(book)
end

reset()
assert(#book.entries == #LEVELS + 1 and TWO_ROW == #LEVELS + 1, "a row for each level, and one for two people")
assert(book.entries[1].gammons == 0 and book.entries[TWO_ROW].backgammons == 0)

recordResult(2, "win", 1)
recordResult(2, "win", 2)
recordResult(2, "win", 3)
assert(book.entries[2].wins == 3 and book.entries[2].gammons == 1 and book.entries[2].backgammons == 1 and book.entries[2].streak == 3, "a gammon and a backgammon are wins of their own sort")
recordResult(2, "loss", 3)
assert(book.entries[2].losses == 1 and book.entries[2].gammons == 1 and book.entries[2].streak == 0 and book.entries[2].bestStreak == 3, "a loss counts as one, however it was lost")
recordResult(TWO_ROW, "win", 2)
assert(book.entries[TWO_ROW].wins == 1 and book.entries[TWO_ROW].gammons == 1 and gamesPlayed(book, 1) == 0 and gamesPlayed(book, 3) == 0)

var kept = json.stringify(book.entries)
resetBook(book)
loadBook(book)
assert(json.stringify(book.entries) == kept, "what was written is what comes back")

var good = freshEntry(book)
data.set(SCORES_KEY, {v: SCORES_VERSION, levels: [good, good, good, {wins: 1, losses: 0, draws: 0, streak: 1, bestStreak: 1, gammons: COUNT_MAX + 1, backgammons: 0}]})
loadBook(book)
assert(gamesPlayed(book, TWO_ROW) == 0, "a count out of range is not trusted")
data.set(SCORES_KEY, {v: SCORES_VERSION, levels: [good, good, good]})
loadBook(book)
assert(#book.entries == 4, "nor a store that lacks the row of two people: the scores start again")
reset()
print("backgammon scores ok")
