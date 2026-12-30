## Tic-tac-toe as it is played (docs/samples/tictactoe/play.ol): the screens, what is its own in a game of lib/duel.ol — Connect Four's tests cover the rest —, and the computer
## against itself.

import "play.ol"
import "../lib/i18n_testlib.ol"

const FRAME = 0.016

func tapRect(r)
    pointerDown(0, r.x + r.w / 2, r.y + r.h / 2)
    pointerUp(0, r.x + r.w / 2, r.y + r.h / 2)
end

func tapCell(cell)
    var x, y = cellCentre(playLay(), cell)
    pointerDown(0, x, y)
    pointerUp(0, x, y)
end

func runUntil(done)
    for i = 1, 5000 do
        if done() then
            return true
        end
        updateFrame(FRAME)
    end
    return false
end

checkLanguages()
checkHelpPage()

## Everything fits, whatever the height of the field and what the title shows.
func inField(r)
    return r.x >= 0 and r.y >= 0 and r.x + r.w <= VIEW_W and r.y + r.h <= viewH
end
for h = VIEW_MIN, VIEW_MAX, 46 do
    viewH = h
    var lay = playLay()
    assert(inField(lay.board) and inField(lay.left) and lay.board.y + lay.board.h < lay.statusY and lay.statusY < lay.left.y)
    for cell = 1, CELLS do
        var x, y = cellCentre(lay, cell)
        assert(cellUnder(lay, x, y) == cell and cellUnder(lay, x - CELL / 2 + 1, y + CELL / 2 - 1) == cell)
    end
    assert(cellUnder(lay, lay.board.x - 1, lay.board.y + 5) == nil and cellUnder(lay, lay.board.x + lay.board.w, lay.board.y + lay.board.h) == CELLS)
    for watched in [false, true] do
        for saved in [false, true] do
            var title = titleLayout(viewH, #LEVELS, 2, saved, watched)
            var all = title.modes.concat(title.levels).concat(title.languages).concat([title.help, title.scores, title.start])
            all = all.concat(watched and title.rivals or [title.first]).concat(saved and [title.cont] or [])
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
assert(resumable <> nil and resumable.level == 3)

## The computer against itself, each side at its level: it plays to the end, counts for nobody, and leaves the game that was kept.
tapRect(titleLay().modes[2])
assert(watching and titleLay().first == nil)
tapRect(titleLay().levels[3])
tapRect(titleLay().rivals[1])
assert(levelIdx == 3 and rivalIdx == 1)
var wins = [0, 0]
for i = 1, 12 do
    tapRect(i == 1 and titleLay().start or playLay().left)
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
assert(state == "play" and not isWatched() and human == 1 and game.count == 2 and not watching)

## The keys.
goTitle()
keyPressed("t")
assert(watching)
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

## A win is counted, with the moves it took.
game = replay([1, 4, 2, 5])
levelIdx = 1
settle()
tapCell(3)
assert(outcome.winner == 1 and outcome.cells.join() == "123" and book.entries[1].wins == 1 and book.entries[1].fastest == 3 and data.get(gameKey()) == nil)
data.delete(book.key)
print("tictactoe play ok")
