## What the tests of a game in progress share (play_test, save_test, screens_test): a game from the title with nothing kept, time going by, and a
## turn thrown as two chosen dice.

import "play.ol"
import "backgammon_testlib.ol"

## The state of a game at the title with nothing kept, in the mode asked for.
func freshGame(modeName = "computer")
    data.delete(GAME_KEY)
    data.delete(SCORES_KEY)
    resetBook(book)
    rng = Random(3)
    resumable = nil
    mode = modeName
    levelIdx = 2
    humanFirst = true
    state = "title"
end

## A game begun from there, the human playing White.
func startGame(modeName = "computer")
    freshGame(modeName)
    newGame()
end

func run(seconds)
    for i = 1, math.floor(seconds / 0.016 + 0.5) do
        updateFrame(0.016)
    end
end

## The checker in the air has landed.
func landed()
    run(FLIGHT_TIME + 0.02)
end

## The turn is thrown as `d1` and `d2` and the dice settle at once.
func roll(d1, d2)
    dice = [d1, d2]
    phase = "rolling"
    afterRoll()
end

## A save that is right, for a test to spoil one thing of.
func goodSave()
    return {v: GAME_VERSION, mode: "two", level: 1, human: 1, who: 2, turns: 7, board: newBoard(), dice: [1, 6]}
end
