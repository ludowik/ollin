## The save of a game in progress, with no drawing: the position as the turn began, whose turn it is and what they threw, the mode and
## the level. The moves of a turn that was left half played are given up (the dice are not thrown again): the game comes back at the
## start of the turn. A save that is not a game that can have been played — a position that has lost a checker, a die that is not a die — is
## refused whole, and the game starts as if there were none. Only a game that is going on is kept; a finished one is in the scores,
## and one of the computer against itself is nobody's.

import "state.ol"
import "../lib/keep.ol"

const GAME_KEY = "backgammon.game"
const GAME_VERSION = 1

func gameSaveState()
    var t = {v: GAME_VERSION, mode: mode, level: levelIdx, human: human, who: who, turns: turns,
        board: copyBoard(turnStart)}
    if dice <> nil then
        t.dice = dice.copy()
    end
    return t
end

func boardSaveValid(t)
    if typeof(t) <> "map" or not isArrayOf(t.pts, POINTS, POINTS, func(n) return isWhole(n, -CHECKERS, CHECKERS) end) then
        return false
    end
    for name in ["bar", "off"] do
        if not isArrayOf(t[name], 2, 2, func(n) return isWhole(n, 0, CHECKERS) end) then
            return false
        end
    end
    return countsRight(t) and not isOver(t)
end

## Whether what was read back is a game that can be played on from where it was left.
func gameSaveValid(t)
    if typeof(t) <> "map" or t.v <> GAME_VERSION then
        return false
    end
    if not isOneOf(t.mode, ["computer", "two"]) or not inRanges(t, {level: [1, #LEVELS], human: [1, 2], who: [1, 2], turns: [0, 1000000]}, {}) then
        return false
    end
    if not boardSaveValid(t.board) then
        return false
    end
    return t.dice == nil or isArrayOf(t.dice, 2, 2, func(d) return isWhole(d, 1, 6) end)
end

## Puts the game back as the save has it, but for the throw, which the caller sets once the turn has begun.
func applySave(t)
    mode = t.mode
    levelIdx = t.level
    human = t.human
    humanFirst = human == 1
    who = t.who
    turns = t.turns
    board = copyBoard(t.board)
end

func forgetGame()
    data.delete(GAME_KEY)
    resumable = nil
end

## Keeps the game in progress. A game that has not begun is nothing to go on with, and takes back what an earlier one had kept.
func saveGame()
    if state <> "play" or isWatched() then
        return
    end
    if turns == 0 and dice == nil then
        forgetGame()
        return
    end
    var t = gameSaveState()
    data.set(GAME_KEY, t)
    resumable = t
end

## At the start: the game a previous run kept, when there is one to trust.
func loadGame()
    resumable = trusted(data.get(GAME_KEY), gameSaveValid)
end
