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
