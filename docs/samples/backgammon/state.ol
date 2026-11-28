## What changes as a game runs: the screen, the position, whose turn it is and what they threw, the checkers in the air, the computer's
## thinking, and how a game ended.

import "board.ol"
import "ai.ol"
import "scores.ol"
import "layout.ol"

global state = "title"      ## "title", "play" or "over"
global phase = "roll"       ## in a game: "roll" (waiting for the dice), "rolling" (they are in the air), "move" or "pass" (nothing can be played)
global mode = "computer"    ## "computer": a human against the computer, or "two": two people at one screen
global board = newBoard()
global turnStart = newBoard()   ## the position as the turn began: what a game is kept as, the moves of a turn being given up when it is left
global who = 1              ## the player whose turn it is: 1 (White) moves first
global human = 1            ## in a game against the computer, the human's player
global levelIdx = 2         ## the level the title shows, and the game in progress is played at: an index into LEVELS
global humanFirst = true    ## what the title says about who plays first
global dice = nil           ## what the turn threw, [d1, d2]
global left = []            ## the dice that are still to be played, four of one for a double
global needed = 0           ## how many of them must be played (the rules may let fewer than all be)
global done = []            ## the moves made in this turn, each {move, hit}, to take back
global legal = []           ## the moves that can be made now (see nextMoves)
global selected = nil       ## the point (or BAR) of the checker the human has chosen
global flight = nil         ## the checker in the air: {move, who, hit, t, dur}
global rollTime = 0.0       ## how long the dice have been in the air
global waitTime = 0.0       ## how long the game has waited for the next step of the computer, or of a turn that cannot be played
global autoTime = 0.0       ## how long the only move that can be made has been waiting to be made
global noAuto = false       ## a move was taken back: the human is in charge of the rest of the turn
global thinker = nil        ## the computer's search, a coroutine
global thinkTime = 0.0
global thought = nil        ## the turn the search has found, kept until the computer has been seen to think for a moment
global plan = nil           ## the turn the computer chose: a list of moves, played one after the other
global outcome = nil        ## how the game ended: {winner, value, result ("win" or "loss" for the human, or White's win or loss for two people)}
global turns = 0            ## how many turns have been played
global rng = Random()
global resumable = nil      ## a game in progress that was kept, which the title can go on with
global viewH = VIEW_MIN     ## the height of the field: it follows the shape of the area
global playCache = {h: -1, lay: nil}                    ## what was laid out for a height, which is laid out again only when it changes
global titleCache = {h: -1, kept: false, lay: nil}

func levelName()
    return LEVELS[levelIdx].name
end

## The row of the scores the game in progress counts in.
func scoreRow()
    if mode == "two" then
        return TWO_ROW
    end
    return levelIdx
end

func isHuman(p)
    return mode == "two" or p == human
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

func playerName(p)
    if p == 1 then
        return "White"
    end
    return "Black"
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
    if titleCache.h <> viewH or titleCache.kept <> kept then
        titleCache = {h: viewH, kept: kept, lay: titleLayout(viewH, #LEVELS, kept)}
    end
    return titleCache.lay
end
