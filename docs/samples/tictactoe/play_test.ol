## Tic-tac-toe as it is played (docs/samples/tictactoe/play.ol): the screens, what is its own in a game of lib/duel.ol — Connect Four's tests cover the rest —, and the computer
## against itself.

import "play.ol"
import "../lib/i18n_testlib.ol"
import "../lib/duel_testlib.ol"

func tapCell(cell)
    var x, y = cellCentre(playLay(), cell)
    tapPoint(x, y)
end

checkLanguages()
checkHelpPage()

## Everything fits, whatever the height of the field and what the title shows.
for h = TITLE_H, VIEW_MAX, 46 do
    viewH = h
    var lay = playLay()
    assert(inField(lay.board) and inField(lay.left) and lay.board.y + lay.board.h < lay.statusY and lay.statusY < lay.left.y)
    for cell = 1, CELLS do
        var x, y = cellCentre(lay, cell)
        assert(cellUnder(lay, x, y) == cell and cellUnder(lay, x - CELL / 2 + 1, y + CELL / 2 - 1) == cell)
    end
    assert(cellUnder(lay, lay.board.x - 1, lay.board.y + 5) == nil and cellUnder(lay, lay.board.x + lay.board.w, lay.board.y + lay.board.h) == CELLS)
    for mode in MODES do
        for saved in [false, true] do
            var title = titleLayout(viewH, #LEVELS, 2, saved, mode)
            var all = title.modes.concat(title.languages).concat([title.help, title.start])
            all = all.concat(title.levels or []).concat(title.rivals or [])
            all = all.concat([title.scores, title.first, title.note, title.cont].filter(func(r) return r <> nil end))
            for i, a in all do
                assert(inField(a), "{h}: in the field")
                for j = i + 1, #all do
                    assert(not overlap(a, all[j]), "{h}: apart")
                end
            end
        end
    end
end

## A game against the computer, by touches: it goes on after the program is run again.
rng = Random(4)
data.delete(gameKey())
data.delete(book.key)
tapRect(titleLay().levels[3])
tapRect(titleLay().start)
assert(state == "play" and human == 1 and levelIdx == 3 and humansTurn())
tapCell(1)
assert(game.moves.join() == "1" and arrival.cell == 1 and not humansTurn(), "a touch plays")
tapCell(2)
assert(game.count == 1, "and not out of turn")
assert(runUntil(humansTurn) and game.count == 2 and cellAt(game, 5) == 2, "the only answer to a corner that does not lose")
tapCell(5)
assert(game.count == 2 and humansTurn(), "a square that is taken is refused")
goTitle()
loadGame()
assert(resumable <> nil and resumable.level == 3 and state == "title")
resumeKept()
assert(state == "play" and game.count == 2 and humansTurn(), "it goes on as the program begins")
goTitle()
data.set(gameKey(), {v: 0})
resumeKept()
assert(state == "title" and resumable == nil, "a save that cannot be trusted leaves the title")
game = replay([1, 5])
state = "play"
saveGame()
goTitle()

## The computer against itself, each side at its level: it plays to the end, counts for nobody, and leaves the game that was kept.
tapRect(titleLay().modes[3])
assert(playMode == "watch" and titleLay().first == nil)
tapRect(titleLay().levels[3])
tapRect(titleLay().rivals[1])
assert(levelIdx == 3 and rivalIdx == 1)
var wins = [0, 0]
for i = 1, 12 do
    tapRect(if i == 1 then titleLay().start else playLay().left)
    assert(state == "play" and isWatched() and thinker <> nil and not canUndo())
    tapCell(1)
    assert(game.count == 0, "nobody else plays")
    assert(runUntil(func() return state == "over" end), "the game comes to its end")
    if outcome.winner <> 0 then
        wins[outcome.winner] += 1
    end
end
assert(wins[1] > 0 and wins[2] == 0, "the side at the last level never loses, and beats the first level: {wins[1]}")
assert(gamesPlayed(book, 3) == 0 and gamesPlayed(book, 1) == 0, "no score")
goTitle()
loadGame()
assert(resumable <> nil and resumable.moves[1] == 1, "the human's game is still there")
tapRect(titleLay().cont)
assert(state == "play" and not isWatched() and human == 1 and game.count == 2 and playMode == "solo")

## The keys.
goTitle()
keyPressed("t")
assert(playMode == "duo")
keyPressed("right")
keyPressed("f")
assert(levelIdx == 3 and humanFirst, "two people choose neither a level nor who begins")
keyPressed("t")
assert(playMode == "watch")
keyPressed("f")
assert(humanFirst, "nor does the computer alone ask who begins")
keyPressed("up")
assert(rivalIdx == 2 and humanFirst, "up and down choose the other side's level")
keyPressed("t")
keyPressed("space")
assert(state == "play" and hover == 5)
for key in ["up", "up", "left", "left"] do
    keyPressed(key)
end
assert(hover == 1, "the aim stops at the edges")
keyPressed("right")
keyPressed("down")
keyPressed("space")
assert(game.moves[1] == 5)
runUntil(humansTurn)
keyPressed("u")
assert(game.count == 0 and humansTurn())
keyPressed("9")
assert(game.moves[1] == 9)

## Two people on the same screen: each plays in turn, with no computer and no score, and their game is kept too.
goTitle()
tapRect(titleLay().modes[2])
assert(titleLay().levels == nil and titleLay().first == nil and titleLay().scores == nil)
tapRect(titleLay().start)
assert(state == "play" and isShared() and not canUndo())
for i, cell in [1, 4, 2] do
    tapCell(cell)
    assert(game.count == i and runUntil(humansTurn) and thinker == nil, "a touch plays for whoever's turn it is")
end
assert(undoMove() and game.moves.join() == "14" and humansTurn(), "one mark is taken back, not two")
goTitle()
playMode = "solo"
humanFirst = false
loadGame()
tapRect(titleLay().cont)
assert(state == "play" and isShared() and playMode == "duo" and game.moves.join() == "14" and not humanFirst, "it goes on between two people")
humanFirst = true
for cell in [9, 5, 2, 6] do
    tapCell(cell)
    runUntil(func() return arrival == nil end)
end
assert(state == "over" and outcome.winner == 2 and outcome.result == "win" and data.get(gameKey()) == nil)
assert(gamesPlayed(book, levelIdx) == 0, "no score")
goTitle()
tapRect(titleLay().modes[1])
tapRect(titleLay().start)

## A win is counted, with the moves it took.
game = replay([1, 4, 2, 5])
levelIdx = 1
settle()
tapCell(3)
assert(outcome.winner == 1 and outcome.cells.join() == "123" and book.entries[1].wins == 1 and book.entries[1].fastest == 3 and data.get(gameKey()) == nil)
data.delete(book.key)
print("tictactoe play ok")
