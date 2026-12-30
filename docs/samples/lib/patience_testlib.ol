## What the tests of the patience games share: a table laid out by hand, a table written as text, and the invariants every position keeps.

import "patience.ol"
import "cards_testlib.ol"

## Empties the table and lays out `layout`, a map from the number of a pile to its cards as a player writes them: "JD 2D".
func layOut(table, layout)
    for p, pile in table.piles do
        pile.cards = cardsOf(layout[p] or "")
        pile.down = 0
        table.turnUp(pile)
    end
    table.history = History()
end

func pileText(table, p)
    return namesOf(table.piles[p].cards)
end

## Every card of the game once, wherever it is.
func allCards(table)
    var list = []
    for pile in table.piles do
        list = list.concat(pile.cards)
    end
    return list.sort().join()
end

## Plays up to `count` random steps, `check` being called after each. The safe cards follow by themselves.
func playAtRandom(table, rng, count, check)
    for i = 1, count do
        var moves = table.allMoves()
        var turned = table.stockStep()
        if turned <> nil and (#moves == 0 or rng.randInt(1, 3) == 1) then
            table.play(turned)
        elseif #moves > 0 then
            table.play([moves[rng.randInt(1, #moves)]])
        else
            return
        end
        table.followAll()
        check()
    end
end

## Plays a solution on a table that has just been dealt: it wins, and not before its last step. Steps are separated by spaces; `7>3` takes a card from the pile 7 to the pile 3,
## `7>3x2` takes two, and `+` joins the moves of one step.
func checkSolution(table, solution)
    var steps = solution.split(" ").map(func(step)
        return step.split("+").map(func(move)
            var ends = move.split(">")
            var run = ends[2].split("x")
            return [ends[1].number(), run[1].number(), if #run > 1 then run[2].number() else 1]
        end)
    end)
    assert(table.replay({past: steps, future: []}), "every step is allowed")
    assert(table.isWon(), "the deal is won")
    table.undo()
    assert(not table.isWon() and table.hasMoves(), "and not one step before")
end

## Random games keep every card, come back to the deal when all is undone, and to where they were when all is played again or replayed from the store. `deal(seed)` makes a table.
func checkRandomGames(name, deal, games)
    for seed = 1, games do
        var table = deal(seed)
        var start = table.text()
        var cards = allCards(table)
        playAtRandom(table, Random(seed), 60, func()
            assert(allCards(table) == cards, "{name} {seed}: a card was lost or doubled")
        end)
        for i = 1, 5 do
            table.undo()
        end
        var before = table.text()
        data.set("patience test", table.record())
        var again = deal(seed)
        assert(again.replay(data.get("patience test")) and again.text() == before, "{name} {seed}: what is kept is what was played")
        while table.redo() <> nil do
        end
        while again.redo() <> nil do
        end
        assert(again.text() == table.text(), "{name} {seed}: with what had been undone")
        while table.undo() <> nil do
        end
        assert(table.text() == start, "{name} {seed}: everything can be undone")
    end
    data.delete("patience test")
end
