## The rules of Klondike, as lib/patience.ol reads them: a stock turned one card at a time onto the waste, as often as one likes, four goals that go up by suit, seven columns that go
## down and alternate the colours, each hiding all its cards but the last.

import "../lib/patience.ol"

const STOCKS = 2                ## the stock and the waste
const GOALS = 4
const COLUMNS = 7

## One card goes to the waste; once there is none left, the whole waste is turned over.
func turnStock(table)
    var stock = table.first("stock")
    var waste = table.first("waste")
    if #table.piles[stock].cards > 0 then
        return [{from: stock, to: waste, n: 1}]
    elseif #table.piles[waste].cards > 0 then
        return [{from: waste, to: stock, n: #table.piles[waste].cards}]
    end
    return nil
end

const KLONDIKE = {
    decks: 1,
    piles: [["stock", 1], ["waste", 1], ["goal", GOALS], ["column", COLUMNS]],
    kinds: {
        stock: {faceDown: true, turn: turnStock},
        waste: {gives: true},
        goal: {first: 1, step: 1, suits: Follow.SAME_SUIT, goal: true, gives: true, want: [1, 1]},
        column: {first: 13, step: -1, suits: Follow.OTHER_COLOUR, run: Follow.OTHER_COLOUR, gives: true, want: [2, 3]}
    },
    deal: func(table, order)
        var next = 1
        for row = 1, COLUMNS do
            for column = row, COLUMNS do
                table.put(table.first("column") + column - 1, order[next], column > row)
                next += 1
            end
        end
        for i = next, #order do
            table.put(table.first("stock"), order[i])
        end
    end,
    safe: safeByColours
}

func newKlondike(number)
    return Patience(KLONDIKE, numberedDeal(number))
end
