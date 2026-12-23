## The rules of FreeCell, as lib/patience.ol reads them: eight columns that go down and alternate the colours, four cells that hold one card each, four goals that go up by suit.

import "../lib/patience.ol"

const CELLS = 4
const GOALS = 4
const COLUMNS = 8

const FREECELL = {
    decks: 1,
    piles: [["cell", CELLS], ["goal", GOALS], ["column", COLUMNS]],
    kinds: {
        cell: {first: ANY_RANK, gives: true, want: [3, 3]},
        goal: {first: 1, step: 1, suits: Follow.SAME_SUIT, goal: true, want: [1, 1]},
        column: {first: ANY_RANK, step: -1, suits: Follow.OTHER_COLOUR, run: Follow.OTHER_COLOUR, gives: true, want: [2, 4]}
    },
    deal: func(table, order)
        for i, card in order do
            table.put(table.first("column") + (i - 1) % COLUMNS, card)
        end
    end,
    ## A run is a shortcut for moving its cards one by one through the free cells and the empty columns: it is as long as they allow, and the column it goes to does not help.
    atOnce: func(table, to)
        var columns = table.emptyPiles("column")
        if #table.piles[to].cards == 0 then
            columns -= 1
        end
        return (table.emptyPiles("cell") + 1) << columns
    end,
    safe: safeByColours
}

func newFreecell(number)
    return Patience(FREECELL, numberedDeal(number))
end
