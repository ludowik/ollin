## The computer's play: it looks at every way of playing a roll (board.ol), and picks the one whose position is worth the most.
##
## A position is worth the race, what each side has built, and what each side leaves open to a hit, all counted for the two sides and
## subtracted, so that what is good for one is as bad for the other. The levels differ in how well they see: Easy and Medium add noise to
## what they see (a lot, and a little), and Hard plays the best position it can reach and also tries each of its best few against every
## roll the other side can throw, expecting the other side's best reply.
##
## A search is plain loops, written as they read. Run inside a coroutine, it gives the screen back every SLICE positions with a bare
## `yield`, so that "thinking" costs a few milliseconds a frame; run outside one (the tests), it simply goes on.

import "board.ol"
import "../lib/gamekit.ol"

const SLICE = 40                ## positions between two yields: a few milliseconds, even where the machine is slow
const WIN = 10000               ## a game won; a gammon and a backgammon are worth two and three times as much
const PIP_WEIGHT = 1.0          ## what a pip of the race is worth
const BAR_COST = 6              ## what a checker on the bar costs on top of its pips: it has to enter, and nothing else can move
const OFF_WEIGHT = 4            ## what a checker borne off is worth on top of its pips: a roll bears off about two for eight pips
const EXPOSED_TO_MOVE = 0.4     ## how much of a blot's cost counts when its owner is the one to move: there is a turn to put it right
const BLOT_BASE = 10            ## what a blot loses when it is hit, on top of the pips it was worth (the checker goes back to the bar)

## The levels. `noise` is added to what a position is worth, at random, so that the best one is not always the one played; `plies` is
## how far it looks (1: the position after the turn, 2: and the other side's reply to each roll), `top` how many of the best turns
## are looked at that far. Measured over 100 games a side, as a share of the games the first one wins: Medium beats Easy 85 times, and
## wins 38 against the same search with no noise; that search beats a player at random in 39 games of 40, and the 2-ply search
## wins 64 of 120 against it. The levels are told apart by their noise, much more than by the second ply.
const LEVELS = [
    {name: "Easy",   noise: 300.0, plies: 1, top: 0},
    {name: "Medium", noise: 40.0, plies: 1, top: 0},
    {name: "Hard",   noise: 0.0,  plies: 2, top: 5}
]

## The rolls, each with the number of ways to throw it, out of 36.
func makeRolls()
    var rolls = []
    for d1 = 1, 6 do
        for d2 = d1, 6 do
            rolls.push({dice: turnDice(d1, d2), ways: d1 == d2 and 1 or 2})
        end
    end
    return rolls
end

const ROLLS = makeRolls()

## How many of the 36 rolls hit a checker that is `d` pips in front of one of the other side's, counting the dice together and singly.
const SHOTS = [11, 12, 14, 15, 15, 17, 6, 6, 5, 3, 2, 3, 0, 0, 1, 1, 0, 1, 0, 1, 0, 0, 0, 1]

## What a point of two checkers or more is worth, by how far it is from the player's own home (its relative number).
func makePointValue()
    var v = []
    for r = 1, POINTS do
        if r <= 6 then
            v.push(5)
        elseif r == 7 then
            v.push(6)
        elseif r <= 12 then
            v.push(4)
        elseif r <= 18 then
            v.push(2)
        else
            v.push(3)           ## in the other side's home board: a point there is a place to come back to
        end
    end
    return v
end

const POINT_VALUE = makePointValue()

## What a checker costs by sitting on the first three points of its home board while the other side can still come at it: it is
## out of play, and it will be borne off all the same.
const DEEP_COST = [3.0, 3.0, 1.5]

global nodes = 0                ## how many positions the last search looked at

## Whether the two sides can still meet: a checker of the player that moves down is above one of the other side's, bar included.
func inContact(b)
    var highest = 0
    if b.bar[1] > 0 then
        highest = POINTS + 1
    end
    var lowest = POINTS + 1
    if b.bar[2] > 0 then
        lowest = 0
    end
    for a = 1, POINTS do
        var n = b.pts[a]
        if n > 0 and a > highest then
            highest = a
        elseif n < 0 and a < lowest then
            lowest = a
        end
    end
    return highest > lowest
end

## What player p has built, minus what it leaves open: the points it holds, a wall of them, the checkers on the bar, and the
## chance that each blot is hit by the other side. `toMove` is the player whose turn it is.
func structure(b, p, toMove)
    var s = SIGN[p]
    var other = 3 - p
    var o = SIGN[other]
    var pts = b.pts
    var score = -BAR_COST * b.bar[p]
    var run = 0
    var best = 0
    var blots = []
    for r = 1, POINTS do
        var n = pts[rel(p, r)] * s
        if r <= 3 and n > 0 then
            score -= DEEP_COST[r] * n
        end
        if n >= 2 then
            score += POINT_VALUE[r]
            if n > 5 then
                score -= n - 5
            end
            if r >= 2 and r <= 12 then
                run += 1
                best = math.max(best, run)
            else
                run = 0
            end
        else
            run = 0
            if n == 1 then
                blots.push(r)
            end
        end
    end
    if best >= 3 then
        score += 1.2 * best * best
    end
    if #blots > 0 then
        var behind = []                         ## where the other side's checkers are, counted as it counts them
        if b.bar[other] > 0 then
            behind.push(POINTS + 1)
        end
        for r = POINTS, 1, -1 do
            if pts[rel(other, r)] * o > 0 then
                behind.push(r)
            end
        end
        var exposed = 1.0
        if toMove == p then
            exposed = EXPOSED_TO_MOVE
        end
        for r in blots do
            var there = POINTS + 1 - r          ## the blot, as the other side counts it
            var hit = 0.0
            for from in behind do
                var d = from - there
                if d >= 1 and d <= POINTS then
                    hit += SHOTS[d] / 36
                end
            end
            score -= exposed * math.min(hit, 1.0) * (BLOT_BASE + POINTS + 1 - r)
        end
    end
    return score
end

## What a position is worth to player p when `toMove` is to play: positive when it is ahead. A game that is over is worth a lot,
## more for a gammon.
func evaluate(b, p, toMove)
    nodes += 1
    if nodes % SLICE == 0 then
        checkpoint()
    end
    var w = winner(b)
    if w > 0 then
        var v = WIN * gameValue(b, w)
        if w == p then
            return v
        end
        return -v
    end
    var score = PIP_WEIGHT * (pipCount(b, 3 - p) - pipCount(b, p)) + OFF_WEIGHT * (b.off[p] - b.off[3 - p])
    if inContact(b) then
        score += structure(b, p, toMove) - structure(b, 3 - p, toMove)
    end
    return score
end

## Plays a turn on the board, and gives the hits to take it back with.
func playTurn(b, p, turn)
    var hits = []
    for m in turn do
        hits.push(applyMove(b, p, m))
    end
    return hits
end

func takeBack(b, p, turn, hits)
    for i = #turn, 1, -1 do
        undoMove(b, p, turn[i], hits[i])
    end
end

## What the position after `mover` played `turn` is worth to `viewer`, the board being left as it was.
func valueAfter(b, mover, turn, viewer)
    var hits = playTurn(b, mover, turn)
    var v = evaluate(b, viewer, 3 - mover)
    takeBack(b, mover, turn, hits)
    return v
end

## What the position is worth to player p once the other side has replied to each roll with the turn that suits it best, the rolls
## weighted by how often they are thrown.
func valueWithReply(b, p)
    var other = 3 - p
    var total = 0.0
    for roll in ROLLS do
        var replies = legalTurns(b, other, roll.dice)
        var worst = nil
        if #replies == 0 then
            worst = evaluate(b, p, p)
        else
            for turn in replies do
                var v = valueAfter(b, other, turn, p)
                if worst == nil or v < worst then
                    worst = v
                end
            end
        end
        total += worst * roll.ways
    end
    return total / 36
end

## The turn the computer plays at a level, among those a roll allows: nil when none can be played. `b` is changed while it thinks
## and put back before it answers.
func chooseTurn(b, p, dice, level, rng)
    nodes = 0
    var turns = legalTurns(b, p, dice)
    if #turns == 0 then
        return nil
    elseif #turns == 1 then
        return turns[1]
    end
    var ranked = []
    for turn in turns do
        var v = valueAfter(b, p, turn, p)
        if level.noise > 0 then
            v += rng.rand() * level.noise
        end
        ranked.push({turn: turn, value: v})
    end
    ranked.sort(func(x, y) return x.value > y.value end)
    if level.plies < 2 then
        return ranked[1].turn
    end
    var best = nil
    var bestValue = nil
    for i = 1, math.min(level.top, #ranked) do
        var hits = playTurn(b, p, ranked[i].turn)
        var v = valueWithReply(b, p)
        takeBack(b, p, ranked[i].turn, hits)
        if bestValue == nil or v > bestValue then
            bestValue = v
            best = ranked[i].turn
        end
    end
    return best
end

## A coroutine that works the turn out on a COPY of the board, so that the game goes on being drawn, and read, meanwhile. Its end is the
## answer: a list of moves, or nil when nothing can be played.
func startThinking(b, p, dice, level, rng)
    var copy = copyBoard(b)
    return coroutine.create(func()
        return chooseTurn(copy, p, dice, level, rng)
    end)
end
