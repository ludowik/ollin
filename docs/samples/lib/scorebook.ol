## The scores of a game played at several levels (connect4, tictactoe, backgammon): wins, losses and draws at each level, the run of wins
## that is going on and the best one, and the fields the game adds (the fewest moves a win took, the gammons…). They are written
## when a game ends and read back at the start; what cannot be trusted is put aside whole and the scores start again from nothing,
## as the games' saves do. Imported with a path relative to the importing file, "../lib/scorebook.ol".
##
## A book is made once, `newBook(key, version, levels, extra)`: `extra` is a map from the name of a field the game keeps to its
## [low, high] (COUNT_MAX, which this file defines, is the one for a count), and each such field starts at 0. `book.entries` holds one map of counts a level, in the order of the levels.

import "keep.ol"

const COUNT_MAX = 1000000

func newBook(key, version, levels, extra)
    var ranges = {
        wins: [0, COUNT_MAX], losses: [0, COUNT_MAX], draws: [0, COUNT_MAX], streak: [0, COUNT_MAX], bestStreak: [0, COUNT_MAX]
    }
    for name, range in extra do
        ranges[name] = range
    end
    var book = {key: key, version: version, levels: levels, ranges: ranges, entries: []}
    resetBook(book)
    return book
end

func freshEntry(book)
    var entry = {}
    for name in book.ranges do
        entry[name] = 0
    end
    return entry
end

## Every level back to nothing, in memory only.
func resetBook(book)
    book.entries = []
    for i = 1, book.levels do
        book.entries.push(freshEntry(book))
    end
end

func entryValid(book, t)
    return typeof(t) == "map" and inRanges(t, book.ranges, {}) and t.streak <= t.bestStreak
end

func bookValid(book, t)
    return typeof(t) == "map" and t.v == book.version and isArrayOf(t.levels, book.levels, book.levels, func(e)
        return entryValid(book, e)
    end)
end

func saveBook(book)
    data.set(book.key, {v: book.version, levels: book.entries})
end

## Reads the scores back; a store that cannot be trusted gives empty ones.
func loadBook(book)
    var t = trusted(data.get(book.key), func(v)
        return bookValid(book, v)
    end)
    if t == nil then
        resetBook(book)
    else
        book.entries = t.levels
    end
end

## A game ended at `level` ("win", "loss" or "draw" for the player whose scores these are): the counts and the run are brought up to
## date, in memory. The entry is given back, for the game to add its own fields before it calls saveBook.
func countResult(book, level, result)
    var s = book.entries[level]
    if result == "win" then
        s.wins += 1
        s.streak += 1
        s.bestStreak = math.max(s.bestStreak, s.streak)
    elseif result == "loss" then
        s.losses += 1
        s.streak = 0
    else
        s.draws += 1
        s.streak = 0
    end
    return s
end

## The lower of a record and a new value, 0 standing for no record yet.
func lesser(best, value)
    return if best == 0 then value else math.min(best, value)
end

func gamesPlayed(book, level)
    var s = book.entries[level]
    return s.wins + s.losses + s.draws
end
