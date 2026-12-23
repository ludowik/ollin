## The scores that games with levels share (docs/samples/lib/scorebook.ol): what each result adds, the run of wins, the levels being
## apart, the fields a game adds, what is written and read back, and that a store that cannot be trusted gives empty scores.

import "scorebook.ol"

const KEY = "scorebook_test.scores"
const VERSION = 3

var book = newBook(KEY, VERSION, 3, {extra: [0, 9]})

func reset()
    data.delete(KEY)
    resetBook(book)
end

func text()
    return json.stringify(book.entries)
end

reset()
assert(#book.entries == 3 and gamesPlayed(book, 1) == 0 and book.entries[2].extra == 0 and book.entries[3].wins == 0, "empty, with the game's field")

var s = countResult(book, 2, "win")
assert(s == book.entries[2] and s.wins == 1 and s.streak == 1 and s.bestStreak == 1, "a win, and the entry given back")
countResult(book, 2, "win")
countResult(book, 2, "loss")
assert(s.losses == 1 and s.streak == 0 and s.bestStreak == 2, "a loss ends the run, and the best run stays")
countResult(book, 2, "win")
countResult(book, 2, "draw")
assert(s.draws == 1 and s.streak == 0 and s.bestStreak == 2 and gamesPlayed(book, 2) == 5, "so does a draw")
assert(gamesPlayed(book, 1) == 0 and gamesPlayed(book, 3) == 0, "the other levels are not touched")

s.extra = 4
saveBook(book)
var kept = text()
resetBook(book)
assert(text() <> kept)
loadBook(book)
assert(text() == kept and book.entries[2].extra == 4, "what was written is what comes back")

func levelsOf(entry)
    return [entry, freshEntry(book), freshEntry(book)]
end

## `store` is written as the store holds it, and the scores come back empty.
func refused(store, why)
    resetBook(book)
    countResult(book, 1, "win")
    data.set(KEY, store)
    loadBook(book)
    var empty = newBook(KEY, VERSION, 3, {extra: [0, 9]})
    assert(text() == json.stringify(empty.entries), "{why}: the scores start again")
end

var good = {wins: 3, losses: 1, draws: 0, streak: 2, bestStreak: 2, extra: 7}
reset()
data.set(KEY, {v: VERSION, levels: levelsOf(good)})
loadBook(book)
assert(book.entries[1].wins == 3 and book.entries[1].extra == 7, "a store that is right is read")

refused({v: VERSION + 1, levels: levelsOf(good)}, "another version")
refused({v: VERSION}, "no levels")
refused({levels: levelsOf(good)}, "no version")
refused({v: VERSION, levels: [good, good]}, "too few levels")
refused({v: VERSION, levels: [good, good, good, good]}, "too many levels")
refused({v: VERSION, levels: levelsOf({wins: -1, losses: 0, draws: 0, streak: 0, bestStreak: 0, extra: 0})}, "a negative count")
refused({v: VERSION, levels: levelsOf({wins: 1.5, losses: 0, draws: 0, streak: 0, bestStreak: 0, extra: 0})}, "a count that is not whole")
refused({v: VERSION, levels: levelsOf({wins: "3", losses: 0, draws: 0, streak: 0, bestStreak: 0, extra: 0})}, "a count that is a text")
refused({v: VERSION, levels: levelsOf({wins: 1, losses: 0, draws: 0, streak: 0, bestStreak: 0})}, "a field missing")
refused({v: VERSION, levels: levelsOf({wins: 1, losses: 0, draws: 0, streak: 3, bestStreak: 2, extra: 0})}, "a run longer than the best run")
refused({v: VERSION, levels: levelsOf({wins: 1, losses: 0, draws: 0, streak: 1, bestStreak: 1, extra: 10})}, "a field of the game out of its range")
refused({v: VERSION, levels: levelsOf({wins: COUNT_MAX + 1, losses: 0, draws: 0, streak: 0, bestStreak: 0, extra: 0})}, "a count out of range")
refused({v: VERSION, levels: [5, good, good]}, "a level that is a number")
refused({v: VERSION, levels: "levels"}, "levels that are a text")
refused("scores", "a text")
refused(7, "a number")
refused([1, 2, 3], "an array")
reset()
loadBook(book)
assert(gamesPlayed(book, 1) == 0, "no store, no scores")
data.delete(KEY)
assert(lesser(0, 5) == 5 and lesser(3, 5) == 3 and lesser(5, 3) == 3, "the lower of a record and a new value, 0 being none")

print("scorebook ok")
