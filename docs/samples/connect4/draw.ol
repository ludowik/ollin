## What the grid and the discs of Connect Four look like; the rest is lib/dueldraw.ol's. It only reads the state.

import "play.ol"
import "../lib/dueldraw.ol"

const PANEL    = Color(0.13, 0.32, 0.82)
const PANEL_LO = Color(0.08, 0.2, 0.55)
const HOLE     = Color(0.05, 0.07, 0.13)
const RED      = Color(0.94, 0.23, 0.29)
const YELLOW   = Color(1.0, 0.83, 0.2)
const DISC_R   = CELL / 2 - 5

useLook({background: Color(0.06, 0.08, 0.15), ink: Color(0.95, 0.96, 1.0), dim: Color(0.64, 0.7, 0.86), primary: PANEL, fill: Color(0.14, 0.18, 0.32),
    edge: Color(0.5, 0.58, 0.82), off: Color(0.09, 0.11, 0.2), textOff: Color(0.4, 0.44, 0.58), edgeOff: Color(0.2, 0.24, 0.36)})

func pieceColour(player)
    if player == 1 then
        return RED
    end
    return YELLOW
end

func drawDisc(x, y, player, alpha)
    var c = pieceColour(player)
    gfx.noStroke()
    gfx.fill(Color(c.r, c.g, c.b, alpha))
    gfx.circle(x, y, DISC_R)
    gfx.noFill()
    gfx.stroke(Color(c.r * 0.72, c.g * 0.72, c.b * 0.72, alpha))
    gfx.strokeSize(3)
    gfx.circle(x, y, DISC_R - 7)
    gfx.noStroke()
end

func drawPiece(x, y, player)
    drawDisc(x, y, player, 1.0)
end

## The grid: the blue panel, a hole for every square, and the discs in them.
func drawGrid(lay)
    var p = lay.panel
    gfx.noStroke()
    gfx.fill(PANEL_LO)
    gfx.rect(p.x, p.y + 4, p.w, p.h, 16)
    gfx.fill(PANEL)
    gfx.rect(p.x, p.y, p.w, p.h, 16)
    gfx.fill(HOLE)
    for col = 1, COLS do
        var x = cellX(col)
        for row = 0, ROWS - 1 do
            gfx.circle(x, cellY(lay, row), DISC_R)
        end
    end
    for col = 1, COLS do
        var x = cellX(col)
        for row = 0, heightOf(game, col) - 1 do
            if arrival == nil or col <> arrival.col or row <> arrival.row then
                drawDisc(x, cellY(lay, row), cellAt(game, col, row), 1.0)
            end
        end
    end
    if arrival <> nil then
        var e = math.min(arrival.t / arrival.dur, 1.0)
        var y = lay.aimY + (cellY(lay, arrival.row) - lay.aimY) * e * e
        drawDisc(cellX(arrival.col), y, arrival.who, 1.0)
    end
    if outcome <> nil and arrival == nil then
        var pulse = 0.55 + 0.45 * math.sin(elapsedTime * 7)
        gfx.noFill()
        gfx.stroke(Color(1, 1, 1, pulse))
        gfx.strokeSize(4)
        for c in outcome.cells do
            gfx.circle(cellX(c.col), cellY(lay, c.row), DISC_R + 1)
        end
        gfx.noStroke()
    end
end

## The disc held above the grid, and a faint band down the column it is aimed at.
func drawAim(lay)
    if not humansTurn() then
        return
    end
    gfx.noStroke()
    gfx.fill(Color(1, 1, 1, 0.07))
    gfx.rect(cellX(hover) - CELL / 2, lay.panel.y, CELL, lay.panel.h, 10)
    drawDisc(cellX(hover), lay.aimY, human, 0.85)
end

func drawBoard(lay)
    drawGrid(lay)
    drawAim(lay)
end

## A row of discs.
func drawLogo(lay)
    for i = 1, COLS do
        drawDisc(cellX(i), lay.titleY - 54, 2 - i % 2, 1.0)
    end
end
