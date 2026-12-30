## Where the grid of Connect Four is on its screen, with no drawing; the rest of the screen is laid out by lib/duellayout.ol.

import "board.ol"
import "../lib/duellayout.ol"

const VIEW_MIN = TITLE_H
const CELL = 52                 ## the side of a square of the grid
const BOARD_W = COLS * CELL
const BOARD_H = ROWS * CELL
const PANEL_PAD = 8             ## the blue of the grid goes this far past the squares
const BOARD_X = (VIEW_W - BOARD_W) // 2
const AIM_H = CELL              ## the strip above the grid where the disc is held before it is dropped
const BOARD_ROOM = AIM_H + BOARD_H + 2 * PANEL_PAD
const PLAY_H = playHeight(BOARD_ROOM)

func viewHeight(w, h)
    return fieldHeight(w, h, VIEW_MIN)
end

## The screen of a game: what every game has (duellayout.ol), the strip where the disc is held, and the grid.
func playLayout(viewH)
    var lay = playFrame(viewH, BOARD_ROOM)
    lay.aimTop = lay.boardTop
    lay.aimY = lay.aimTop + AIM_H / 2
    lay.panel = rectOf(BOARD_X - PANEL_PAD, lay.aimTop + AIM_H, BOARD_W + 2 * PANEL_PAD, BOARD_H + 2 * PANEL_PAD)
    lay.boardY = lay.panel.y + PANEL_PAD
    return lay
end

## The column that an x in the field is over, or nil when it is past the grid on either side. It does not depend on the height of the
## field: the grid is as wide on every screen.
func columnAt(x)
    if x < BOARD_X - PANEL_PAD or x > BOARD_X + BOARD_W + PANEL_PAD then
        return nil
    end
    return math.clamp((x - BOARD_X) // CELL + 1, 1, COLS)
end

## Whether a point is in the part of the screen that aims and drops a disc: the strip above the grid and the grid itself.
func inBoardZone(lay, x, y)
    return columnAt(x) <> nil and y >= lay.aimTop and y <= lay.panel.y + lay.panel.h
end

## The centre of a square, `row` counted from the bottom.
func cellX(col)
    return BOARD_X + (col - 1) * CELL + CELL / 2
end

func cellY(lay, row)
    return lay.boardY + (ROWS - 1 - row) * CELL + CELL / 2
end
