## The table of a patience game (docs/samples/lib/cardtable.ol), without a screen: places, the hand, the tap, the cards that glide, on a small game described here.

import "cardtable.ol"
import "patience_testlib.ol"

const SMALL = {
    decks: 1,
    piles: [["stock", 1], ["waste", 1], ["goal", 1], ["column", 3]],
    kinds: {
        stock: {faceDown: true, turn: func(table) return if #table.piles[1].cards > 0 then [{from: 1, to: 2, n: 1}] else nil end},
        waste: {gives: true},
        goal: {first: 1, step: 1, suits: Follow.SAME_SUIT, goal: true, want: [1, 1]},
        column: {first: ANY_RANK, step: -1, suits: Follow.OTHER_COLOUR, run: Follow.OTHER_COLOUR, gives: true, want: [2, 3]}
    },
    deal: func(table, order) end,
    safe: safeByColours
}
const CARD_W = 100
const CARD_H = CARD_W * CARD_RATIO
const FAN = 40

global heard = []

func hear(what)
    heard.push(what)
end

func heardSince()
    var text = heard.join(" ")
    heard = []
    return text
end

## A table laid out by hand: the stock at 0, the waste at 200, the goal at 400, the columns at 600, 800 and 1000.
func newView(cards)
    var view = CardTable(Patience(SMALL, []), hear)
    layOut(view.table, cards)
    view.layout = {w: CARD_W, spots: [], reach: 500}
    for p = 1, 6 do
        view.layout.spots.push({x: (p - 1) * 200, y: 10, fan: if p >= 4 then FAN else 0})
    end
    heardSince()
    return view
end

func rowsOf(view, p)
    return view.placesOf(p).map(func(place) return place.y end)
end

func settle(view)
    for i = 1, 60 do
        view.update(0.05)
    end
end

func tap(view, x, y)
    view.press(x, y)
    view.release(x, y)
end

func dragTo(view, x, y, toX, toY)
    view.press(x, y)
    view.drag(toX, toY)
    view.release(toX, toY)
end

var view = newView({[2]: "5C 6C", [4]: "9S 8D 7S", [5]: "9C"})
assert(rowsOf(view, 2).join() == [10, 10].join() and rowsOf(view, 4).join() == [10, 50, 90].join(), "piles that hide their cards, and columns that show them")
view.table.piles[4].down = 2
assert(rowsOf(view, 4).join() == [10.0, 30.0, 50.0].join(), "a card that is face down shows less")
view = newView({[4]: "KS QD JS TD 9S 8D 7S 6D 5S 4D 3S 2D AS"})
var rows = rowsOf(view, 4)
assert(rows[13] + CARD_H <= 500.001 and rows[13] + CARD_H > 499 and math.abs(rows[2] - rows[1] - (rows[13] - rows[12])) < 0.001, "a long column closes up to stay above its limit")

view = newView({[4]: "9S 8D 7S", [5]: "9C"})
var hit = view.at(650, 60)
assert(hit.p == 4 and hit.n == 2, "the card that shows is the one that is touched")
assert(view.at(650, 200).n == 1 and view.at(650, 10 + 80 + CARD_H + 1) == nil and view.at(750, 60) == nil, "the last one down to its foot, and nothing beside")
assert(view.at(1050, 50).p == 6 and view.at(1050, 50).n == 0, "an empty pile is one too")

view = newView({[4]: "9S 8D 7S", [5]: "9C 2D", [6]: "9C"})
assert(not view.press(850, 20) and not view.press(1050, 400) and view.held == nil, "a card that does not lead a run, and the felt, are not taken")
dragTo(view, 650, 60, 1055, 70)
assert(pileText(view.table, 6) == "9C 8D 7S" and heardSince() == "play", "a run is dragged as one")
view = newView({[4]: "9S 8D 7S", [5]: "9C 2D", [6]: "9C"})
dragTo(view, 650, 60, 850, 70)
assert(pileText(view.table, 4) == "9S 8D 7S" and heardSince() == "back", "and goes back when it is let go where it cannot lie")
dragTo(view, 650, 60, 740, 70)
assert(pileText(view.table, 4) == "9S 8D 7S" and heardSince() == "back", "or over nothing")
view = newView({[4]: "8D", [5]: "9S", [6]: "9C"})
view.layout.spots[6].x = 860
dragTo(view, 650, 20, 865, 20)
assert(pileText(view.table, 5) == "9S 8D", "between two piles that take it, it goes to the one it covers most")
view.undo()
settle(view)
view.press(650, 20)
view.release(895, 20)
assert(pileText(view.table, 6) == "9C 8D", "even when nothing was seen between the press and the release")

view = newView({[4]: "9S 8D 7S", [6]: "9C"})
view.press(650, 60)
view.drag(653, 62)
assert(not view.held.moving, "a finger that trembles is not a drag")
view.drag(700, 100)
assert(view.held.x == 650 and view.held.y == 90 and view.heldPlace(2).y == 130, "the run keeps its shape under the finger")
view.letGo()
assert(view.held == nil and heardSince() == "")

view = newView({[3]: "AD", [4]: "9S 2D", [5]: "KC", [6]: "KD"})
tap(view, 650, 60)
assert(pileText(view.table, 3) == "AD 2D" and heardSince() == "play", "a tap sends a card where it is wanted most")
tap(view, 850, 20)
assert(heardSince() == "refused", "and says so when nothing takes it")
view = newView({[1]: "3C 4C"})
assert(not view.press(50, 50) and pileText(view.table, 2) == "4C" and heardSince() == "play", "a tap turns the stock")

view = newView({[4]: "9S 8D", [5]: "9C"})
var card = cardsOf("8D")[1]
tap(view, 650, 60)
var home = view.homes()[card]
assert(home.x == 800 and view.seen(card, home).x == 600, "a card leaves from where it was")
view.update(GLIDE_TIME / 2)
var half = view.seen(card, home).x
assert(600 < half < 800, "goes")
view.undo()
assert(view.homes()[card].x == 600 and math.abs(view.seen(card, view.homes()[card]).x - half) < 0.001, "and turns back from where it is")
settle(view)
assert(#view.glides == 0 and view.seen(card, view.homes()[card]).x == 600 and heardSince() == "play undo")
view.undo()
assert(heardSince() == "", "nothing to undo, nothing to say")
view.redo()
assert(pileText(view.table, 5) == "9C 8D" and heardSince() == "redo")

view = newView({[4]: "9S 8D", [5]: "9C"})
view.press(650, 60)
view.drag(850, 300)
view.release(850, 300)
assert(pileText(view.table, 4) == "9S 8D" and view.seen(card, view.homes()[card]).y == 290, "a run that is let go comes back from the hand")

view = newView({[4]: "KS QD", [5]: "KC"})
view.dealFrom(300, 700, 0.1)
view.update(0.05)
tap(view, 850, 20)
view.undo()
var waiting = 0
for _, glide in view.glides do
    if glide.t < 0 then
        waiting += 1
    end
end
assert(waiting == 1 and heardSince() == "refused", "a card that is refused leaves the others on their way")
card = cardsOf("QD")[1]
view.press(650, 60)
assert(view.seen(card, view.homes()[card]).x == 600, "a card that is taken is no longer on its way")
view.letGo()
assert(view.seen(card, view.homes()[card]).x == 600 and view.glides[card] == nil, "and stays in its place when it is let go")

view.press(650, 60)
view.drag(700, 100)
view.redo()
view.undo()
assert(view.held <> nil and heardSince() == "", "nothing to undo leaves the hand closed")
view.layOut(view.layout)
assert(view.held == nil and #view.glides == 0, "a new area puts every card in its place")

view = newView({[4]: "KS AD", [5]: "2D 5C", [6]: "9H 6D"})
tap(view, 850, 60)
view.redo()
settle(view)
assert(pileText(view.table, 3) == "AD 2D", "nor does it stop the cards that go by themselves")
heardSince()

view = newView({[4]: "2D AD", [5]: "KS", [6]: "QD"})
settle(view)
assert(pileText(view.table, 4) == "2D AD", "nothing goes before something was played")
tap(view, 1050, 20)
settle(view)
assert(pileText(view.table, 3) == "AD 2D" and heardSince() == "play follow follow", "then the safe cards go, one after the other")
view.undo()
settle(view)
assert(pileText(view.table, 4) == "2D AD" and pileText(view.table, 6) == "QD" and heardSince() == "undo", "they come back with the step, and stay")

tap(view, 1050, 20)
view.update(GLIDE_TIME)
view.update(GLIDE_TIME / 2)
assert(pileText(view.table, 3) == "AD", "a card waits for the one before to have arrived")
view.undo()
settle(view)
assert(pileText(view.table, 3) == "", "and an undo stops them")
tap(view, 1050, 20)
view.press(850, 20)
settle(view)
assert(pileText(view.table, 3) == "", "nothing goes by itself while a card is in the hand")

view = newView({[4]: "9S 8D", [5]: "KC"})
view.dealFrom(300, 700, 0.1)
var nine, eight, king = cardsOf("9S")[1], cardsOf("8D")[1], cardsOf("KC")[1]
assert(view.glides[nine].t == 0 and view.glides[king].t == -0.1 and view.glides[eight].t == -0.2, "the cards are dealt row after row")
assert(view.seen(eight, view.homes()[eight]).y == 700, "each waiting where they come from")

view = newView({[4]: "KS AD", [5]: "2D 5C", [6]: "9H 6D"})
tap(view, 850, 60)
view.play([{from: 4, to: 1, n: 1}])
view.undo()
settle(view)
assert(pileText(view.table, 3) == "" and #view.table.history.future == 1, "after an undo, the safe cards wait")

## A pile that shows its last cards, spread by the layout: the top one alone is taken.
view = newView({[2]: "2C 9H 4C 5D KS"})
view.table.piles[2].kind = {gives: true, shows: 3}
view.layout.spots[2].spread = {x: 45, y: 0}
assert(view.placesOf(2).map(func(place) return place.x end).join() == [200, 200, 200, 245, 290].join(), "the last three are side by side, the others under the first")
assert(view.at(295, 50).n == 1 and view.at(250, 50).n == 2 and view.at(205, 50).n == 3, "each is found where it shows")
assert(not view.press(250, 50) and view.press(380, 50) and view.held.x == 290, "only the last can be taken, from where it is")
view.letGo()
layOut(view.table, {[2]: "4C 5D"})
assert(view.placesOf(2).map(func(place) return place.x end).join() == [200, 245].join(), "with fewer cards, the first is in its place")
view.layout.spots[2].spread = {x: 0, y: 30}
assert(view.placesOf(2)[2].y == 40 and view.placesOf(2)[2].x == 200, "or one under the other")

print("cardtable: ALL GREEN")
