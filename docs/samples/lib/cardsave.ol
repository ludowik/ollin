## What a patience game keeps between two runs, with no screen: the game in progress, as the number of its deal and what was played since, and the statistics. Imported with
## "../lib/cardsave.ol".

import "patience.ol"
import "keep.ol"
import "scorebook.ol"

const GAME_VERSION = 1
const TIME_MAX = 1000000        ## seconds

## The game being played. `game` describes it (see cardgame.ol) and does not change; the rest is of the deal in progress.
global session = {
    game: nil,
    number: 0,                  ## the number of the deal
    view: nil,                  ## its table (CardTable)
    screen: "game",             ## what is shown: the table, or one of the screens of options
    time: 0.0,                  ## seconds played, from the first move
    won: false,
    stuck: false                ## nothing can be played any more
}
global book = nil

func table()
    return session.view.table
end

func moveCount()
    return #table().history.past
end

func openBook()
    book = newBook(session.game.key + ".scores", 1, 1, {fewest: [0, COUNT_MAX], fastest: [0, TIME_MAX]})      ## the last two are 0 until a game is won
    loadBook(book)
end

func lesser(best, value)
    return best == 0 and value or math.min(best, value)
end

func countWin()
    var s = countResult(book, 1, "win")
    s.fewest = lesser(s.fewest, moveCount())
    s.fastest = lesser(s.fastest, math.clamp(math.ceil(session.time), 1, TIME_MAX))
    saveBook(book)
end

func countLoss()
    countResult(book, 1, "loss")
    saveBook(book)
end

func gameKey()
    return session.game.key + ".game"
end

## Keeps the game in progress; one that has not started, or that is won, is nothing to go on with.
func saveSession()
    if session.won or moveCount() == 0 and #table().history.future == 0 then
        data.delete(gameKey())
        return
    end
    var t = table().record()
    t.v = GAME_VERSION
    t.number = session.number
    t.time = math.min(session.time, TIME_MAX)
    data.set(gameKey(), t)
end

## The game a previous run left, as {number, time, table}; nil when there is none that can be trusted.
func keptSession()
    var t = data.get(gameKey())
    if typeof(t) <> "map" or t.v <> GAME_VERSION or not isWhole(t.number, 1, session.game.deals) or not isNumber(t.time, 0, TIME_MAX) then
        return nil
    end
    var played = session.game.deal(t.number)
    if not played.replay(t) or played.isWon() then
        return nil
    end
    return {number: t.number, time: t.time, table: played}
end
