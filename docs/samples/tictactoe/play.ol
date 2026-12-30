## How tic-tac-toe is played, on top of lib/duel.ol: a mark being drawn, the square that a point or a key aims at, the sounds.

import "board.ol"
import "ai.ol"
import "layout.ol"
import "texts.ol"
import "../lib/duelscreens.ol"

const DRAW_TIME = 0.3           ## seconds a mark takes to be drawn
const STEPS = {left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1]}
const DIGIT_CELL = digitKeys(CELLS)

useDuel({key: "tictactoe", levels: LEVELS, aim: 5, mostMoves: (CELLS + 1) // 2, canWatch: true})

func arrivalOf(cell)
    return {cell: cell, who: toMove(game), t: 0.0, dur: DRAW_TIME}
end

func playLay()
    return playLayout(viewH)
end

func aimAt(x, y)
    return cellUnder(playLay(), x, y)
end

func keyOnBoard(key)
    if STEPS.has(key) then
        var col = math.clamp((hover - 1) % SIZE + STEPS[key][1], 0, SIZE - 1)
        var row = math.clamp((hover - 1) // SIZE + STEPS[key][2], 0, SIZE - 1)
        hover = row * SIZE + col + 1
    elseif DIGIT_CELL.has(key) then
        hover = DIGIT_CELL[key]
        humanPlay(hover)
    else
        return false
    end
    return true
end

## The scratch of a pencil, and nothing when the mark is done.
func buildSounds()
    sndPlace = sound.generate(DRAW_TIME, func(t)
        return (math.rand() * 2 - 1) * (0.5 + 0.5 * math.sin(t * 60)) * math.exp(-t * 6)
    end).volume(0.1)
end
