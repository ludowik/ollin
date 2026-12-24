## Where the piles of a patience game go, with no drawing: the area that is left to the cards above the bar of buttons, a place for each pile, and columns that show their
## cards. It makes the layout that CardTable (cardtable.ol) reads, with the bar and its buttons added. Imported with "../lib/cardlayout.ol".

import "area.ol"
import "cards.ol"

const BAR_H = 52                ## the height of the bar at the bottom, and the side of its buttons
const BAR_GAP = 8
const BAR_BUTTONS = ["undo", "redo", "menu"]
const TABLE_MARGIN = 6
const FAN_LEAST = 0.34          ## how much of a card shows under the next one, in heights of a card, when the height is short
const FAN_MOST = 0.5            ## and when it is not
const COLUMN_GAP = 0.08         ## the least room between two columns, in widths of a card
const SIDE_GAP = 0.2            ## and what more there is between them and the piles beside

## What an area of w x h pixels leaves to the cards: {x, y, w, h}, and `bar`, the rectangle under them.
func tableArea(w, h)
    var x = TABLE_MARGIN + safeLeft()
    var y = TABLE_MARGIN + safeTop()
    var width = w - TABLE_MARGIN - safeRight() - x
    var bar = rectOf(x, h - safeBottom() - BAR_H - 2, width, BAR_H)
    return {x: x, y: y, w: width, h: bar.y - TABLE_MARGIN - y, bar: bar}
end

## A layout with no pile yet, for cards `cardW` wide.
func newLayout(area, cardW)
    var bar = area.bar
    var width = #BAR_BUTTONS * (BAR_H + BAR_GAP) - BAR_GAP
    var lay = {w: cardW, spots: [], reach: area.y + area.h, bar: bar, buttons: {}}
    for i, r in rowOf(bar.x + bar.w - width, bar.y, width, BAR_H, #BAR_BUTTONS, BAR_GAP) do
        lay.buttons[BAR_BUTTONS[i]] = r
    end
    return lay
end

## Adds the place of a pile whose cards hide one another.
func addSpot(lay, x, y)
    lay.spots.push({x: x, y: y, fan: 0})
end

## Adds `count` columns side by side from x, y, `gap` apart. Their cards spread so that `rows` of them hold without closing up.
func addColumns(lay, x, y, gap, count, rows)
    var cardH = lay.w * CARD_RATIO
    var fan = math.clamp((lay.reach - y - cardH) / (rows - 1), cardH * FAN_LEAST, cardH * FAN_MOST)
    for i = 0, count - 1 do
        lay.spots.push({x: x + i * (lay.w + gap), y: y, fan: fan})
    end
end

## The height of a column of `rows` cards at its tightest, in heights of a card.
func columnHeight(rows)
    return 1 + (rows - 1) * FAN_LEAST
end

## The layout of a game of `columns` columns with `left` piles on one side and `right` on the other, in this order: those piles above the columns when the area is tall, on
## either side of them when it is wide (`beside` then says so), whichever gives the larger cards. `rows` is how many cards of a column must hold without closing up.
func columnsLayout(w, h, columns, left, right, rows)
    var area = tableArea(w, h)
    var column = columnHeight(rows)
    var wideWidth = columns + 2 + COLUMN_GAP * (columns + 1) + 2 * SIDE_GAP          ## what it takes across, in cards
    var tall = math.min(area.w / (columns + COLUMN_GAP * (columns - 1)), area.h / ((1.15 + column) * CARD_RATIO))
    var wide = math.min(area.w / wideWidth, area.h / (column * CARD_RATIO))
    var cardW = math.floor(math.max(tall, wide, 8))
    var cardH = cardW * CARD_RATIO
    var lay = newLayout(area, cardW)
    lay.beside = wide > tall
    if not lay.beside then
        var gap = math.min((area.w - columns * cardW) / (columns - 1), cardW * 0.4)
        var x = area.x + (area.w - columns * cardW - (columns - 1) * gap) / 2
        for side in [[0, left], [columns - right, right]] do
            for i = 0, side[2] - 1 do
                addSpot(lay, x + (side[1] + i) * (cardW + gap), area.y)
            end
        end
        addColumns(lay, x, area.y + cardH * 1.15, gap, columns, rows)
    else
        var x = area.x + (area.w - wideWidth * cardW) / 2
        for side in [[x, left], [x + (wideWidth - 1) * cardW, right]] do
            for i = 0, side[2] - 1 do
                addSpot(lay, side[1], area.y + i * cardH * 1.08)
            end
        end
        addColumns(lay, x + cardW * (1 + COLUMN_GAP + SIDE_GAP), area.y, cardW * COLUMN_GAP, columns, rows)
    end
    return lay
end
