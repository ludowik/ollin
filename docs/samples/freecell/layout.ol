## Where the piles of FreeCell go: the cells and the goals above the columns when the area is tall, on either side of them when it is wide, whichever gives the larger cards.

import "../lib/cardlayout.ol"
import "rules.ol"

const ROWS_SHOWN = 11           ## the cards of a column that must hold without closing up
const COLUMN_GAP = 0.08         ## the least room between two columns, in widths of a card
const SIDE_GAP = 0.2            ## and what more there is between them and the piles beside

func freecellLayout(w, h)
    var area = tableArea(w, h)
    var column = columnHeight(ROWS_SHOWN)
    var wideWidth = COLUMNS + 2 + COLUMN_GAP * (COLUMNS + 1) + 2 * SIDE_GAP          ## what it takes across, in cards
    var tall = math.min(area.w / (COLUMNS + COLUMN_GAP * (COLUMNS - 1)), area.h / ((1.15 + column) * CARD_RATIO))
    var wide = math.min(area.w / wideWidth, area.h / (column * CARD_RATIO))
    var cardW = math.floor(math.max(tall, wide, 8))
    var cardH = cardW * CARD_RATIO
    var lay = newLayout(area, cardW)
    if tall >= wide then
        var gap = math.min((area.w - COLUMNS * cardW) / (COLUMNS - 1), cardW * 0.4)
        var x = area.x + (area.w - COLUMNS * cardW - (COLUMNS - 1) * gap) / 2
        for i = 0, CELLS + GOALS - 1 do
            addSpot(lay, x + i * (cardW + gap), area.y)
        end
        addColumns(lay, x, area.y + cardH * 1.15, gap, COLUMNS, ROWS_SHOWN)
    else
        var x = area.x + (area.w - wideWidth * cardW) / 2
        for side in [x, x + (wideWidth - 1) * cardW] do
            for i = 0, CELLS - 1 do
                addSpot(lay, side, area.y + i * cardH * 1.08)
            end
        end
        addColumns(lay, x + cardW * (1 + COLUMN_GAP + SIDE_GAP), area.y, cardW * COLUMN_GAP, COLUMNS, ROWS_SHOWN)
    end
    return lay
end
