## Where the grid of tic-tac-toe is on its screen, with no drawing; the rest of the screen is laid out by lib/duellayout.ol.

import "board.ol"
import "../lib/duellayout.ol"

const VIEW_MIN = TITLE_H + MODE_ROW
const CELL = 120
const BOARD_SIDE = SIZE * CELL
const BOARD_X = (VIEW_W - BOARD_SIDE) // 2

func playLayout(viewH)
    var lay = playFrame(viewH, BOARD_SIDE)
    lay.board = rectOf(BOARD_X, lay.boardTop, BOARD_SIDE, BOARD_SIDE)
    return lay
end

## The centre of a square.
func cellCentre(lay, cell)
    return lay.board.x + ((cell - 1) % SIZE + 0.5) * CELL, lay.board.y + ((cell - 1) // SIZE + 0.5) * CELL
end

## The square that a point is in, or nil.
func cellUnder(lay, x, y)
    if not inRect(x, y, lay.board) then
        return nil
    end
    var col = math.min(math.floor((x - lay.board.x) / CELL), SIZE - 1)
    var row = math.min(math.floor((y - lay.board.y) / CELL), SIZE - 1)
    return row * SIZE + col + 1
end
