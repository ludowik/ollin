## What changes as a game runs: the screen, the position, whose turn it is and what they threw, the checkers in the air, the computer's
## thinking, and how a game ended.

import "board.ol"
import "ai.ol"
import "scores.ol"
import "layout.ol"
import "texts.ol"

const FLIGHT_TIME = 0.28        ## how long a checker takes to go from one point to another

global state = "title"      ## "title", "play" or "over"
global phase = "roll"       ## in a game: "roll" (waiting for the dice), "rolling" (they are in the air), "move" or "pass" (nothing can be played)
global mode = "computer"    ## "computer": a human against the computer, "two": two people at one screen, or "watch": the computer against itself
global board = newBoard()
global turnStart = newBoard()   ## the position as the turn began: what a game is kept as, the moves of a turn being given up when it is left
global who = 1              ## the player whose turn it is: 1 (White) moves first
global human = 1            ## in a game against the computer, the human's player
global levelIdx = 2         ## the level the title shows, and the game in progress is played at: an index into LEVELS
global rivalIdx = 2         ## the level of Black when the computer plays both sides, levelIdx being White's
global humanFirst = true    ## what the title says about who plays first
global dice = nil           ## what the turn threw, [d1, d2]
global left = []            ## the dice that are still to be played, four of one for a double
global needed = 0           ## how many of them must be played (the rules may let fewer than all be)
global done = []            ## the moves made in this turn, each {move, hit}, to take back
global legal = []           ## the moves that can be made now (see nextMoves)
global selected = nil       ## the point (or BAR) of the checker the human has chosen
global flight = nil         ## the checker in the air: {move, t}, for the player whose turn it is
global phaseTime = 0.0      ## how long the game has been in its phase: the dice in the air, the wait for the computer's next step, the only move waiting to be made
global chainNext = nil      ## the second move of two the human chained, made when the first has landed: {from, to, die}
global chainCache = {key: "", list: []}   ## the chained moves of the checker that is chosen, worked out again only when the position or the choice changes
global noAuto = false       ## a move was taken back: the human is in charge of the rest of the turn
global thinker = nil        ## the computer's search, a coroutine
global thinkTime = 0.0
global thought = nil        ## the turn the search has found, kept until the computer has been seen to think for a moment
global plan = nil           ## the turn the computer chose: a list of moves, played one after the other
global outcome = nil        ## how the game ended: {winner, value, result ("win" or "loss" for the human, or White's win or loss otherwise)}
global turns = 0            ## how many turns have been played
global rng = Random()
global resumable = nil      ## a game in progress that was kept, which the title can go on with
global viewH = VIEW_MIN     ## the height of the field: it follows the shape of the area
global playCache = {h: -1, lay: nil}                    ## what was laid out for a height, which is laid out again only when it changes
global titleCache = {h: -1, kept: false, watched: false, lay: nil}

## What a level is called in the language of the moment.
func levelLabel(i)
    return tr("levels")[LEVELS[i].name]
end

func levelName()
    return levelLabel(levelIdx)
end

## The row of the scores the game in progress counts in.
func scoreRow()
    if mode == "two" then
        return TWO_ROW
    end
    return levelIdx
end

## Whether the game has nobody but the computer.
func isWatched()
    return mode == "watch"
end

## Whether the left button, or the space key, begins another game.
func offersNewGame()
    return state == "over" or isWatched()
end

func isHuman(p)
    return mode == "two" or (mode == "computer" and p == human)
end

func humansTurn()
    return state == "play" and isHuman(who) and flight == nil and outcome == nil
end

func canRoll()
    return humansTurn() and phase == "roll"
end

## Whether the last move of the turn can be taken back now.
func canUndo()
    return humansTurn() and phase == "move" and #done > 0
end

## The result for the player whose scores the game counts in: the human's against the computer, White's otherwise.
func resultFor(winner)
    var mine = 1
    if mode == "computer" then
        mine = human
    end
    return if winner == mine then "win" else "loss"
end

func isThinking()
    return thinker <> nil
end

## Whether the human can move a checker now.
func canMove()
    return humansTurn() and phase == "move"
end

## Who plays first is only asked in a game against the computer.
func canChooseFirst()
    return mode == "computer"
end

## The destinations of the checker that is chosen.
func destinations()
    var list = []
    if selected == nil then
        return list
    end
    for m in legal do
        if m.from == selected and not list.has(m.to) then
            list.push(m.to)
        end
    end
    return list
end

## What the chosen checker can reach by playing two dice one after the other, where one die alone does not take it: a list of {to, first,
## second}, the two moves that take it there. When both orders get there, the one that hits is preferred, then the larger die first.
func chainTargets()
    if selected == nil or needed < 2 or #left < 2 then
        return []
    end
    var key = "{selected}|{left.join(",")}|{needed}|{boardKey(board)}"
    if chainCache.key == key then
        return chainCache.list
    end
    var singles = destinations()
    var best = {}
    for m1 in legal do
        if m1.from <> selected or m1.to == OFF then
            continue
        end
        var rest = without(left, left.indexOf(m1.die))
        var hit = applyMove(board, who, m1)
        var follow = nextMoves(board, who, rest, needed - 1)
        undoMove(board, who, m1, hit)
        var score = (if hit then 10 else 0) + m1.die
        for m2 in follow do
            if m2.from == m1.to and not singles.has(m2.to) and (best[m2.to] == nil or best[m2.to].score < score) then
                best[m2.to] = {to: m2.to, first: m1, second: m2, score: score}
            end
        end
    end
    var list = []
    for to, c in best do
        list.push(c)
    end
    list.sort(func(a, b) return a.to < b.to end)
    chainCache = {key: key, list: list}
    return list
end

## The chain of two dice that takes the chosen checker to `to`, {first, second, to}, or nil.
func chainFor(to)
    for c in chainTargets() do
        if c.to == to then
            return c
        end
    end
    return nil
end

## Whether the chosen checker can be taken to `to` by two dice, one after the other.
func chainsTo(to)
    return chainFor(to) <> nil
end

## How many checkers a point shows: the one that is flying to it is not there yet (the board already holds the position it lands in).
func shownCount(a)
    var n = countAt(board, a)
    if flight <> nil and flight.move.to == a then
        n -= 1
    end
    return n
end

func shownOff(p)
    var n = board.off[p]
    if flight <> nil and flight.move.to == OFF and who == p then
        n -= 1
    end
    return n
end

## The dice the turn plays: the two thrown, or four of the same for a double.
func thrownDice()
    return turnDice(dice[1], dice[2])
end

## Which of the dice shown (see thrownDice) have been played.
func diceUsed()
    var count = #thrownDice()
    var used = []
    for i = 1, count do
        if phase == "pass" then
            used.push(true)
        elseif count == 4 then
            used.push(i > #left)
        else
            used.push(not left.has(dice[i]))
        end
    end
    return used
end

## What a side is called in the language of the moment.
func playerName(p)
    if p == 1 then
        return tr("white")
    end
    return tr("black")
end

## Where everything is on the screen of a game and on the title, for the field the area has now (layout.ol).
func playLay()
    if playCache.h <> viewH then
        playCache = {h: viewH, lay: playLayout(viewH)}
    end
    return playCache.lay
end

func titleLay()
    var kept = resumable <> nil
    if titleCache.h <> viewH or titleCache.kept <> kept or titleCache.watched <> isWatched() then
        titleCache = {h: viewH, kept: kept, watched: isWatched(), lay: titleLayout(viewH, #LEVELS, #i18n.languages, kept, isWatched())}
    end
    return titleCache.lay
end
