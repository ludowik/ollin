## Where the piles of Klondike go: the stock and the waste on the left, the goals on the right.

import "../lib/cardlayout.ol"
import "rules.ol"

const ROWS_SHOWN = 11           ## the cards of a column that must hold without closing up

func klondikeLayout(w, h)
    return columnsLayout(w, h, COLUMNS, STOCKS, GOALS, ROWS_SHOWN)
end
