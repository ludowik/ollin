## What changes as a game runs: the screen, the grid, who is who, the disc in the air, the computer's thinking, and how a game ended.

import "board.ol"
import "ai.ol"
import "scores.ol"
import "layout.ol"
import "texts.ol"

global state = "title"      ## "title", "play" or "over"
global game = newBoard()    ## the grid and the moves made
global human = 1            ## the number of the human player: 1 plays first
global computer = 2
global levelIdx = 2         ## the level the title shows, and the game in progress is played at: an index into LEVELS
global humanFirst = true    ## what the title says about who plays first
global thinker = nil        ## the computer's search, a coroutine, while it is its turn
global thought = nil        ## the column the search has found, kept until the computer has been seen to think for a moment
global thinkTime = 0.0
global fall = nil           ## the disc in the air: {col, row, who, t, dur}
global outcome = nil        ## how the game ended: {result ("win", "loss" or "draw" for the human), winner (1, 2, or 0 for a draw), cells (the four, or none)}
global hover = 4            ## the column the next disc is aimed at
global rng = Random()
global resumable = nil      ## a game in progress that was kept, which the title can go on with
global viewH = VIEW_MIN    ## the height of the field: it follows the shape of the area

## What a level is called in the language of the moment.
func levelLabel(i)
    return tr("levels")[LEVELS[i].name]
end

func levelName()
    return levelLabel(levelIdx)
end

## Where everything is on the screen of a game and on the title, for the field the area has now (layout.ol).
func playLay()
    return playLayout(viewH)
end

func titleLay()
    return titleLayout(viewH, #LEVELS, #i18n.languages, resumable <> nil)
end

## The result for the human, "win", "loss" or "draw", of a game that ended with `winner`.
func resultFor(winner)
    if winner == 0 then
        return "draw"
    elseif winner == human then
        return "win"
    end
    return "loss"
end

## How many discs the human has put in the grid: the first player has put one more than the second when the count is odd.
func humanDiscs()
    return (game.count + 2 - human) // 2
end

func humansTurn()
    return state == "play" and fall == nil and toMove(game) == human
end

## Whether a move can be taken back now. When the computer opens, its opening disc is not the human's to take back.
func canUndo()
    return state == "play" and fall == nil and game.count > human - 1
end
