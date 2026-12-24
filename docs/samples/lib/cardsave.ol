## What a patience game keeps between two runs, with no screen: the game in progress, as the number of its deal and what was played since, and the statistics. Imported with
## "../lib/cardsave.ol".

import "keep.ol"
import "scorebook.ol"

const GAME_VERSION = 1
const TIME_MAX = 1000000        ## seconds

## The game being played. `game` describes it (see cardgame.ol) and does not change; the rest is of the deal in progress.
global session = {
    game: nil,
    number: 0,                  ## the number of the deal
    variant: 1,                 ## the variant it is played by, from 1
    chosen: 1,                  ## the one the next deal will be played by
    view: nil,                  ## its table (CardTable)
    screen: "game",             ## what is shown: the table, or one of the screens of options
    time: 0.0,                  ## seconds played, from the first move
    won: false,
    stuck: false                ## nothing can be played any more
}
global book = nil               ## the statistics of the variant in progress

func table()
    return session.view.table
end

func moveCount()
    return #table().history.past
end

## Whether something was played, even if it was taken back since.
func hasStarted()
    return moveCount() > 0 or #table().history.future > 0
end

func variantCount()
    return session.game.variants or 1
end

func readChosenVariant()
    session.chosen = trusted(data.get(session.game.key + ".variant"), func(v) return isWhole(v, 1, variantCount()) end) or 1
end

func chooseVariant(variant)
    session.chosen = variant
    data.set(session.game.key + ".variant", variant)
end

## The first variant has the store of a game that has only one.
func openBook()
    book = newBook(session.game.key + ".scores" + (session.variant > 1 and ".{session.variant}" or ""), 1, 1, {fewest: [0, COUNT_MAX], fastest: [0, TIME_MAX]})      ## the last two are 0 until a game is won
    loadBook(book)
end

## The game is won, and its record is brought up to date.
func winGame()
    session.won = true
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
    if session.won or not hasStarted() then
        data.delete(gameKey())
        return
    end
    var t = table().record()
    t.v = GAME_VERSION
    t.number = session.number
    t.variant = session.variant
    t.time = math.min(session.time, TIME_MAX)
    data.set(gameKey(), t)
end

## The game a previous run left, as {number, variant, time, table}; nil when there is none that can be trusted.
func keptSession()
    var t = data.get(gameKey())
    if typeof(t) <> "map" or t.v <> GAME_VERSION or not isWhole(t.number, 1, session.game.deals) or not isNumber(t.time, 0, TIME_MAX) then
        return nil
    end
    var variant = t.variant or 1        ## a game kept before there were variants has none
    if not isWhole(variant, 1, variantCount()) then
        return nil
    end
    var played = session.game.deal(t.number, variant)
    if not played.replay(t) or played.isWon() then
        return nil
    end
    return {number: t.number, variant: variant, time: t.time, table: played}
end
