## The save of a game of backgammon (docs/samples/backgammon/save.ol): what is kept, what is given back, and that a store that is not a
## game that could have been played is refused whole.

import "play.ol"
import "backgammon_testlib.ol"

func begin()
    data.delete(GAME_KEY)
    data.delete(SCORES_KEY)
    resetBook(book)
    rng = Random(3)
    resumable = nil
    mode = "computer"
    levelIdx = 2
    humanFirst = true
    state = "title"
    newGame()
end

begin()
assert(resumable == nil and data.get(GAME_KEY) == nil, "nothing is kept of a game that has not begun")
dice = [4, 2]
phase = "rolling"
afterRoll()
assert(resumable <> nil and data.get(GAME_KEY) <> nil, "a game with a throw is kept")
var t = gameSaveState()
assert(t.v == GAME_VERSION and t.mode == "computer" and t.level == 2 and t.who == 1 and t.turns == 0 and t.dice[1] == 4 and t.dice[2] == 2)
assert(boardKey({pts: t.board.pts, bar: t.board.bar, off: t.board.off}) == boardKey(newBoard()), "the position as the turn began")
board.pts[24] = 0
t = gameSaveState()
assert(t.board.pts[24] == 2, "and not as the turn goes on")

loadGame()
assert(resumable <> nil and resumable.dice[2] == 2, "what was kept is read back")
data.delete(GAME_KEY)
loadGame()
assert(resumable == nil, "nothing kept, nothing to go on with")

## What is read back is trusted only when it is a game.
func goodSave()
    return {v: GAME_VERSION, mode: "two", level: 1, human: 1, who: 2, turns: 7, board: {pts: newBoard().pts.copy(), bar: [0, 0], off: [0, 0]}, dice: [1, 6]}
end

func refused(t, why)
    data.set(GAME_KEY, t)
    loadGame()
    assert(resumable == nil, "{why}: the game is not gone on with")
    resumable = nil
end

data.set(GAME_KEY, goodSave())
loadGame()
assert(resumable <> nil and resumable.turns == 7 and resumable.mode == "two", "a save that is right is read")
var noDice = goodSave()
noDice.dice = nil
data.set(GAME_KEY, noDice)
loadGame()
assert(resumable <> nil, "with no throw too")

var s = goodSave()
s.v = GAME_VERSION + 1
refused(s, "another version")
s = goodSave()
s.mode = "three"
refused(s, "a mode that does not exist")
s = goodSave()
s.level = 4
refused(s, "a level that does not exist")
s = goodSave()
s.human = 3
refused(s, "a player that does not exist")
s = goodSave()
s.who = 0
refused(s, "whose turn is it, nobody")
s = goodSave()
s.turns = -1
refused(s, "a negative number of turns")
s = goodSave()
s.turns = 1.5
refused(s, "a number of turns that is not whole")
s = goodSave()
s.dice = [1, 7]
refused(s, "a die that is not a die")
s = goodSave()
s.dice = [3]
refused(s, "one die")
s = goodSave()
s.dice = "46"
refused(s, "dice that are a text")
s = goodSave()
s.board.pts[24] = 3
refused(s, "a checker that appeared")
s = goodSave()
s.board.pts[24] = 1
refused(s, "a checker that is gone")
s = goodSave()
s.board.pts[24] = 30
refused(s, "more checkers on a point than there are")
s = goodSave()
s.board.pts = [0, 0, 0]
refused(s, "a board that is too short")
s = goodSave()
s.board.bar = [0]
refused(s, "a bar that is too short")
s = goodSave()
s.board.off = [15, 15]
refused(s, "a game that is over")
s = goodSave()
s.board.bar = [1, 0]
refused(s, "a checker on the bar that is also on the board")
s = goodSave()
s.board = "board"
refused(s, "a board that is a text")
s = goodSave()
s.board.pts[2] = 2.5
refused(s, "a count that is not whole")
refused("save", "a text")
refused(7, "a number")
refused([1, 2], "an array")
data.delete(GAME_KEY)
print("backgammon save ok")
