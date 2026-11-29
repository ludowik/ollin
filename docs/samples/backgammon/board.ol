## The rules of backgammon, with no game, no screen and no drawing: the board, the moves a die allows, and the turns a roll allows.
##
## Player 1 (White) moves from point 24 down to point 1 and bears off past it; player 2 (Black) moves from point 1 up to point 24 and
## bears off past it. A point is counted from the player's own side as its RELATIVE number, 1 to 24 from the home board outwards, so that
## every rule is written once for a player that moves down: the relative number of absolute point a is a for player 1 and 25 - a for
## player 2, and the same formula turns it back. `pts[a]` holds the checkers of absolute point a, positive for player 1 and negative for
## player 2; `bar` and `off` hold what is on the bar and what has been borne off, a count for each player.
##
## A move is {from, to}: `from` is a point or BAR, `to` a point or OFF. A turn must use as many of the dice as it can (and the larger one
## when only one can be used); `nextMoves` gives the moves that keep to that, and `legalTurns` all the ways of playing a roll. The gamekit
## library is imported for `checkpoint` alone: the search gives the screen back there when it runs in a coroutine.

import "../lib/gamekit.ol"

const POINTS = 24
const CHECKERS = 15
const BAR = 0
const OFF = 25
const SIGN = [1, -1]            ## the sign of a player's checkers on the board

func newBoard()
    var pts = [0].repeat(POINTS)
    pts[24] = 2
    pts[13] = 5
    pts[8] = 3
    pts[6] = 5
    pts[1] = -2
    pts[12] = -5
    pts[17] = -3
    pts[19] = -5
    return {pts: pts, bar: [0, 0], off: [0, 0]}
end

func copyBoard(b)
    return {pts: b.pts.copy(), bar: b.bar.copy(), off: b.off.copy()}
end

## An absolute point as the player counts it, and the other way round: the same formula.
func rel(p, a)
    if p == 1 then
        return a
    end
    return POINTS + 1 - a
end

## How many checkers a player has on the board, bar and borne off ones apart.
func onBoard(b, p)
    var s = SIGN[p]
    var n = 0
    for c in b.pts do
        if c * s > 0 then
            n += c * s
        end
    end
    return n
end

## Whether the position keeps its checkers: fifteen each, wherever they are.
func countsRight(b)
    return onBoard(b, 1) + b.bar[1] + b.off[1] == CHECKERS and onBoard(b, 2) + b.bar[2] + b.off[2] == CHECKERS
end

## How far a player has to go before the last checker is borne off.
func pipCount(b, p)
    var s = SIGN[p]
    var total = b.bar[p] * (POINTS + 1)
    for a = 1, POINTS do
        var n = b.pts[a] * s
        if n > 0 then
            total += n * rel(p, a)
        end
    end
    return total
end

## The moves of one die for a player (what they are without the rest of the roll): from the bar when there are checkers on it, and
## otherwise from every point the player holds, to a point that the other side does not hold with two checkers or more, or off when all
## the player's checkers are home and the die is the distance to go, or more with no checker further back.
## Whether a die has a move at all: what singleMoves finds, without making the list.
func hasMove(b, p, d)
    var pts = b.pts
    var s = SIGN[p]
    if b.bar[p] > 0 then
        return pts[rel(p, POINTS + 1 - d)] * s >= -1
    end
    var base = 0
    var dir = 1
    if p == 2 then
        base = POINTS + 1
        dir = -1
    end
    var highest = 0
    for r = POINTS, 1, -1 do
        if pts[base + dir * r] * s > 0 then
            highest = r
            break
        end
    end
    for r = highest, 1, -1 do
        if pts[base + dir * r] * s > 0 then
            var t = r - d
            if t >= 1 then
                if pts[base + dir * t] * s >= -1 then
                    return true
                end
            elseif highest <= 6 and (t == 0 or r == highest) then
                return true
            end
        end
    end
    return false
end

func singleMoves(b, p, d)
    var moves = []
    var pts = b.pts
    var s = SIGN[p]
    if b.bar[p] > 0 then
        var to = rel(p, POINTS + 1 - d)
        if pts[to] * s >= -1 then
            moves.push({from: BAR, to: to})
        end
        return moves
    end
    var base = 0
    var dir = 1
    if p == 2 then
        base = POINTS + 1
        dir = -1
    end
    var highest = 0
    for r = POINTS, 1, -1 do
        if pts[base + dir * r] * s > 0 then
            highest = r
            break
        end
    end
    for r = highest, 1, -1 do
        var from = base + dir * r
        if pts[from] * s > 0 then
            var t = r - d
            if t >= 1 then
                var to = base + dir * t
                if pts[to] * s >= -1 then
                    moves.push({from: from, to: to})
                end
            elseif highest <= 6 and (t == 0 or r == highest) then
                moves.push({from: from, to: OFF})
            end
        end
    end
    return moves
end

## Plays a move for player p, which must be one `singleMoves` gave; whether it hit a checker, which then went to the bar.
func applyMove(b, p, m)
    var s = SIGN[p]
    var pts = b.pts
    if m.from == BAR then
        b.bar[p] -= 1
    else
        pts[m.from] -= s
    end
    var hit = false
    if m.to == OFF then
        b.off[p] += 1
    else
        if pts[m.to] * s == -1 then
            pts[m.to] = 0
            b.bar[3 - p] += 1
            hit = true
        end
        pts[m.to] += s
    end
    return hit
end

## Takes back the move just played, `hit` being what applyMove said.
func undoMove(b, p, m, hit)
    var s = SIGN[p]
    var pts = b.pts
    if m.to == OFF then
        b.off[p] -= 1
    else
        pts[m.to] -= s
        if hit then
            pts[m.to] = -s
            b.bar[3 - p] -= 1
        end
    end
    if m.from == BAR then
        b.bar[p] += 1
    else
        pts[m.from] += s
    end
end

## The position as a text, for a search to know that it has been here: two different ways of playing a roll often end in the same one.
func boardKey(b)
    return "{b.pts.join(",")}|{b.bar[1]},{b.bar[2]}|{b.off[1]},{b.off[2]}"
end

func without(dice, i)
    var rest = dice.copy()
    rest.delete(i)
    return rest
end

## The most of `dice` (an array) that can be played one after the other from here. `memo` is a map kept for one roll.
func playable(b, p, dice, memo)
    var n = #dice
    if n == 0 then
        return 0
    end
    if n == 1 then
        if hasMove(b, p, dice[1]) then
            return 1
        end
        return 0
    end
    var key = "{boardKey(b)}/{dice.join("")}"
    var known = memo[key]
    if known <> nil then
        return known
    end
    var best = 0
    var tried = []
    for i, d in dice do
        if best == n then
            break
        end
        if tried.has(d) then
            continue
        end
        tried.push(d)
        var rest = without(dice, i)
        for m in singleMoves(b, p, d) do
            var hit = applyMove(b, p, m)
            var played = 1 + playable(b, p, rest, memo)
            undoMove(b, p, m, hit)
            if played > best then
                best = played
            end
            if best == n then
                break
            end
        end
    end
    memo[key] = best
    return best
end

## The most dice a roll lets the player play, from the position as it is.
func diceToPlay(b, p, dice)
    return playable(b, p, dice, {})
end

## The moves that can be played now, in a turn that has `dice` left to play and must play `needed` of them: a move is one that can
## still be followed by the rest of them. When only one die can be played of two that differ, it is the larger one if it can be.
## Every move comes with the die it uses.
func nextMoves(b, p, dice, needed, memo = nil)
    if memo == nil then
        memo = {}
    end
    var moves = []
    if #dice == 1 then
        for m in singleMoves(b, p, dice[1]) do
            m.die = dice[1]
            moves.push(m)
        end
        return moves
    end
    var tried = []
    for i, d in dice do
        if tried.has(d) then
            continue
        end
        tried.push(d)
        var rest = without(dice, i)
        for m in singleMoves(b, p, d) do
            var hit = applyMove(b, p, m)
            var ok = playable(b, p, rest, memo) == needed - 1
            undoMove(b, p, m, hit)
            if ok then
                m.die = d
                moves.push(m)
            end
        end
    end
    if needed == 1 and #dice == 2 and dice[1] <> dice[2] then
        var larger = math.max(dice[1], dice[2])
        var kept = moves.filter(func(m) return m.die == larger end)
        if #kept > 0 then
            return kept
        end
    end
    return moves
end

## The dice of a roll as the turn plays them: the two, or four of the same for a double.
func turnDice(d1, d2)
    if d1 == d2 then
        return [d1, d1, d1, d1]
    end
    return [d1, d2]
end

## Every way of playing a roll, each a list of moves, with the ways that end in the same position counted once: `[]` when the
## player cannot move at all. The board is left as it was.
func legalTurns(b, p, dice)
    var memo = {}
    var turns = []
    var finals = {}
    var seen = {}
    var path = []
    var total = playable(b, p, dice, memo)
    func walk(left, needed)
        checkpoint()                    ## a search that runs in a coroutine gives the screen back here: a double has hundreds of turns
        if needed == 0 then
            var key = boardKey(b)
            if finals[key] == nil then
                finals[key] = true
                turns.push(path.copy())
            end
            return
        end
        var state = "{boardKey(b)}/{left.join("")}"
        if seen[state] <> nil then
            return
        end
        seen[state] = true
        for m in nextMoves(b, p, left, needed, memo) do
            var rest = left.copy()
            rest.remove(m.die)
            var hit = applyMove(b, p, m)
            path.push(m)
            walk(rest, needed - 1)
            path.pop()
            undoMove(b, p, m, hit)
        end
    end
    if total > 0 then
        walk(dice, total)
    end
    return turns
end

## The player who has borne all fifteen checkers off, 0 while nobody has.
func winner(b)
    if b.off[1] == CHECKERS then
        return 1
    elseif b.off[2] == CHECKERS then
        return 2
    end
    return 0
end

func isOver(b)
    return winner(b) > 0
end

## Who holds point a (1 or 2, 0 for nobody) and how many checkers they have there.
func ownerAt(b, a)
    if b.pts[a] > 0 then
        return 1
    elseif b.pts[a] < 0 then
        return 2
    end
    return 0
end

func countAt(b, a)
    return math.abs(b.pts[a])
end

## Plays a list of moves for player p, and gives the hits to take them back with.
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

## What a won game is worth: 1, 2 for a gammon (the loser has borne nothing off) and 3 for a backgammon (and still has a checker on the
## bar or in the winner's home board).
func gameValue(b, w)
    var loser = 3 - w
    if b.off[loser] > 0 then
        return 1
    end
    if b.bar[loser] > 0 then
        return 3
    end
    var s = SIGN[loser]
    for r = 1, 6 do
        if b.pts[rel(w, r)] * s > 0 then
            return 3
        end
    end
    return 2
end
