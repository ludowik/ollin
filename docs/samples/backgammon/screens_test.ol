## What touches, clicks and keys do on backgammon's screens (docs/samples/backgammon/screens.ol): the title's choices, choosing a checker
## and sending it where it can go (a point, the bar, the tray), the dice, the buttons of a game and of its end, the pointers, and the keys.
## The rectangles are the drawing's own.

import "screens.ol"
import "play_testlib.ol"

func centre(r)
    return r.x + r.w / 2, r.y + r.h / 2
end

func tapRect(r)
    var x, y = centre(r)
    pointerDown("mouse", x, y)
    pointerUp("mouse", x, y)
end

func tapPoint(a)
    var lay = playLay()
    if a == BAR then
        tapRect(lay.hinge)
    else
        tapRect(pointRect(lay, a))
    end
end

func tapTray(p)
    tapRect(playLay().trays[p])
end

## The title, with nothing kept, at a known height of field.
func title()
    freshGame()
    viewH = 800
    pointerId = nil
end

## A game begun from the title in `modeName`, and the turn thrown as d1 and d2 on the board `b`.
func begun(modeName, b, d1, d2)
    title()
    mode = modeName
    newGame()
    if b <> nil then
        board = b
        beginTurn()
    end
    if d1 <> nil then
        dice = [d1, d2]
        phase = "rolling"
        afterRoll()
    end
end

## ── The title ────────────────────────────────────────────────────────────────────────────────────────────────────────────
title()
var lay = titleLay()
tapRect(lay.modes[2])
assert(mode == "two" and state == "title", "two people at one screen is chosen by touching it")
tapRect(lay.first)
assert(humanFirst, "who plays first is not asked in a game of two")
tapRect(lay.levels[3])
assert(levelIdx == 3 and mode == "computer", "touching a level chooses it, and is a game against the computer")
tapRect(lay.levels[1])
assert(levelIdx == 1)
tapRect(lay.first)
assert(not humanFirst)
tapRect(lay.first)
assert(humanFirst)
tapRect(lay.scores)
assert(state == "title" and levelIdx == 1 and mode == "computer", "the scores are only shown")
tapRect(lay.modes[1])
assert(mode == "computer")
tapRect(lay.start)
assert(state == "play" and phase == "roll" and who == 1 and mode == "computer" and levelIdx == 1 and humansTurn(), "the game begins")

title()
humanFirst = false
tapRect(titleLay().start)
assert(state == "play" and human == 2 and not humansTurn(), "the computer plays first when the title said so")

title()
var saved = goodSave()
saved.level = 3
saved.turns = 4
saved.dice = nil
data.set(GAME_KEY, saved)
loadGame()
lay = titleLay()
assert(lay.cont <> nil, "a game that was kept can be gone on with")
tapRect(lay.cont)
assert(state == "play" and mode == "two" and levelIdx == 3 and who == 2 and turns == 4, "it is the one that comes back")
title()
saved = goodSave()
saved.level = 3
saved.turns = 4
saved.dice = nil
data.set(GAME_KEY, saved)
loadGame()
tapRect(titleLay().start)
assert(state == "play" and turns == 0 and resumable == nil and data.get(GAME_KEY) == nil, "and New game gives it up")

## ── The computer against itself ──────────────────────────────────────────────────────────────────────────────────────────
title()
saved = goodSave()
data.set(GAME_KEY, saved)
loadGame()
tapRect(titleLay().modes[3])
assert(isWatched() and titleLay().first == nil)
tapRect(titleLay().levels[2])
tapRect(titleLay().rivals[1])
assert(levelIdx == 2 and rivalIdx == 1 and isWatched(), "a level for each side")
tapRect(titleLay().start)
assert(not humansTurn() and not canRoll())
tapRect(playLay().dice)
assert(phase == "roll" and dice == nil, "nobody else throws")
for i = 1, 40000 do
    if state == "over" then
        break
    end
    updateFrame(0.05)
    assert(not canMove() and not canUndo())
end
assert(state == "over" and turns > 10, "it plays both sides to the end")
assert(gamesPlayed(book, 1) + gamesPlayed(book, 2) + gamesPlayed(book, TWO_ROW) == 0, "with no score")
tapRect(playLay().left)
assert(state == "play" and turns == 0 and isWatched())
run(3)
keyPressed("space")
assert(turns == 0 and phase == "roll", "another game at once")
goTitle()
loadGame()
tapRect(titleLay().cont)
assert(mode == "two" and turns == 7, "and the game that was kept is still there")
title()
keyPressed("t")
keyPressed("t")
keyPressed("up")
assert(isWatched() and rivalIdx == 2 and humanFirst, "up and down choose Black's level")
keyPressed("t")
assert(mode == "computer")

## ── The dice ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
begun("computer", nil, nil, nil)
tapRect(playLay().dice)
assert(phase == "rolling" and dice <> nil, "touching the dice throws them")
tapRect(playLay().dice)
assert(phase == "rolling", "once")
begun("computer", nil, nil, nil)
tapPoint(8)
assert(phase == "roll", "a point is not the dice")

## ── Both dice with one touch ──────────────────────────────────────────────────────────────────────────────────────────────
begun("computer", nil, 3, 1)
tapPoint(8)
tapPoint(4)
assert(board.pts[8] == 2 and board.pts[5] == 1 and chainNext <> nil and flight <> nil, "the point both dice reach takes the checker there, the first move at once")
landed()
assert(board.pts[5] == 0 and board.pts[4] == 1 and left.len() == 0, "and the second when it has landed")

## ── Choosing a checker and moving it ─────────────────────────────────────────────────────────────────────────────────────
begun("computer", nil, 3, 1)
tapPoint(1)
assert(selected == nil, "a point of the other side is not chosen")
tapPoint(13)
assert(selected == 13, "13 can go to 10")
tapPoint(24)
assert(selected == 24, "another is chosen instead: 24 can go to 21 and 23")
tapPoint(15)
assert(selected == nil and flight == nil, "a place that is nothing to go to or from lets go")
tapPoint(8)
assert(selected == 8)
tapPoint(8)
assert(selected == nil, "touched again, it lets go")
tapPoint(8)
tapPoint(5)
assert(board.pts[8] == 2 and board.pts[5] == 1 and selected == nil and flight <> nil, "the checker goes where it was sent")
tapPoint(6)
assert(selected == nil, "while it is in the air nothing is chosen")
landed()
tapPoint(6)
assert(selected == 6 and destinations().join(",") == "5", "then the 1 is all there is for the 6")
tapPoint(5)
landed()
assert(who == 2 and board.pts[5] == 2 and turns == 1, "the turn is over")
tapPoint(12)
assert(selected == nil, "and the computer's checkers are not the human's")

## ── The bar, and a checker borne off ─────────────────────────────────────────────────────────────────────────────────────
begun("two", boardOf([[20, 2], [19, -1], [5, 1]], [1, 0]), 6, 3)
assert(#legal == 2 and legal[1].from == BAR)
tapPoint(20)
assert(selected == nil, "with a checker on the bar nothing else is chosen")
tapPoint(BAR)
assert(selected == BAR and destinations().sort().join(",") == "19,22", "the bar is chosen: it enters on 19 with the 6 and on 22 with the 3")
tapPoint(19)
assert(board.bar[1] == 0 and board.pts[19] == 1 and board.bar[2] == 1, "and the blot there is hit")

begun("two", boardOf([[2, 1], [1, 1]], [0, 0], [13, 0]), 2, 1)
tapPoint(2)
assert(selected == 2 and destinations().has(OFF) and destinations().has(1))
tapTray(2)
assert(board.off[1] == 13 and selected == 2, "the other player's tray is not a place to bear off to")
tapTray(1)
assert(board.off[1] == 14 and board.pts[2] == 0, "a checker is borne off into its own tray")
landed()
tapPoint(1)
assert(selected == 1 and destinations().has(OFF))
tapPoint(1)
assert(outcome <> nil and board.off[1] == 15, "or by touching it twice")

## ── A turn that cannot be played ─────────────────────────────────────────────────────────────────────────────────────────
begun("two", boardOf([[9, 1], [20, 1], [8, -2], [2, -2], [3, -2], [14, -2], [19, -2]]), 6, 1)
assert(phase == "pass")
tapPoint(9)
assert(who == 2 and phase == "roll", "a touch gives it up")
begun("two", boardOf([[9, 1], [20, 1], [8, -2], [2, -2], [3, -2], [14, -2], [19, -2]]), 6, 1)
tapRect(playLay().dice)
assert(who == 2, "and so does touching the dice")

## ── The buttons ──────────────────────────────────────────────────────────────────────────────────────────────────────────
begun("computer", nil, 3, 1)
tapRect(playLay().left)
assert(#done == 0, "Undo with nothing to take back does nothing")
tapPoint(8)
tapPoint(5)
landed()
assert(#done == 1)
tapRect(playLay().left)
assert(#done == 0 and board.pts[8] == 3, "Undo takes the move back")
tapRect(playLay().right)
assert(state == "title" and resumable <> nil, "Menu goes to the title, and the game is kept")

begun("two", boardOf([[1, 1]], [0, 0], [14, 0]), 1, 2)
tapPoint(1)
tapPoint(1)
assert(outcome <> nil)
landed()
assert(state == "over")
tapRect(playLay().left)
assert(state == "play" and turns == 0 and who == 1, "Play again begins another game")
begun("two", boardOf([[1, 1]], [0, 0], [14, 0]), 1, 2)
tapPoint(1)
tapPoint(1)
landed()
tapRect(playLay().right)
assert(state == "title", "or Menu")

## ── The pointers ─────────────────────────────────────────────────────────────────────────────────────────────────────────
begun("computer", nil, 3, 1)
var lay8 = pointRect(playLay(), 8)
var x8, y8 = centre(lay8)
pointerDown(0, x8, y8)
assert(pointerId == 0 and selected == 8, "a finger numbered 0 is followed")
pointerDown(1, x8, y8)
pointerUp(1, x8, y8)
assert(pointerId == 0 and selected == 8, "another finger does nothing, and its lift does not let go of the first")
pointerUp(0, x8, y8)
assert(pointerId == nil)
pointerDown("mouse", x8, y8)
releaseLostPointer(0, false)
assert(pointerId == nil, "a press that was never seen to lift is let go of")
tapPoint(8)

## ── The keys ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
title()
keyPressed("left")
assert(levelIdx == 1)
keyPressed("left")
assert(levelIdx == 1, "no level before the first")
keyPressed("right")
keyPressed("right")
keyPressed("right")
assert(levelIdx == #LEVELS)
keyPressed("t")
assert(mode == "two")
keyPressed("f")
assert(humanFirst, "not asked in a game of two")
keyPressed("t")
keyPressed("t")
assert(mode == "computer")
keyPressed("f")
assert(not humanFirst)
keyPressed("c")
assert(state == "title", "nothing to go on with")
keyPressed("space")
assert(state == "play" and human == 2)
begun("computer", nil, nil, nil)
keyPressed("space")
assert(phase == "rolling", "space throws the dice")
run(ROLL_TIME + 0.1)
assert(phase == "move")
begun("computer", nil, 3, 1)
humanMove(8, 5)
landed()
keyPressed("u")
assert(#done == 0, "u takes the move back")
keyPressed("escape")
assert(state == "title")
begun("two", boardOf([[1, 1]], [0, 0], [14, 0]), 1, 2)
humanMove(1, OFF)
landed()
keyPressed("space")
assert(state == "play" and turns == 0, "space plays again")
begun("two", boardOf([[1, 1]], [0, 0], [14, 0]), 1, 2)
humanMove(1, OFF)
landed()
keyPressed("m")
assert(state == "title")
## ── The language ─────────────────────────────────────────────────────────────────────────────────────────────────────────
title()
setLanguage("fr")
data.delete(i18n.key)
lay = titleLay()
tapRect(lay.languages[2])
assert(i18n.lang == "en" and data.get(i18n.key) == "en" and state == "title", "touching a language speaks it, and keeps it for the next run")
keyPressed("l")
assert(i18n.lang == "fr" and data.get(i18n.key) == "fr", "the l key goes to the next language, the first after the last")
tapRect(lay.languages[1])
assert(i18n.lang == "fr")
data.delete(i18n.key)

## the rules, opened from the title and left by any touch or key, which does nothing else
title()
tapRect(titleLay().help)
assert(helpOpen and state == "title", "the rules open from the title")
tapRect(titleLay().start)
assert(not helpOpen and state == "title", "any touch closes them, and does not begin a game")
keyPressed("h")
assert(helpOpen, "H opens them")
keyPressed("space")
assert(not helpOpen and state == "title", "any key closes them, and does not begin a game")
keyPressed("h")
keyPressed("l")
assert(not helpOpen and i18n.lang == "fr", "a key that closes them does not change the language")
print("backgammon screens ok")
