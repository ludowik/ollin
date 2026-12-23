## Where everything is on the table of FreeCell, with no drawing: the cells and the goals above the columns when the area is tall, on either side of them when it is wide,
## whichever gives the larger cards; and the bar at the bottom, with the state of the game and its buttons.

import "../lib/area.ol"
import "../lib/carddraw.ol"
import "rules.ol"

const BAR = 52                  ## the height of the bar at the bottom, and of its buttons
const MARGIN = 6
const FAN = 0.34                ## how much of a card shows under the next one, in heights of a card, when the height is short
const FAN_MOST = 0.5            ## and when it is not
const ROWS_SHOWN = 11           ## the cards of a column that must hold without closing up
const BUTTON_NAMES = ["undo", "redo", "new"]

## The layout for an area of w x h pixels: {w (the width of a card), spots (one for each pile), bar, buttons (a rectangle by name)}.
func freecellLayout(w, h)
    var left = MARGIN + safeLeft()
    var right = w - MARGIN - safeRight()
    var bar = rectOf(left, h - safeBottom() - BAR - 2, right - left, BAR)
    var room = right - left
    var tallness = bar.y - 2 * MARGIN
    var column = 1 + (ROWS_SHOWN - 1) * FAN                                             ## the height of a column, in cards
    var tall = math.min(room / (COLUMNS + 0.08 * (COLUMNS - 1)), tallness / ((1.15 + column) * CARD_RATIO))
    var wide = math.min(room / (COLUMNS + 2 + 0.08 * (COLUMNS + 1) + 0.4), tallness / (column * CARD_RATIO))             ## four cells one under the other take less
    var isTall = tall >= wide
    var cardW = math.floor(math.max(tall, wide, 8))
    var cardH = cardW * CARD_RATIO
    var gap = cardW * 0.08
    var lay = {w: cardW, spots: [], bar: bar, buttons: {}}
    for i, r in rowOf(bar.x + bar.w - #BUTTON_NAMES * (BAR + 8) + 8, bar.y, #BUTTON_NAMES * (BAR + 8) - 8, BAR, #BUTTON_NAMES, 8) do
        lay.buttons[BUTTON_NAMES[i]] = r
    end
    if isTall then
        gap = math.min((room - COLUMNS * cardW) / (COLUMNS - 1), cardW * 0.4)           ## what is left between the columns, when the height is what limits the cards
        var x0 = left + (room - COLUMNS * cardW - (COLUMNS - 1) * gap) / 2
        for i = 1, COLUMNS do
            lay.spots.push(spotOf(x0 + (i - 1) * (cardW + gap), MARGIN, 0, bar.y))
        end
        addColumns(lay, x0, MARGIN + cardH * 1.15, gap, cardH, bar.y)
    else
        var width = (COLUMNS + 2) * cardW + (COLUMNS + 1) * gap + 0.4 * cardW           ## the columns stand a little apart from the piles beside them
        var x0 = left + (room - width) / 2
        for x in [x0, x0 + width - cardW] do
            for i = 0, 3 do
                lay.spots.push(spotOf(x, MARGIN + i * cardH * 1.08, 0, bar.y))
            end
        end
        addColumns(lay, x0 + cardW * 1.2 + gap, MARGIN, gap, cardH, bar.y)
    end
    return lay
end

func spotOf(x, y, fan, bottom)
    return {x: x, y: y, fan: fan, reach: bottom - MARGIN}
end

func addColumns(lay, x0, y, gap, cardH, bottom)
    var fan = math.clamp((bottom - MARGIN - y - cardH) / (ROWS_SHOWN - 1), cardH * FAN, cardH * FAN_MOST)
    for i = 1, COLUMNS do
        lay.spots.push(spotOf(x0 + (i - 1) * (lay.w + gap), y, fan, bottom))
    end
end
