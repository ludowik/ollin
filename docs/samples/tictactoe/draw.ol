## What the grid and the marks of tic-tac-toe look like; the rest is lib/dueldraw.ol's. It only reads the state.

import "play.ol"
import "../lib/dueldraw.ol"

const GRID   = Color(0.36, 0.44, 0.6)
const CROSS  = Color(1.0, 0.5, 0.42)
const NOUGHT = Color(0.36, 0.84, 0.92)
const REACH  = 0.28             ## how far a mark goes from the middle of its square, as a part of its side
const BOLD   = 0.1              ## how thick it is

useLook({background: Color(0.07, 0.09, 0.14), ink: Color(0.95, 0.96, 1.0), dim: Color(0.66, 0.72, 0.84), primary: Color(0.16, 0.36, 0.62), fill: Color(0.13, 0.18, 0.28),
    edge: Color(0.5, 0.6, 0.78), off: Color(0.09, 0.12, 0.19), textOff: Color(0.4, 0.46, 0.58), edgeOff: Color(0.2, 0.25, 0.35)})

func pieceColour(player)
    return player == 1 and CROSS or NOUGHT
end

## A stroke with round ends, of which the share `part` is drawn.
func drawStroke(x1, y1, x2, y2, bold, part)
    if part <= 0 then
        return
    end
    var x = x1 + (x2 - x1) * part
    var y = y1 + (y2 - y1) * part
    gfx.strokeSize(bold)
    gfx.line(x1, y1, x, y)
    gfx.noStroke()
    gfx.circle(x1, y1, bold / 2)
    gfx.circle(x, y, bold / 2)
end

## The mark of `player` in a square of the side `side`, of which the share `part` is drawn.
func drawMark(x, y, player, side, part, alpha)
    var c = pieceColour(player)
    var col = Color(c.r, c.g, c.b, alpha)
    var r = side * REACH
    var bold = side * BOLD
    if player == 1 then
        for i, way in [1, -1] do
            gfx.fill(col)
            gfx.stroke(col)
            drawStroke(x - r * way, y - r, x + r * way, y + r, bold, math.clamp(part * 2 - i + 1, 0, 1))
        end
    else
        gfx.noFill()
        gfx.stroke(col)
        gfx.strokeSize(bold)
        gfx.arc(x, y, 2 * r, 2 * r, -math.PI / 2, -math.PI / 2 + math.TAU * part)
    end
    gfx.noStroke()
end

func drawPiece(x, y, player)
    drawMark(x, y, player, MARK_W, 1.0, 1.0)
end

func drawGrid(b)
    for i = 1, SIZE - 1 do
        for way in [[b.x + i * CELL, b.y + 8, 0, b.h - 16], [b.x + 8, b.y + i * CELL, b.w - 16, 0]] do
            gfx.fill(GRID)
            gfx.stroke(GRID)
            drawStroke(way[1], way[2], way[1] + way[3], way[2] + way[4], 5, 1.0)
        end
    end
end

func drawBoard(lay)
    if humansTurn() and canPlay(game, hover) then
        var x, y = cellCentre(lay, hover)
        gfx.noStroke()
        gfx.fill(Color(1, 1, 1, 0.06))
        gfx.rect(x - CELL / 2 + 8, y - CELL / 2 + 8, CELL - 16, CELL - 16, 12)
        drawMark(x, y, human, CELL, 1.0, 0.25)
    end
    drawGrid(lay.board)
    gfx.segments(48)
    for cell = 1, CELLS do
        var who = cellAt(game, cell)
        if who <> 0 then
            var x, y = cellCentre(lay, cell)
            var part = 1.0
            if arrival <> nil and arrival.cell == cell then
                part = math.min(arrival.t / arrival.dur, 1.0)
            end
            drawMark(x, y, who, CELL, part, 1.0)
        end
    end
    gfx.segments(24)
    if state == "over" and #outcome.cells > 0 then
        var x1, y1 = cellCentre(lay, outcome.cells[1])
        var x2, y2 = cellCentre(lay, outcome.cells[SIZE])
        var white = Color(1, 1, 1, 0.55 + 0.4 * math.sin(elapsedTime * 7))
        gfx.stroke(white)
        gfx.strokeSize(8)
        gfx.line(x1 - (x2 - x1) * 0.18, y1 - (y2 - y1) * 0.18, x2 + (x2 - x1) * 0.18, y2 + (y2 - y1) * 0.18)
        gfx.noStroke()
    end
end

func drawLogo(lay)
    for i = 1, 5 do
        drawPiece(VIEW_W / 2 + (i - 3) * MARK_W, lay.titleY - 48, 2 - i % 2)
    end
end
