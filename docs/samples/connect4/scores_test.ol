## The scores of Connect Four (docs/samples/connect4/scores.ol): the fewest moves a game was won in, on top of what the book of
## docs/samples/lib/scorebook.ol keeps (its own test), and that what is written is read back.

import "scores.ol"

func reset()
    data.delete(SCORES_KEY)
    resetBook(book)
end

reset()
assert(#book.entries == #LEVELS and gamesPlayed(book, 1) == 0 and book.entries[1].fastest == 0)

recordResult(2, "win", 14)
assert(book.entries[2].wins == 1 and book.entries[2].streak == 1 and book.entries[2].fastest == 14)
recordResult(2, "win", 17)
assert(book.entries[2].wins == 2 and book.entries[2].fastest == 14, "a slower win leaves the fastest alone")
recordResult(2, "win", 9)
assert(book.entries[2].fastest == 9 and book.entries[2].streak == 3, "a quicker win replaces it")
recordResult(2, "loss", 5)
recordResult(2, "draw", 4)
assert(book.entries[2].fastest == 9 and book.entries[2].losses == 1 and book.entries[2].draws == 1, "only a win counts for the fastest")
assert(gamesPlayed(book, 1) == 0 and gamesPlayed(book, 3) == 0, "the other levels are not touched")

var kept = json.stringify(book.entries)
resetBook(book)
loadBook(book)
assert(json.stringify(book.entries) == kept and book.entries[2].fastest == 9, "what was written is what comes back")

data.set(SCORES_KEY, {v: SCORES_VERSION, levels: [freshEntry(book), {wins: 1, losses: 0, draws: 0, streak: 1, bestStreak: 1, fastest: MOVES_MAX + 1}, freshEntry(book)]})
loadBook(book)
assert(gamesPlayed(book, 2) == 0, "a win in more moves than a game holds is not trusted")
reset()
print("connect4 scores ok")
