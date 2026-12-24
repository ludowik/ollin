## The rules of Klondike, as lib/patience.ol reads them: a stock turned onto the waste, one card or three at a time, as often as one likes, four goals that go up by suit, seven columns that go
## down and alternate the colours, each hiding all its cards but the last.

import "../lib/patience.ol"

const STOCKS = 2                ## the stock and the waste
const GOALS = 4
const COLUMNS = 7
const TURNED = [1, 3]           ## how many cards the stock gives at a time, by variant

## Up to `most` cards go to the waste, the last one on top; once there is none left, the whole waste is turned over.
func turnStock(table, most)
    var stock = table.first("stock")
    var waste = table.first("waste")
    if #table.piles[stock].cards > 0 then
        return [{from: stock, to: waste, n: math.min(most, #table.piles[stock].cards)}]
    elseif #table.piles[waste].cards > 0 then
        return [{from: waste, to: stock, n: #table.piles[waste].cards}]
    end
    return nil
end

func klondikeRules(turned)
    return {
        decks: 1,
        piles: [["stock", 1], ["waste", 1], ["goal", GOALS], ["column", COLUMNS]],
        kinds: {
            stock: {faceDown: true, turn: func(table) return turnStock(table, turned) end},
            waste: {gives: true, shows: turned},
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
end

const KLONDIKE = TURNED.map(func(turned) return klondikeRules(turned) end)

func newKlondike(number, variant = 1)
    return Patience(KLONDIKE[variant], numberedDeal(number))
end
