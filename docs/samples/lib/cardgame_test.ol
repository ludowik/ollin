## The shell the patience games share (docs/samples/lib/cardgame.ol), without a screen: the game kept between two runs, the statistics, the clock, the bar, the choice of a deal.
## The game is a small one: four columns, one for each suit, the ace on top, so that one tap wins it.

import "cardgame.ol"
import "cardlayout.ol"
import "i18n_testlib.ol"

W = 400
H = 700
CX = 200
CY = 350
SIZE = 400

global climbing = false         ## whether the safe cards go up by themselves: the whole game would be won before a test looks at it

const EASY = {
    decks: 1,
    piles: [["goal", 4], ["column", 5]],
    kinds: {
        goal: {first: 1, step: 1, suits: Follow.SAME_SUIT, goal: true, want: [1, 1]},
        column: {first: ANY_RANK, gives: true, want: [2, 2]}
    },
    deal: func(table, order)
        for rank = 13, 1, -1 do
            for suit = 1, 4 do
                table.put(4 + suit, cardOf(rank, suit))
            end
        end
    end,
    safe: func(table, card) return climbing and safeByColours(table, card) end
}

func easyDeal(number)
    return Patience(EASY, [])
end

func easyLayout(w, h)
    var area = tableArea(w, h)
    var lay = newLayout(area, 40)
    for i = 0, 3 do
        addSpot(lay, area.x + i * 50, area.y)
    end
    addColumns(lay, area.x, area.y + 100, 10, 5, 13)
    return lay
end

const GAME = {name: "Easy", key: "cardgame_test", deals: 500, deal: easyDeal, layout: easyLayout,
    texts: {fr: {help: ["Un"]}, en: {help: ["One"]}}}

## What starting the program again does, the store being all that is left.
func restart()
    openCardGame(GAME)
    settle()
end

func settle()
    for i = 1, 400 do          ## 52 cards go up one after the other
        advanceCardGame(0.05)
    end
end

func tapAt(r)
    pointerDown(1, r.x + r.w / 2, r.y + r.h / 2)
    pointerUp(1, r.x + r.w / 2, r.y + r.h / 2)
end

## Column `c`, touched on its last card.
func tapColumn(c)
    var view = session.view
    var home = view.homes()[view.table.piles[4 + c].cards.last()]
    tapAt(rectOf(home.x, home.y, view.layout.w, 10))
end

func stats()
    return book.entries[session.variant]
end

data.delete("cardgame_test.game")
data.delete("cardgame_test.scores")
usePatienceTexts(GAME.texts, "cardgame_test.language")
useCardMenu("cardgame_test.sound")

checkLanguages()
assert(i18n.languages[1] == "fr", "French is the default language")
for code in i18n.languages do
    setLanguage(code)
    assert(tr("deal")(77).find("77") <> nil and tr("moves")(1).find("1") <> nil and tr("moves")(55).find("55") <> nil, "{code}: the figures of the bar")
    assert(tr("dealHint")(32000).find("32000") <> nil, "{code}: the figure of the hint")
end
assert(clockText(0) == "0:00" and clockText(67.9) == "1:07" and clockText(3600 + 125) == "1:02:05", "the clock")

restart()
assert(isWhole(session.number, 1, 500) and session.screen == "game" and session.time == 0, "with nothing kept, a new deal, and the clock waits")
assert(data.get("cardgame_test.game") == nil, "a game that has not started is not kept")
newDeal(7)
assert(#session.view.glides == 52 and not areaChanged(cardArea), "the deal is animated: the first frame does not take its layout for that of another area")
settle()
session.view.play([{from: 5, to: 9, n: 1}])
assert(moveCount() == 1 and data.get("cardgame_test.game").number == 7, "a move is kept at once")
var before = table().text()
session.time = 41.5
saveSession()
restart()
assert(session.number == 7 and session.time >= 41.5 and moveCount() == 1, "the program goes on with the game it left")
assert(table().text() == before, "with every card in its place")

var kept = data.get("cardgame_test.game")
for damage in [{v: 9}, {number: 501}, {number: "7"}, {time: -1}, {past: "x"}] do
    var t = kept.copy()
    for key, value in damage do
        t[key] = value
    end
    data.set("cardgame_test.game", t)
    assert(keptSession() == nil, "a kept game with {damage} is not trusted")
end
data.set("cardgame_test.game", kept)
assert(keptSession() <> nil, "the same one, whole, is")

var time = session.time
advanceCardGame(0.5)
assert(session.time == time + 0.5, "the clock runs while a game is played")
advanceCardGame(3600)
assert(session.time == time + 1.5, "but not while the page was hidden")
var buttons = session.view.layout.buttons
tapAt(buttons.undo)
assert(moveCount() == 0 and #table().history.future == 1 and data.get("cardgame_test.game") <> nil, "undo, and what can be redone is kept too")
tapAt(buttons.redo)
assert(moveCount() == 1, "redo")
tapAt(buttons.menu)
time = session.time
advanceCardGame(0.5)
assert(session.screen == "options" and session.time == time, "the clock stops on the options")
cardGameKey("escape")
assert(session.screen == "game", "escape leaves them")
cardGameKey("u")
assert(moveCount() == 0, "a key undoes")
cardGameKey("r")

advanceCardGame(1)
assert(data.get("cardgame_test.game").time > 0, "the clock starts")
for i = 1, 60 do
    advanceCardGame(0.1)
end
assert(data.get("cardgame_test.game").time > session.time - KEEP_TIME - 0.2, "a player who thinks for long keeps the time")

## A card in the hand when a key opens the options goes back: nothing is played on a table that is not seen.
var home = session.view.homes()[table().piles[6].cards.last()]
pointerDown(1, home.x + 5, home.y + 5)
cardGameKey("m")
pointerUp(1, home.x + 5, home.y + 5)
advanceCardGame(0.1)
assert(moveCount() == 1 and session.view.held == nil, "a key takes the card from the hand")
cardGameKey("m")

climbing = true
var wins = stats().wins
tapColumn(5)
advanceCardGame(1)
advanceCardGame(1)
assert(session.view.following and not session.won, "they are on their way")
cardGameKey("u")
cardGameKey("r")
advanceCardGame(1)
advanceCardGame(1)
assert(session.view.following, "after undo and redo, they go on")
openCardGame(GAME)
assert(session.view.following and stats().losses == 0, "and after a restart, which loses nothing")
newDeal(session.number + 1)
assert(stats().wins == wins + 1 and stats().losses == 0 and moveCount() == 0 and not session.won, "a game left while they go up is won")
book.entries[1] = freshEntry(book)
settle()
climbing = false
session.view.play([{from: 5, to: 9, n: 1}])
advanceCardGame(1)
climbing = true

tapColumn(5)
while not session.won do
    advanceCardGame(0.05)
end
tapAt(endLayout().entries[1].rect)
cardGameKey("return")
assert(session.won and #session.view.glides > 0, "the panel cannot be pressed before it is seen")
settle()
assert(not session.stuck, "a game that is won is not a blocked one")
assert(session.won and stats().wins == 1 and stats().fewest == moveCount() and stats().fastest == math.ceil(session.time), "a win is counted, with its moves and its time")
assert(data.get("cardgame_test.game") == nil, "and is not gone on with")
time = session.time
advanceCardGame(0.5)
assert(session.time == time, "the clock stops")
var moves = moveCount()
tapAt(buttons.undo)
cardGameKey("u")
assert(session.won and moveCount() == moves, "a game that is won is not undone")
tapAt(endLayout().entries[1].rect)
settle()
assert(not session.won and moveCount() == 0 and stats().wins == 1 and stats().losses == 0, "a new game after a win loses nothing")
tapColumn(1)
settle()
assert(session.won and stats().wins == 2 and stats().fewest == 1, "the best takes the place of the last")
cardGameKey("n")
settle()
session.view.play([{from: 5, to: 9, n: 1}])
tapColumn(5)
settle()
assert(session.won and stats().wins == 3 and stats().fewest == 1, "and stays when a win is not so good")
cardGameKey("n")
settle()

climbing = false

var number = session.number
session.view.play([{from: 5, to: 9, n: 1}])
newDeal(number)
assert(stats().losses == 0 and moveCount() == 0, "the same deal again is not a loss")
newDeal(number % 500 + 1)
assert(stats().losses == 0, "nor is a deal that had not begun")
session.view.play([{from: 5, to: 9, n: 1}])
newDeal(number)
assert(stats().losses == 1 and stats().streak == 0 and stats().bestStreak == 3, "another deal is, when the game had begun")
restart()
assert(stats().losses == 1 and stats().wins == 3, "the statistics are kept")
assert(statisticLines()[2][2] == "3 (75 %)", "the share of the wins")

session.view.play([{from: 5, to: 9, n: 1}])
data.delete("cardgame_test.game")
restart()
assert(stats().losses == 1, "a game that is opened does not lose the one another game left on the table")

for size in [[320, 480], [390, 760], [667, 330], [1280, 720]] do
    W = size[1]
    H = size[2]
    CX = W / 2
    CY = H / 2
    SIZE = math.min(W, H)
    var pad = padLayout()
    var last = pad.keys.last()
    assert(#pad.keys == 12 and pad.back.y >= last.y + last.h and pad.back.y + pad.back.h <= H and pad.back.x >= 0, "the keys and the way back hold in {W} x {H}")
end
showScreen("deals")
assert(dealChosen() == session.number, "the deal in progress is shown first")
for key in ["0", "4", "2", "9", "1"] do
    cardGameKey(key)
end
assert(dealTyped == 429, "a digit that would go past the last deal is ignored, and so is a zero in front")
cardGameKey("backspace")
assert(dealTyped == nil, "and it is wiped")
var pad = padLayout()
tapAt(pad.keys[3])
tapAt(pad.keys[11])
tapAt(pad.keys[12])
assert(session.number == 30 and session.screen == "game", "3, 0, play")
showScreen("deals")
cardGameKey("0")
cardGameKey("return")
assert(session.number == 1, "there is no deal 0")

assert(not session.stuck, "there is something to play")
for pile in table().piles do
    pile.cards = pile.cards.filter(func(card) return rankOf(card) > 1 end)
end
table().piles[9].cards = [cardOf(13, 1)]
tableTold("undo")
assert(session.stuck, "with no ace and no empty column, nothing can be played")
settle()
assert(endShown(), "the panel says so")
session.view.play([{from: 9, to: 1, n: 1}])
assert(session.stuck == false and not endShown(), "one move is enough to go on")
session.view.undo()
assert(session.stuck and not endShown(), "the panel waits for the card to be back")
settle()
time = session.time
advanceCardGame(1)
assert(session.time == time, "the clock stops")
number = session.number
tapAt(endLayout().entries[2].rect)
settle()
assert(session.number == number and not session.stuck and #table().piles[5].cards == 13, "the same deal is dealt again")

data.delete("cardgame_test.game")
data.delete("cardgame_test.scores")
## A game with two variants: the choice waits for the next deal, and each has its statistics.
const TWO_WAYS = GAME.copy()
TWO_WAYS.key = "cardgame_test_2"
TWO_WAYS.variants = 2
TWO_WAYS.texts = {
    fr: {help: ["Un"], variantName: "Pioche", variants: ["une", "deux"]},
    en: {help: ["One"], variantName: "Stock", variants: ["one", "two"]}
}
global dealtBy = nil
TWO_WAYS.deal = func(number, variant)
    dealtBy = variant
    return easyDeal(number)
end
for name in ["game", "scores", "variant"] do
    data.delete("cardgame_test_2.{name}")
end

assert(#optionEntries() == 7 and #statisticLines() == 6, "a game with one way to play offers no choice")
usePatienceTexts(TWO_WAYS.texts, "cardgame_test.language")
setLanguage("en")
climbing = false
openCardGame(TWO_WAYS)
settle()
var same = session.number
assert(session.variant == 1 and dealtBy == 1 and optionEntries()[3].label == "Stock: one", "the first way is the default")
showScreen("options")
optionEntries()[3].toggle()
assert(session.variant == 2 and dealtBy == 2 and session.number == same and session.screen == "options", "a deal nobody has touched is dealt again by the new way")
session.view.play([{from: 5, to: 9, n: 1}])
optionEntries()[3].toggle()
assert(session.variant == 2 and session.chosen == 1 and optionEntries()[3].label == "Stock: one (next deal)", "a game in progress goes on as it began")
openCardGame(TWO_WAYS)
assert(session.number == same and session.variant == 2 and dealtBy == 2 and session.chosen == 1 and moveCount() == 1, "also when the program starts again")
newDeal(same)
assert(session.variant == 1 and stats().losses == 0, "the same number by another way is another game")
session.variant = 2
assert(stats().losses == 1 and statisticLines()[1][2] == "two", "and the one that was left is lost, in its own statistics")
data.set("cardgame_test_2.variant", 3)
data.delete("cardgame_test_2.game")
openCardGame(TWO_WAYS)
assert(#book.entries == 2 and book.entries[2].losses == 1 and stats().losses == 0, "both are read back when the program starts again")
assert(session.chosen == 1, "a choice that does not exist is not trusted")
session.view.play([{from: 5, to: 9, n: 1}])
var old = data.get("cardgame_test_2.game")
old.variant = nil
data.set("cardgame_test_2.game", old)
assert(keptSession().variant == 1, "a game kept before there was a choice is one of the first way")
old.variant = 3
data.set("cardgame_test_2.game", old)
assert(keptSession() == nil, "and one of a way that does not exist is not trusted")
for name in ["game", "scores", "variant"] do
    data.delete("cardgame_test_2.{name}")
end

print("cardgame: ALL GREEN")
