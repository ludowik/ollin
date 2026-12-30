## Where the piles of Klondike go: the stock and the waste on the left, the goals on the right.

import "../lib/cardlayout.ol"
import "rules.ol"

const ROWS_SHOWN = 11           ## the cards of a column that must hold without closing up
const WASTE_SPREAD = 0.54       ## how much of a card of the waste shows beside the next, in widths of a card

func klondikeLayout(w, h)
    var lay = columnsLayout(w, h, COLUMNS, STOCKS, GOALS, ROWS_SHOWN)
    ## The last cards of the waste show side by side, in the place that is free next to it, or one under the other when nothing but the waste lies below.
    lay.spots[2].spread = if lay.beside then {x: 0, y: lay.w * CARD_RATIO * FAN_LEAST} else {x: lay.w * WASTE_SPREAD, y: 0}
    return lay
end
