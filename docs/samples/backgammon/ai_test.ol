## The computer's play at backgammon (docs/samples/backgammon/ai.ol): what a position is worth to each side, the plays it makes in
## positions where the right one is known, that every level plays a turn the rules allow and leaves the board as it found it, that the
## levels are told apart by how they play, and that the search can run in slices.

import "ai.ol"
import "backgammon_testlib.ol"

const EASY = LEVELS[1]
const MEDIUM = LEVELS[2]
const HARD = LEVELS[3]
const RANDOM = {name: "Random", noise: 100000.0, plies: 1, top: 0}     ## so much noise that the position counts for nothing
const BEST = {name: "Best", noise: 0.0, plies: 1, top: 0}               ## the search of Medium, and of Easy, with no noise to it

func turnText(turn)
    if turn == nil then
        return "pass"
    end
    return turn.map(func(m) return "{m.from}/{m.to}" end).sort().join(" ")
end

func play(b, p, turn)
    for m in turn do
        applyMove(b, p, m)
    end
end

## ── What a position is worth ─────────────────────────────────────────────────────────────────────────────────────────────
var rng = Random(5)
assert(evaluate(newBoard(), 1, 1) == 0 and evaluate(newBoard(), 2, 1) == 0, "the start favours nobody")
for i = 1, 60 do
    var b = randomBoard(rng, i % 3 == 0 and "home" or "mixed")
    for p = 1, 2 do
        assert(math.abs(evaluate(b, p, 1) + evaluate(b, 3 - p, 1)) < 0.000001, "position {i}: what is good for one is as bad for the other")
    end
end
var b = boardOf([[8, 1]], [0, 0], [15, 3])
assert(evaluate(b, 1, 2) == WIN and evaluate(b, 2, 2) == -WIN, "a game won is worth WIN")
b = boardOf([[20, 3]], [0, 0], [15, 0])
assert(evaluate(b, 1, 2) == 2 * WIN, "and a gammon twice that")
var race = boardOf([[1, 2], [2, 1], [20, -3]], [0, 0], [12, 0])
assert(not inContact(race) and inContact(newBoard()) and inContact(boardOf([[5, 1]], [0, 1])), "contact: until they have passed each other")
assert(evaluate(race, 1, 2) == pipCount(race, 2) - pipCount(race, 1) + OFF_WEIGHT * 12, "in a race only the pips and the checkers borne off count")

## A blot that can be hit costs, and one that cannot be reached does not; the player to move has a turn to put it right.
var reachable = boardOf([[10, 1], [1, -3]])
var unreachable = boardOf([[10, 1], [20, -3]])
assert(structure(unreachable, 1, 2) == 0, "the other side's checkers are past it")
assert(structure(reachable, 1, 2) < -1, "a blot with checkers behind it costs")
assert(math.abs(structure(reachable, 1, 1) - EXPOSED_TO_MOVE * structure(reachable, 1, 2)) < 0.000001, "and less when its owner is the one to move")

## ── The plays it knows ───────────────────────────────────────────────────────────────────────────────────────────────────
nodes = 0
var openings = [
    [3, 1, "6/5 8/5"], [4, 2, "6/4 8/4"], [5, 3, "6/3 8/3"], [6, 1, "13/7 8/7"], [6, 5, "18/13 24/18"], [5, 1, "13/8 6/5"]
]
for o in openings do
    var turn = chooseTurn(newBoard(), 1, turnDice(o[1], o[2]), BEST, rng)
    assert(turnText(turn) == o[3], "the opening {o[1]}-{o[2]} is played {o[3]}, not {turnText(turn)}")
end

## A hit that makes a point on the blot.
b = boardOf([[10, 1], [9, 1], [13, 4], [6, 4], [8, 3], [24, 2], [7, -1], [1, -2], [12, -5], [17, -3], [19, -3]])
var turn = chooseTurn(b, 1, [3, 2], BEST, rng)
play(b, 1, turn)
assert(b.bar[2] == 1 and b.pts[7] == 2, "10/7 and 9/7 hit the blot and make the point: {turnText(turn)}")

## Bearing off as many as the dice allow.
b = boardOf([[1, 3], [2, 3], [3, 3], [4, 2], [5, 2], [6, 2], [20, -1]])
turn = chooseTurn(b, 1, [6, 5], BEST, rng)
play(b, 1, turn)
assert(b.off[1] == 2, "two checkers borne off by a 6 and a 5: {turnText(turn)}")

## Nothing to play.
var shut = boardOf([[19, -2], [20, -2], [21, -2], [22, -2], [23, -2], [24, -2]], [1, 0])
for level in LEVELS do
    assert(chooseTurn(shut, 1, [3, 5], level, rng) == nil, "{level.name}: a turn that cannot be played is nil")
end

## ── Every level plays a legal turn, and leaves the board alone ───────────────────────────────────────────────────────────
func finalKey(b, p, turn)
    var c = copyBoard(b)
    play(c, p, turn)
    return boardKey(c)
end

for level in [EASY, MEDIUM, RANDOM, HARD] do
    var positions = 40
    if level == HARD then
        positions = 4
    end
    for i = 1, positions do
        b = randomBoard(rng, i % 3 == 0 and "home" or "mixed")
        var p = rng.randInt(1, 2)
        var dice = turnDice(rng.randInt(1, 6), rng.randInt(1, 6))
        var before = boardKey(b)
        var chosen = chooseTurn(b, p, dice, level, rng)
        assert(boardKey(b) == before, "{level.name}: the board is as it was")
        var legal = legalTurns(b, p, dice)
        if #legal == 0 then
            assert(chosen == nil, "{level.name}: position {i}: nothing to play")
        else
            var keys = legal.map(func(t) return finalKey(b, p, t) end)
            assert(chosen <> nil and keys.has(finalKey(b, p, chosen)), "{level.name}: position {i}: a turn the rules allow")
        end
    end
end

## ── The levels differ ────────────────────────────────────────────────────────────────────────────────────────────────────
## A game between two levels, the first to move chosen at random; the player that won, 1 for the first level.
func game(levelA, levelB, rng)
    var b = newBoard()
    var p = rng.randInt(1, 2)
    var levels = [levelA, levelB]
    var turns = 0
    while not isOver(b) and turns < 1500 do
        var turn = chooseTurn(b, p, turnDice(rng.randInt(1, 6), rng.randInt(1, 6)), levels[p], rng)
        if turn <> nil then
            play(b, p, turn)
        end
        p = 3 - p
        turns += 1
    end
    assert(isOver(b))
    return winner(b)
end

## How many of `n` games the first level wins.
func wins(levelA, levelB, n, seed)
    var r = Random(seed)
    var won = 0
    for g = 1, n do
        if game(levelA, levelB, r) == 1 then
            won += 1
        end
    end
    return won
end

var vsRandom = wins(BEST, RANDOM, 40, 1)
assert(vsRandom >= 34, "the search beats a player that plays at random: {vsRandom} of 40")
var easyVsRandom = wins(EASY, RANDOM, 40, 2)
assert(easyVsRandom >= 22, "Easy still beats it: {easyVsRandom} of 40")
var easyVsMedium = wins(EASY, MEDIUM, 40, 3)
assert(easyVsMedium <= 12, "but not Medium: {easyVsMedium} of 40")
var mediumVsBest = wins(MEDIUM, BEST, 40, 4)
assert(mediumVsBest <= 24, "and Medium does not beat the search it adds noise to: {mediumVsBest} of 40")

## ── It thinks in slices ──────────────────────────────────────────────────────────────────────────────────────────────────
b = newBoard()
var thinker = startThinking(b, 1, turnDice(3, 1), HARD, Random(9))
var slices = 0
var answer = nil
while coroutine.status(thinker) <> "dead" do
    answer = thinkFor(thinker, 0.0)
    slices += 1
end
assert(slices > 5, "a search of the best turns, with the other side's replies, is many slices: {slices}")
assert(turnText(answer) == turnText(chooseTurn(newBoard(), 1, turnDice(3, 1), HARD, Random(9))), "and gives the answer the same search gives")
assert(boardKey(b) == boardKey(newBoard()), "on a copy of the board")
print("backgammon ai ok")
