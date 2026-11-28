## The rules of backgammon (docs/samples/backgammon/board.ol): the start, what a die allows, hitting, the bar, bearing off, the rule of
## the most dice, the end of a game and what it is worth — and the turns a roll allows against a plain enumeration, on random positions.

import "board.ol"
import "backgammon_testlib.ol"

## The moves as a text, in the order of their points: "08>05" for point 8 to point 5, with BAR as 00 and OFF as 25.
func movesText(moves)
    return moves.map(func(m) return "{m.from:02d}>{m.to:02d}" end).sort().join(" ")
end

func keysOf(map)
    return map.keys().sort().join(";")
end

## ── The start ────────────────────────────────────────────────────────────────────────────────────────────────────────────
var b = newBoard()
assert(countsRight(b) and onBoard(b, 1) == 15 and onBoard(b, 2) == 15)
assert(pipCount(b, 1) == 167 and pipCount(b, 2) == 167, "167 pips each")
assert(b.pts[24] == 2 and b.pts[13] == 5 and b.pts[8] == 3 and b.pts[6] == 5, "player 1's side")
assert(b.pts[1] == -2 and b.pts[12] == -5 and b.pts[17] == -3 and b.pts[19] == -5, "and player 2's, the same seen from the other end")
for a = 1, POINTS do
    assert(rel(2, rel(2, a)) == a and rel(1, a) == a)
end
assert(rel(2, 1) == 24 and rel(2, 19) == 6)
var c = copyBoard(b)
c.pts[24] = 0
assert(b.pts[24] == 2, "a copy is its own")
assert(not countsRight(boardOf([[5, 3]])) and not countsRight(boardOf([], [0, 0], [15, 14])), "a position that lost a checker is not right")

## ── What a die allows ────────────────────────────────────────────────────────────────────────────────────────────────────
assert(movesText(singleMoves(b, 1, 3)) == "06>03 08>05 13>10 24>21", "four ways to play a 3")
assert(movesText(singleMoves(b, 1, 5)) == "08>03 13>08", "a 5: 24>19 and 6>1 are on points the other side holds")
assert(movesText(singleMoves(b, 2, 3)) == "01>04 12>15 17>20 19>22", "the other player, going the other way")
assert(movesText(singleMoves(b, 1, 6)) == "08>02 13>07 24>18", "a 6: 18 is empty")

## ── Hitting ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
b = boardOf([[10, 2], [7, -1], [4, -2], [9, 1]])
var before = boardKey(b)
assert(movesText(singleMoves(b, 1, 3)) == "09>06 10>07", "a blot is landed on")
assert(movesText(singleMoves(b, 1, 5)) == "10>05", "and a point of two is not: 9>4 is shut")
assert(movesText(singleMoves(b, 1, 6)) == "09>03", "10>4 too")
var m = {from: 10, to: 7}
var hit = applyMove(b, 1, m)
assert(hit and b.pts[7] == 1 and b.pts[10] == 1 and b.bar[2] == 1, "the blot goes to the bar")
undoMove(b, 1, m, hit)
assert(boardKey(b) == before, "and comes back when the move is taken back")
m = {from: 9, to: 6}
hit = applyMove(b, 1, m)
assert(not hit and b.bar[2] == 0 and b.pts[6] == 1)
undoMove(b, 1, m, hit)
assert(boardKey(b) == before)

## ── The bar ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
b = boardOf([[20, 3], [19, -1], [21, -2], [5, 1]], [1, 0])
assert(movesText(singleMoves(b, 1, 6)) == "00>19", "a checker on the bar enters on 25 minus the die, on a blot too, and nothing else may move")
assert(movesText(singleMoves(b, 1, 5)) == "00>20", "on a point of its own")
assert(movesText(singleMoves(b, 1, 4)) == "", "but not on a point of two of the other side")
m = {from: BAR, to: 19}
hit = applyMove(b, 1, m)
assert(hit and b.bar[1] == 0 and b.bar[2] == 1 and b.pts[19] == 1)
undoMove(b, 1, m, hit)
assert(b.bar[1] == 1 and b.bar[2] == 0 and b.pts[19] == -1)
b = boardOf([[1, 1], [2, 2], [3, 3], [10, 1]], [0, 2])
assert(movesText(singleMoves(b, 2, 2)) == "" and movesText(singleMoves(b, 2, 3)) == "", "player 2 enters on the die itself: 2 and 3 are shut")
assert(movesText(singleMoves(b, 2, 4)) == "00>04", "and on an empty point")
assert(movesText(singleMoves(b, 2, 1)) == "00>01", "and a blot of player 1's is hit")
var shut = boardOf([[19, -2], [20, -2], [21, -2], [22, -2], [23, -2], [24, -2]], [1, 0])
assert(legalTurns(shut, 1, turnDice(3, 5)).len() == 0 and diceToPlay(shut, 1, [3, 5]) == 0, "all six points shut: the turn is lost")

## ── Bearing off ──────────────────────────────────────────────────────────────────────────────────────────────────────────
b = boardOf([[1, 2], [3, 2], [6, 1]], [0, 0], [10, 0])
assert(movesText(singleMoves(b, 1, 6)) == "06>25", "the exact die bears off")
assert(movesText(singleMoves(b, 1, 3)) == "03>25 06>03", "an exact die bears off, and moves another checker")
assert(movesText(singleMoves(b, 1, 5)) == "06>01", "a smaller die than the distance: 3 is not borne off by a 5 while 6 is behind")
b = boardOf([[1, 2], [3, 2]], [0, 0], [11, 0])
assert(movesText(singleMoves(b, 1, 6)) == "03>25", "a die that is more than the furthest checker needs bears that one off, and only that one")
assert(movesText(singleMoves(b, 1, 4)) == "03>25", "…as a 4 does here")
assert(movesText(singleMoves(b, 1, 2)) == "03>01", "while a 2 only moves the 3: the 1 is not borne off by a larger die while the 3 is behind it")
assert(movesText(singleMoves(b, 1, 1)) == "01>25 03>02", "and a 1 is exact for the 1")
b = boardOf([[1, 2], [3, 2], [9, 1]], [0, 0], [10, 0])
assert(movesText(singleMoves(b, 1, 3)) == "09>06", "with a checker outside the home board nothing is borne off, not even by an exact die")
assert(movesText(singleMoves(b, 1, 1)) == "03>02 09>08", "so a 1 moves the 3 and the 9, and not the 1")

## ── The most dice ────────────────────────────────────────────────────────────────────────────────────────────────────────
## Neither die can follow the other, so only one is played, and it is the larger one if it can be.
b = boardOf([[8, 1], [20, 1], [18, -2], [14, -2]])
assert(diceToPlay(b, 1, [6, 2]) == 1)
assert(movesText(nextMoves(b, 1, [6, 2], 1)) == "08>02", "the larger die")
b.pts[2] = -2
assert(movesText(nextMoves(b, 1, [6, 2], 1)) == "08>06", "the smaller one when the larger cannot be played at all")

## Both can be played in one order only: the other order's first move is not offered.
b = boardOf([[8, 1], [5, -2]])
assert(diceToPlay(b, 1, [3, 2]) == 2 and movesText(nextMoves(b, 1, [3, 2], 2)) == "08>06", "only the 2 first, the 3 being shut")
b = boardOf([[8, 1], [3, -2]])
assert(diceToPlay(b, 1, [3, 2]) == 1 and movesText(nextMoves(b, 1, [3, 2], 1)) == "08>05", "one die when the second leads nowhere: the larger")

## A first move that is legal but leaves the other die with nowhere to go is not offered when another first move plays both.
b = boardOf([[8, 1], [20, 1], [3, -2], [18, -2]])
assert(diceToPlay(b, 1, [3, 2]) == 2)
assert(movesText(nextMoves(b, 1, [3, 2], 2)) == "08>06 20>17", "08>05 is a dead end: neither 5>3 nor 20>18 can follow it")
var turnsOfBoth = legalTurns(b, 1, [3, 2])
assert(turnsOfBoth.len() == 2 and turnsOfBoth.reduce(func(all, t) return all and #t == 2 end, true), "and the turns are the two that play both")

## A double is four moves, as many as can be played.
b = newBoard()
assert(diceToPlay(b, 1, turnDice(6, 6)) == 4 and turnDice(2, 2).len() == 4 and turnDice(2, 3).len() == 2)
assert(legalTurns(b, 1, turnDice(6, 6)).len() == 11, "6-6 at the start: 24>18 twice or not, 13>7 and 8>2 for the rest")
b = boardOf([[12, 1], [2, -2]])
assert(diceToPlay(b, 1, turnDice(5, 5)) == 1, "12>7 and then 7>2 is shut")
var turn = legalTurns(b, 1, turnDice(5, 5))
assert(turn.len() == 1 and turn[1].len() == 1 and turn[1][1].die == 5)

## ── The end of a game ────────────────────────────────────────────────────────────────────────────────────────────────────
b = boardOf([[8, 1]], [0, 0], [15, 3])
assert(isOver(b) and winner(b) == 1 and gameValue(b, 1) == 1, "the loser has borne checkers off: a single game")
b = boardOf([[8, 1]], [0, 0], [15, 1])
assert(gameValue(b, 1) == 1, "one checker borne off is enough")
b = boardOf([[20, 3]], [0, 0], [15, 0])
assert(gameValue(b, 1) == 2, "a gammon: none borne off, and none in the winner's home board")
b = boardOf([[3, -1], [20, -2]], [0, 0], [15, 0])
assert(gameValue(b, 1) == 3, "a backgammon: one in the winner's home board")
b = boardOf([[20, -2]], [0, 1], [15, 0])
assert(gameValue(b, 1) == 3, "or on the bar")
b = boardOf([[10, 4]], [0, 0], [0, 15])
assert(winner(b) == 2 and gameValue(b, 2) == 2, "player 2 wins the other way: player 1 is not in player 2's home board (19 to 24)")
b = boardOf([[22, 4]], [0, 0], [0, 15])
assert(gameValue(b, 2) == 3, "…and is, at 22")
assert(winner(newBoard()) == 0 and not isOver(newBoard()))

## ── The turns of a roll against a plain enumeration ──────────────────────────────────────────────────────────────────────
var rng = Random(11)

## The positions the turns of `list` end in, as a text.
func finalsOf(b, p, list)
    var keys = {}
    for t in list do
        var c = copyBoard(b)
        for m in t do
            applyMove(c, p, m)
        end
        keys[boardKey(c)] = true
    end
    return keysOf(keys)
end

var checked = 0
var withTurns = 0
for i = 1, 90 do
    var kind = "mixed"
    if i % 2 == 0 then
        kind = "home"
    end
    b = randomBoard(rng, kind)
    var p = rng.randInt(1, 2)
    var d1 = rng.randInt(1, 6)
    var d2 = rng.randInt(1, 6)
    if i % 9 == 0 then
        d2 = d1
    end
    var dice = turnDice(d1, d2)
    var before = boardKey(b)
    var mine = legalTurns(b, p, dice)
    var expected = refTurns(copyBoard(b), p, dice)
    assert(boardKey(b) == before, "the board is left as it was")
    assert(countsRight(b))
    var who = "position {i}, player {p}, dice {dice.join(",")}"
    assert(diceToPlay(b, p, dice) == expected.most, "{who}: {diceToPlay(b, p, dice)} dice against {expected.most}")
    if expected.most == 0 then
        assert(mine.len() == 0, "{who}: nothing can be played")
    else
        withTurns += 1
        assert(mine.reduce(func(all, t) return all and #t == expected.most end, true), "{who}: every turn plays {expected.most} dice")
        assert(finalsOf(b, p, mine) == keysOf(expected.finals), "{who}: the positions the turns end in")
        assert(mine.len() == finalsOf(b, p, mine).split(";").len(), "{who}: each position once")
        var firsts = {}
        for m in nextMoves(b, p, dice, expected.most) do
            firsts[moveText(m)] = true
        end
        assert(keysOf(firsts) == keysOf(expected.firsts), "{who}: the moves it may begin with")
    end
    checked += 1
end
assert(checked == 90 and withTurns > 60, "{withTurns} of the rolls could be played")

## ── Whole games, played at random ────────────────────────────────────────────────────────────────────────────────────────
var wins = [0, 0]
var gammons = 0
for g = 1, 12 do
    b = newBoard()
    var p = 1 + g % 2
    var turns = 0
    while not isOver(b) and turns < 1500 do
        var dice = turnDice(rng.randInt(1, 6), rng.randInt(1, 6))
        var list = legalTurns(b, p, dice)
        if #list > 0 then
            for m in list[rng.randInt(1, #list)] do
                applyMove(b, p, m)
            end
        end
        assert(countsRight(b), "game {g}, turn {turns}: the fifteen checkers are all there")
        p = 3 - p
        turns += 1
    end
    assert(isOver(b), "game {g} ended")
    wins[winner(b)] += 1
    if gameValue(b, winner(b)) > 1 then
        gammons += 1
    end
end
assert(wins[1] + wins[2] == 12 and wins[1] > 0 and wins[2] > 0, "both players win games: {wins[1]} and {wins[2]}")
print("backgammon board ok")
