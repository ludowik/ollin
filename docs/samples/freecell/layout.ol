## Where the piles of FreeCell go: the cells on the left, the goals on the right.

import "../lib/cardlayout.ol"
import "rules.ol"

const ROWS_SHOWN = 11           ## the cards of a column that must hold without closing up

func freecellLayout(w, h)
    return columnsLayout(w, h, COLUMNS, CELLS, GOALS, ROWS_SHOWN)
end
