## How Connect Four is played, on top of lib/duel.ol: a disc and its fall, the column that a point or a key aims at, the sounds.

import "board.ol"
import "ai.ol"
import "layout.ol"
import "texts.ol"
import "../lib/duelscreens.ol"

const FALL_BASE = 0.14          ## how long a disc takes to fall: this, and a little more for each row it falls through
const FALL_PER_ROW = 0.035
const DIGIT_COLUMN = digitKeys(COLS)

useDuel({key: "connect4", levels: LEVELS, aim: 4, mostMoves: (CELLS + 1) // 2})

func arrivalOf(col)
    var row = heightOf(game, col)
    return {col: col, row: row, who: toMove(game), t: 0.0, dur: FALL_BASE + FALL_PER_ROW * (ROWS - 1 - row)}
end

func playLay()
    return playLayout(viewH)
end

func aimAt(x, y)
    return inBoardZone(playLay(), x, y) and columnAt(x) or nil
end

func moveHover(dx)
    hover = math.clamp(hover + dx, 1, COLS)
end

func keyOnBoard(key)
    if key == "left" then
        moveHover(-1)
    elseif key == "right" then
        moveHover(1)
    elseif key == "down" then
        humanPlay(hover)
    elseif DIGIT_COLUMN.has(key) then
        hover = DIGIT_COLUMN[key]
        humanPlay(hover)
    else
        return false
    end
    return true
end

func buildSounds()
    sndPlace = sound.tone(300, 0.05, "triangle").envelope(0.002, 0.02, 0.4, 0.02).volume(0.12)
    sndLand = thudSound(0.14, 220, 80, 1.0, 0.35, 28).volume(0.22)
end
