## What the tests of backgammon share: positions written as lists of points, random positions, and a plain enumeration of the ways to play a
## roll, written from the rules in absolute points with nothing of the engine's search in it, to check legalTurns against.

import "board.ol"

## A position from `owned`: a list of [point, count] with the count negative for player 2 — and what is on the bar and borne off, as
## [player 1, player 2].
func boardOf(owned, bar = nil, off = nil)
    var b = newBoard()
    for a = 1, POINTS do
        b.pts[a] = 0
    end
    for entry in owned do
        b.pts[entry[1]] = entry[2]
    end
    b.bar = (bar or [0, 0]).copy()
    b.off = (off or [0, 0]).copy()
    return b
end

## Puts `n` checkers of player p on random points of `low` to `high` that the other player does not hold.
func scatter(b, rng, p, n, low, high)
    var s = SIGN[p]
    while n > 0 do
        var a = rng.randInt(low, high)
        if b.pts[a] * s >= 0 then
            b.pts[a] += s
            n -= 1
        end
    end
end

## A position that is not a game's, but that has its fifteen checkers each: `kind` is "mixed" (anywhere, some on the bar or borne off)
## or "home" (all of them home, some borne off, the position of a bear-off).
func randomBoard(rng, kind)
    var b = boardOf([])
    for p = 1, 2 do
        var off = 0
        var bar = 0
        if kind == "home" then
            off = rng.randInt(0, 9)
        elseif rng.rand() < 0.2 then
            bar = rng.randInt(1, 2)
        elseif rng.rand() < 0.2 then
            off = rng.randInt(1, 4)
        end
        b.off[p] = off
        b.bar[p] = bar
        var n = CHECKERS - off - bar
        if kind == "home" then
            if p == 1 then
                scatter(b, rng, p, n, 1, 6)
            else
                scatter(b, rng, p, n, 19, 24)
            end
        else
            scatter(b, rng, p, n, 1, POINTS)
        end
    end
    return b
end

## ── the reference ────────────────────────────────────────────────────────────────────────────────────────────────────────

## The moves of one die, from the absolute points.
func refMoves(b, p, d)
    var s = SIGN[p]
    var dir = -s
    var moves = []
    var enter = d
    if p == 1 then
        enter = POINTS + 1 - d
    end
    if b.bar[p] > 0 then
        if b.pts[enter] * s > -2 then
            moves.push({from: BAR, to: enter})
        end
        return moves
    end
    var home = true
    for a = 1, POINTS do
        var outside = a > 6
        if p == 2 then
            outside = a < 19
        end
        if b.pts[a] * s > 0 and outside then
            home = false
        end
    end
    for a = 1, POINTS do
        if b.pts[a] * s <= 0 then
            continue
        end
        var to = a + dir * d
        if to >= 1 and to <= POINTS then
            if b.pts[to] * s > -2 then
                moves.push({from: a, to: to})
            end
        elseif home then
            var exact = to == 0 or to == POINTS + 1
            var behind = false              ## a checker of the player's own that is further from home than this one
            for c = 1, POINTS do
                if b.pts[c] * s > 0 and ((p == 1 and c > a) or (p == 2 and c < a)) then
                    behind = true
                end
            end
            if exact or not behind then
                moves.push({from: a, to: OFF})
            end
        end
    end
    return moves
end

## Every sequence of moves of a roll that cannot be played further, as a list of [text of the sequence, text of the position].
func refSequences(b, p, dice, path, out)
    var any = false
    var tried = []
    for i, d in dice do
        if tried.has(d) then
            continue
        end
        tried.push(d)
        var rest = dice.copy()
        rest.delete(i)
        for m in refMoves(b, p, d) do
            any = true
            var hit = applyMove(b, p, m)
            path.push({from: m.from, to: m.to, die: d})
            refSequences(b, p, rest, path, out)
            path.pop()
            undoMove(b, p, m, hit)
        end
    end
    if not any then
        out.push({path: path.copy(), key: boardKey(b)})
    end
end

func moveText(m)
    return "{m.from}>{m.to}/{m.die}"
end

## What the rules say is allowed: the sequences that play the most dice (the larger die only, when one die of two that differ is all
## that can be played), as the set of positions they end in and the set of first moves they begin with.
func refTurns(b, p, dice)
    var all = []
    refSequences(b, p, dice, [], all)
    var most = 0
    for s in all do
        most = math.max(most, #s.path)
    end
    var kept = all.filter(func(s) return #s.path == most end)
    if most == 1 and #dice == 2 and dice[1] <> dice[2] then
        var larger = math.max(dice[1], dice[2])
        var big = kept.filter(func(s) return s.path[1].die == larger end)
        if #big > 0 then
            kept = big
        end
    end
    var finals = {}
    var firsts = {}
    for s in kept do
        finals[s.key] = true
        if most > 0 then
            firsts[moveText(s.path[1])] = true
        end
    end
    return {most: most, finals: finals, firsts: firsts}
end
