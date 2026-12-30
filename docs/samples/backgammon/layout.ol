## Where everything is on backgammon's screen, with no drawing: the field is VIEW_W pixels wide and as tall as the shape of the area asks, and
## what is on it is laid out from the middle outwards, so that a tall phone screen and a wide one both look right.
##
## The board is turned to stand upright: two columns of twelve points, each a row that points at the middle, with the hinge across the
## middle of them. Point 1 is at the bottom of the left column and 12 at the top of it; 13 is at the top of the right column and 24 at the
## bottom. White's home board (1 to 6) is under the hinge on the left, Black's (19 to 24) under it on the right, and each player's checkers
## are borne off into the tray below their own home board. A checker piles up from the outer edge of its row, and the checkers that
## the bar holds sit along the hinge, White's to the left of the middle and Black's to the right.

import "board.ol"
import "../lib/area.ol"
import "../lib/helppage.ol"

const MODES = ["computer", "two", "watch"]      ## who plays (see `mode` in state.ol), in the order of their buttons
const VIEW_W = 400
const VIEW_MIN = 720
const VIEW_MAX = 880
const BOARD_X = 14
const BOARD_W = VIEW_W - 2 * BOARD_X
const FRAME = 10                ## the wood around the field
const HEADER_H = 60
const TRAY_H = 34
const DICE_H = 66
const BUTTON_H = 50
const GAP = 8
const MARK_W = 44               ## the room of the checker that says whose level a row is, when each side has its own
const LANGUAGE_W = 176          ## the row of language buttons, with the button of the rules to the right of it
const ROWS_HIGH = 13            ## twelve rows of points and the hinge, which is as high as one and a little more
const HINGE_RIM = 8             ## the rim of each half of the case on the side of the fold
const HINGE_EXTRA = 2 * HINGE_RIM - 2   ## what the hinge has beyond a row: the two rims, less what the slot between them gives back
const FIXED_H = HEADER_H + 2 * FRAME + GAP + TRAY_H + GAP + DICE_H + GAP + BUTTON_H + 2 * GAP

## The height of the field for an area of w x h pixels: as tall as its shape asks, within bounds.
func viewHeight(w, h)
    return fitHeight(VIEW_W, w, h, VIEW_MIN, VIEW_MAX)
end

## How high a row of points is in a field `viewH` tall.
func rowHeight(viewH)
    return (viewH - FIXED_H - HINGE_EXTRA) // ROWS_HIGH
end

## The screen of a game, in a field `viewH` tall.
func playLayout(viewH)
    var rowH = rowHeight(viewH)
    var hingeH = rowH + HINGE_EXTRA
    var fieldH = 12 * rowH + hingeH
    var total = FIXED_H - 2 * GAP + fieldH            ## what FIXED_H holds, less the margins, and the field
    var y = (viewH - total) // 2
    var lay = {rowH: rowH, headerY: y}
    y += HEADER_H
    lay.board = rectOf(BOARD_X, y, BOARD_W, fieldH + 2 * FRAME)
    lay.field = rectOf(BOARD_X + FRAME, y + FRAME, BOARD_W - 2 * FRAME, fieldH)
    lay.hinge = rectOf(lay.field.x, lay.field.y + 6 * rowH, lay.field.w, hingeH)
    lay.depth = lay.field.w / 2 - 3                 ## how far a point reaches in from its edge
    lay.radius = math.min(rowH / 2 - 2, 16)
    y += fieldH + 2 * FRAME + GAP
    lay.trays = rowOf(lay.field.x, y, lay.field.w, TRAY_H, 2, GAP)
    y += TRAY_H + GAP
    lay.dice = rectOf(BOARD_X, y, BOARD_W, DICE_H)
    y += DICE_H + GAP
    var pair = rowOf(BOARD_X, y, BOARD_W, BUTTON_H, 2, GAP)
    lay.left = pair[1]
    lay.right = pair[2]
    return lay
end

## The screen before a game: the title, the three ways to play, a button for each of `levelCount` levels, who plays first, a button for each of
## `languageCount` languages with the button of the rules beside them, the scores of
## what is chosen, and the buttons. `hasSave` says whether there is a game to go on with, which then has a button of its own above the
## one for a new game. When the computer plays both sides (`watched`), a second row of levels takes the place of who plays first, each row
## having the checker of its side before it (`marks`).
func titleLayout(viewH, levelCount, languageCount, hasSave, watched)
    var top = (viewH - VIEW_MIN) // 2
    var x = BOARD_X
    var w = BOARD_W
    var before = if watched then MARK_W else 0
    var lay = {titleY: top + 96, subtitleY: top + 144, modes: rowOf(x, top + 190, w, 52, #MODES, GAP),
        levels: rowOf(x + before, top + 256, w - before, 52, levelCount, GAP)}
    if watched then
        lay.rivals = rowOf(x + before, top + 316, w - before, 52, levelCount, GAP)
        lay.marks = [{x: x + before / 2, y: top + 282}, {x: x + before / 2, y: top + 342}]
    else
        lay.first = rectOf(x, top + 322, w, 48)
    end
    lay.languages = rowOf(x, top + 378, LANGUAGE_W, 40, languageCount, GAP)
    lay.help = rectOf(x + LANGUAGE_W + GAP, top + 378, w - LANGUAGE_W - GAP, 40)
    lay.scores = rectOf(x, top + 430, w, 112)
    if hasSave then
        lay.cont = rectOf(x, top + 562, w, 56)
        lay.start = rectOf(x, top + 626, w, 56)
    else
        lay.start = rectOf(x, top + 566, w, 64)
    end
    return lay
end

## The page of rules in a field `viewH` tall: its text is as wide as the board, less a margin.
func helpArea(viewH)
    return helpPageLayout(BOARD_X + 10, BOARD_W - 20, viewH)
end

## Where the row of a point is: the half of the field it reaches into from its edge, and the one row it takes up.
func pointRect(lay, a)
    var row
    var x = lay.field.x
    if a <= 12 then
        row = 12 - a
    else
        row = a - 13
        x = lay.field.x + lay.field.w - lay.depth
    end
    var y = lay.field.y + row * lay.rowH
    if row >= 6 then
        y += lay.hinge.h
    end
    return rectOf(x, y, lay.depth, lay.rowH)
end

## What the point at x, y is: a point from 1 to 24, BAR for the hinge, or nil outside the field.
func pointAt(lay, x, y)
    var f = lay.field
    if x < f.x or x > f.x + f.w or y < f.y or y > f.y + f.h then
        return nil
    end
    if y >= lay.hinge.y and y <= lay.hinge.y + lay.hinge.h then
        return BAR
    end
    var dy = y - f.y
    if dy > lay.hinge.y - f.y then
        dy -= lay.hinge.h
    end
    var row = math.clamp(math.floor(dy / lay.rowH), 0, 11)
    if x < f.x + f.w / 2 then
        return 12 - row
    end
    return 13 + row
end

## The tray (1 for White's, 2 for Black's) that x, y is in, or nil.
func trayAt(lay, x, y)
    return rectIndexAt(lay.trays, x, y)
end

## The centre of the k-th checker (from 0, from the edge) of the `n` that a point holds. A row too short for them lets them overlap.
func checkerSlot(lay, a, k, n)
    var r = pointRect(lay, a)
    var step = 2 * lay.radius
    if n > 1 then
        step = math.min(step, (lay.depth - 2 * lay.radius - 6) / (n - 1))
    end
    var along = lay.radius + 3 + k * step
    var x = r.x + along
    if a >= 13 then
        x = r.x + r.w - along
    end
    return x, r.y + r.h / 2
end

## The centre of the k-th checker of player p's that the bar holds, along the hinge from the middle outwards.
func barSlot(lay, p, k, n)
    var step = 2 * lay.radius
    if n > 1 then
        step = math.min(step, (lay.field.w / 2 - 2 * lay.radius - 12) / (n - 1))
    end
    var cx = lay.field.x + lay.field.w / 2
    var cy = lay.hinge.y + lay.hinge.h / 2
    var off = lay.radius + 6 + k * step
    if p == 1 then
        return cx - off, cy
    end
    return cx + off, cy
end

## The rectangle of the k-th checker borne off (from 0) in player p's tray: a chip seen edge-on.
func traySlot(lay, p, k)
    var t = lay.trays[p]
    var step = math.min(11, (t.w - 12) / CHECKERS)
    return rectOf(t.x + 6 + k * step, t.y + 5, 8, t.h - 10)
end
