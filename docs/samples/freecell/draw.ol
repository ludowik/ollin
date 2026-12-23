## What the game shows around the cards: the felt, and the bar with the number of the deal and its buttons.

import "layout.ol"
import "../lib/gamekit.ol"

const LOOK = {place: Color(1, 1, 1, 0.45), target: Color(1, 0.85, 0.25)}
const FELT = Color(0.05, 0.32, 0.2)
const BUTTON = Color(0.03, 0.22, 0.14)
const INK = Color(1, 1, 1)
const INK_OFF = Color(0.36, 0.48, 0.43)

func drawTable(view, number)
    gfx.clear(FELT)
    gfx.segments(24)
    view.draw(LOOK)
    var bar = view.layout.bar
    var history = view.table.history
    label("{number}", bar.x + 4, bar.y + bar.h / 2, 20, INK, "left")
    var buttons = view.layout.buttons
    drawArrow(buttons.undo, #history.past > 0, false)
    drawArrow(buttons.redo, #history.future > 0, true)
    drawNew(buttons.new)
end

func buttonGround(r)
    gfx.noStroke()
    gfx.fill(BUTTON)
    gfx.rect(r.x, r.y, r.w, r.h, r.h * 0.2)
end

## The arrow that turns back on itself, for undo; the other way round for redo.
func drawArrow(r, enabled, forward)
    buttonGround(r)
    var s = r.h * 0.22
    var side = forward and -1 or 1
    var ink = enabled and INK or INK_OFF
    gfx.push()
    gfx.translate(r.x + r.w / 2, r.y + r.h * 0.54)
    gfx.noFill()
    gfx.stroke(ink)
    gfx.strokeSize(r.h * 0.07)
    if forward then
        gfx.arc(0, 0, 2 * s, 2 * s, math.rad(70), math.rad(340))
    else
        gfx.arc(0, 0, 2 * s, 2 * s, math.rad(-160), math.rad(110))
    end
    gfx.noStroke()
    gfx.fill(ink)
    gfx.polygon([-side * s * 1.7, 0, -side * s * 0.3, 0, -side * s, -s * 1.1])
    gfx.pop()
end

## A plus, for a new game.
func drawNew(r)
    buttonGround(r)
    var cx = r.x + r.w / 2
    var cy = r.y + r.h / 2
    var s = r.h * 0.24
    gfx.stroke(INK)
    gfx.strokeSize(r.h * 0.07)
    gfx.line(cx - s, cy, cx + s, cy)
    gfx.line(cx, cy - s, cx, cy + s)
    gfx.noStroke()
end
