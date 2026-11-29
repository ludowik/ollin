## What a frame of backgammon does (docs/samples/backgammon/play.ol): the dice, the moves of a turn and taking one back, a move that can only
## be made one way made by itself, a turn that cannot be played, the computer's turn, two people at one screen, the end of a game and what it
## is worth, and going on with a game that was kept.

import "play.ol"
import "play_testlib.ol"

## Runs until `done` says so, for at most `seconds`; whether it did.
func runUntil(check, seconds)
    for i = 1, math.floor(seconds / 0.016) do
        if check() then
            return true
        end
        updateFrame(0.016)
    end
    return check()
end

## ── A game begins ────────────────────────────────────────────────────────────────────────────────────────────────────────
startGame("computer")
assert(state == "play" and phase == "roll" and who == 1 and turns == 0 and outcome == nil and dice == nil)
assert(boardKey(board) == boardKey(newBoard()) and humansTurn() and canRoll() and not canUndo())
assert(resumable == nil, "a game that has not begun is not kept")

## ── The dice ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
assert(humanRoll() and phase == "rolling" and dice <> nil and not canRoll(), "the human throws the dice, and they are in the air")
assert(not humanRoll(), "once")
assert(dice[1] >= 1 and dice[1] <= 6 and dice[2] >= 1 and dice[2] <= 6)
run(ROLL_TIME - 0.1)
assert(phase == "rolling", "they take a moment to settle")
run(0.2)
assert(phase == "move" and needed >= 1 and #left >= 2 and #legal > 0, "and then the moves can be made")
assert(resumable <> nil and resumable.dice[1] == dice[1], "the throw is kept, so that a game left now cannot throw again")

## ── Leaving while the dice are in the air ───────────────────────────────────────────────────────────────────────────────────
startGame("computer")
humanRoll()
run(0.1)
var thrown = dice.copy()
goTitle()
assert(resumable <> nil and resumable.dice[1] == thrown[1] and resumable.dice[2] == thrown[2], "the throw is kept as soon as it is made")
continueGame()
assert(dice[1] == thrown[1] and dice[2] == thrown[2] and phase == "move", "and comes back, not thrown again")

## ── A turn, move by move ─────────────────────────────────────────────────────────────────────────────────────────────────
startGame("computer")
roll(3, 1)
assert(phase == "move" and needed == 2 and left.len() == 2 and humansTurn())
assert(not humanMove(24, 22), "a move that is not one of the turn's is refused")
assert(not humanMove(8, 4), "a distance that is not a die")
assert(select(8) and selected == 8 and destinations().sort().join(",") == "5,7", "choosing a checker shows where it can go: 3 and 1")
assert(not select(1), "a point of the other side cannot be chosen")
assert(selected == nil)
assert(humanMove(8, 5) and board.pts[8] == 2 and board.pts[5] == 1 and left.len() == 1 and needed == 1)
assert(not humansTurn() and not humanMove(6, 5), "while the checker is in the air nothing is moved")
assert(flight <> nil and not canUndo())
landed()
assert(flight == nil and humansTurn() and phase == "move" and legal.len() > 0)
assert(canUndo() and takeBackMove() and board.pts[8] == 3 and board.pts[5] == 0 and left.len() == 2 and needed == 2 and #done == 0, "a move is taken back")
assert(noAuto and not canUndo() and not takeBackMove(), "and there is nothing more to take back")
assert(humanMove(8, 5))
landed()
assert(humanMove(6, 5))
assert(outcome == nil and who == 1, "the turn ends when the last checker lands")
landed()
assert(who == 2 and phase == "roll" and turns == 1 and board.pts[5] == 2 and board.pts[8] == 2 and board.pts[6] == 4, "and goes to the other side")
assert(resumable <> nil and resumable.who == 2 and resumable.dice == nil and resumable.board.pts[5] == 2, "the game is kept as the turn begins")
assert(countsRight(board))

## ── Both dice one after the other, with one touch ───────────────────────────────────────────────────────────────────────────────
startGame("computer")
roll(3, 1)
assert(select(8) and chainTargets().len() == 1 and chainTargets()[1].to == 4, "a 3 then a 1 take the checker on 8 to 4, which neither die does alone")
assert(chainsTo(4) and not chainsTo(5) and not chainsTo(7), "the points one die reaches are not offered again")
assert(select(6) and chainsTo(2) and chainTargets().len() == 1, "another checker, its own end point")
select(8)
assert(humanChain(4) and board.pts[8] == 2 and board.pts[5] == 1 and left.len() == 1 and chainNext <> nil, "the first move is made at once")
landed()
assert(board.pts[5] == 0 and board.pts[4] == 1 and left.len() == 0 and chainNext == nil, "and the second as soon as the first has landed")
landed()
assert(who == 2 and phase == "roll" and board.pts[4] == 1 and board.pts[8] == 2 and countsRight(board), "and the turn ends")

## A hit on the way: the order that hits is the one played
startGame("two")
board = boardOf([[8, 1], [6, 1], [5, -1]], [0, 0], [13, 14])
beginTurn()
roll(3, 1)
assert(select(8))
assert(chainTargets().len() == 1 and chainTargets()[1].to == 4 and chainTargets()[1].first.to == 5 and chainTargets()[1].first.die == 3, "the 3 first lands on the blot on 5 and hits it")
select(8)
assert(humanChain(4) and board.bar[2] == 1, "the blot goes to the bar with the first move")
landed()
landed()
assert(board.pts[4] == 1 and board.pts[8] == 0 and who == 2)

## A double chains two of its dice, and nothing is offered when only one die is left
startGame("two")
board = boardOf([[13, 2]], [0, 0], [13, 0])
beginTurn()
roll(2, 2)
assert(select(13) and chainTargets().len() == 1 and chainTargets()[1].to == 9, "two 2s take the checker from 13 to 9")
select(13)
humanMove(13, 11)
landed()
select(11)
assert(left.len() == 3 and chainTargets().len() == 1 and chainTargets()[1].to == 7)
startGame("two")
roll(3, 1)
select(8)
humanMove(8, 5)
landed()
select(6)
assert(chainTargets().len() == 0, "with one die left there is nothing to chain")

## ── Two dice take a checker off: the smaller is used ─────────────────────────────────────────────────────────────────────────
startGame("two")
board = boardOf([[3, 1], [2, 1]], [0, 0], [13, 0])
beginTurn()
roll(4, 6)
assert(#legal == 2 and legal[1].from == 3 and legal[2].from == 3, "a 4 and a 6 each bear the checker on 3 off")
assert(humanMove(3, OFF) and left.len() == 1 and left[1] == 6, "the smaller die is used, and the larger is left for the rest of the turn")
landed()
assert(humanMove(2, OFF) and board.off[1] == 15 and outcome <> nil)

## ── A hit ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
startGame("two")
board = boardOf([[10, 1], [20, 2], [7, -1], [1, -2]])
beginTurn()
roll(3, 4)
assert(select(10) and destinations().has(7))
assert(humanMove(10, 7) and board.bar[2] == 1 and board.pts[7] == 1, "a blot is hit, and goes to the bar")
landed()
assert(takeBackMove() and board.bar[2] == 0 and board.pts[7] == -1 and board.pts[10] == 1, "and comes back with the move")

## ── The only move is made by itself ──────────────────────────────────────────────────────────────────────────────────────
startGame("two")
board = boardOf([[9, 1], [8, -2], [2, -2]])
beginTurn()
roll(6, 1)
assert(phase == "move" and needed == 1 and #legal == 1 and legal[1].die == 6, "only the 6 can be played: after it the 1 is shut, and 9>8 is too")
assert(onlyMove() <> nil and onlyMove().from == 9 and onlyMove().to == 3)
run(AUTO_TIME - 0.1)
assert(flight == nil and board.pts[9] == 1, "it waits a moment")
run(0.2)
assert(flight <> nil and board.pts[3] == 1 and board.pts[9] == 0, "and is made")
landed()
assert(who == 2 and phase == "roll", "which ends the turn")

startGame("two")
board = boardOf([[9, 1], [8, -2], [2, -2]])
beginTurn()
roll(5, 4)
assert(#legal == 2 and onlyMove() == nil, "9>4 and 9>5 can each be played: nothing is made by itself")
run(2.0)
assert(flight == nil and #done == 0)

## Two moves, each the only one: the first is made, taken back, and then left to the human.
startGame("two")
board = boardOf([[9, 1], [4, -2]])
beginTurn()
roll(6, 5)
assert(needed == 2 and #legal == 1 and legal[1].to == 3, "9>4 is shut: the 6 is all there is")
run(AUTO_TIME + 0.05)
assert(#done == 1)
landed()
assert(phase == "move" and needed == 1 and #legal == 1 and legal[1].to == OFF, "then the 5 bears the checker off")
assert(takeBackMove() and board.pts[9] == 1 and needed == 2 and left.len() == 2)
run(AUTO_TIME + 1.0)
assert(#done == 0 and flight == nil, "the only move is not made again: the human is in charge")
assert(humanMove(9, 3))
landed()
assert(humanMove(3, OFF) and board.off[1] == 1 and needed == 0, "and plays the turn out")

## ── A turn that cannot be played ─────────────────────────────────────────────────────────────────────────────────────────
startGame("two")
board = boardOf([[9, 1], [20, 1], [8, -2], [2, -2], [3, -2], [14, -2], [19, -2]])
beginTurn()
roll(6, 1)
assert(#legal == 0 and phase == "pass" and needed == 0, "nothing can be played")
run(PASS_TIME - 0.2)
assert(who == 1 and phase == "pass")
run(0.4)
assert(who == 2 and phase == "roll" and turns == 1, "the turn is given up")
board = boardOf([[9, 1], [20, 1], [8, -2], [2, -2], [3, -2], [14, -2], [19, -2]])
who = 1
beginTurn()
roll(6, 1)
assert(skipPass() and who == 2 and not skipPass(), "or at a touch")

## ── The computer's turn ──────────────────────────────────────────────────────────────────────────────────────────────────
startGame("computer")
humanFirst = false
newGame()
assert(human == 2 and who == 1 and not humansTurn() and not canRoll(), "the human plays Black, and White is the computer's")
run(0.3)
assert(phase == "roll" and dice == nil, "the computer lets the board be seen before it throws")
assert(runUntil(func() return who == 2 and phase == "roll" end, 30), "it throws, thinks, plays its moves, and gives the turn to the human")
assert(turns == 1 and countsRight(board) and boardKey(board) <> boardKey(newBoard()) and humansTurn() and canRoll())
assert(resumable <> nil and resumable.who == 2, "kept as the human's turn begins")

startGame("computer")
roll(3, 1)
assert(humanMove(8, 5))
landed()
assert(humanMove(6, 5))
landed()
assert(who == 2 and not humansTurn(), "the computer is next")
assert(not humanRoll() and not humanMove(13, 10) and not select(13) and not takeBackMove(), "and the human cannot do anything meanwhile")
assert(runUntil(func() return who == 1 and phase == "roll" end, 30) and turns == 2 and countsRight(board) and humansTurn())

## ── Two people at one screen ─────────────────────────────────────────────────────────────────────────────────────────────
startGame("two")
assert(isHuman(1) and isHuman(2) and scoreRow() == TWO_ROW)
roll(3, 1)
assert(humanMove(8, 5))
landed()
assert(humanMove(6, 5))
landed()
assert(who == 2 and humansTurn() and canRoll(), "the other person throws, nobody is the computer")
run(2.0)
assert(phase == "roll" and dice == nil, "and nothing is done for them")
roll(3, 1)
assert(humansTurn() and phase == "move" and #legal > 0, "and plays like the first")

## ── The end of a game, and what it is worth ──────────────────────────────────────────────────────────────────────────────
func lastMove(who_, boardNow, off, d1, d2, from)
    who = who_
    board = boardNow
    board.off = off.copy()
    beginTurn()
    roll(d1, d2)
    var m = pickMove(from, OFF)
    assert(m <> nil, "the last checker can be borne off")
    makeMove(m)
end

startGame("computer")
lastMove(1, boardOf([[1, 1], [20, -15]]), [14, 0], 1, 2, 1)
assert(outcome.winner == 1 and outcome.value == 2 and outcome.result == "win", "a gammon: the loser has borne nothing off")
assert(state == "play" and not humansTurn() and not canUndo(), "the screen follows when the checker lands")
assert(book.entries[2].wins == 1 and book.entries[2].gammons == 1 and book.entries[2].backgammons == 0 and book.entries[2].streak == 1, "it is counted at once")
assert(resumable == nil and data.get(GAME_KEY) == nil, "and nothing of it is kept")
landed()
assert(state == "over" and not canRoll())
assert(gamesPlayed(book, 1) == 0 and gamesPlayed(book, 3) == 0 and gamesPlayed(book, TWO_ROW) == 0, "at its own level only")

startGame("computer")
lastMove(1, boardOf([[1, 1], [3, -1], [20, -14]]), [14, 0], 1, 2, 1)
assert(outcome.value == 3 and book.entries[2].backgammons == 1 and book.entries[2].gammons == 0, "a backgammon: one of the loser's is in the winner's home board")

startGame("computer")
lastMove(1, boardOf([[1, 1], [20, -14]]), [14, 1], 1, 2, 1)
assert(outcome.value == 1 and book.entries[2].wins == 1 and book.entries[2].gammons == 0, "a single game: the loser has borne one off")

startGame("computer")
human = 2
lastMove(1, boardOf([[1, 1], [20, -15]]), [14, 0], 1, 2, 1)
assert(outcome.winner == 1 and outcome.result == "loss" and book.entries[2].losses == 1 and book.entries[2].wins == 0, "the computer's win is the human's loss")

startGame("two")
lastMove(1, boardOf([[1, 1], [20, -15]]), [14, 0], 1, 2, 1)
assert(outcome.result == "win" and book.entries[TWO_ROW].wins == 1 and book.entries[TWO_ROW].gammons == 1 and gamesPlayed(book, 2) == 0, "two people: White's win, in its own row")
startGame("two")
lastMove(2, boardOf([[24, -1], [10, 15]]), [0, 14], 1, 2, 24)
assert(outcome.winner == 2 and outcome.result == "loss" and book.entries[TWO_ROW].losses == 1 and book.entries[TWO_ROW].wins == 0, "and Black's win is its loss")

## ── A game that is kept, and gone on with ────────────────────────────────────────────────────────────────────────────────
startGame("computer")
roll(3, 1)
assert(humanMove(8, 5))
landed()
assert(resumable <> nil and resumable.dice[1] == 3 and resumable.dice[2] == 1 and resumable.board.pts[8] == 3 and resumable.turns == 0, "kept as the turn began, with its dice")
goTitle()
assert(state == "title" and resumable <> nil and flight == nil)
levelIdx = 3
mode = "two"
continueGame()
assert(state == "play" and mode == "computer" and levelIdx == 2 and who == 1 and dice[1] == 3 and phase == "move", "the game is as it was kept")
assert(board.pts[8] == 3 and board.pts[5] == 0 and #done == 0 and left.len() == 2 and needed == 2 and humansTurn(), "the moves of the turn are given up, and not the dice")
assert(humanMove(8, 5))
landed()
assert(humanMove(6, 5))
landed()
goTitle()
assert(resumable.who == 2 and resumable.turns == 1 and resumable.dice == nil and resumable.board.pts[5] == 2)
continueGame()
assert(who == 2 and phase == "roll" and turns == 1 and board.pts[5] == 2 and not humansTurn(), "a game kept between two turns comes back to the next one")

newGame()
assert(resumable == nil and data.get(GAME_KEY) == nil and turns == 0 and gamesPlayed(book, 2) == 0, "starting another gives the first one up, and does not count it")
print("backgammon play ok")
