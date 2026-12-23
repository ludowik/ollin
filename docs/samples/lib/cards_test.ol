## Playing cards and the numbered deals (docs/samples/lib/cards.ol).

import "cards.ol"
import "cards_testlib.ol"

## ── A card ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
var deck = newDeck()
assert(#deck == 52 and deck[1] == 1 and deck[52] == 52, "a deck has 52 cards, from 1")
assert(rankOf(1) == 1 and rankOf(4) == 1 and rankOf(5) == 2 and rankOf(52) == 13, "four cards a rank")
assert(suitOf(1) == Suit.CLUBS and suitOf(4) == Suit.SPADES and suitOf(5) == Suit.CLUBS, "the suits follow one another")
for card in deck do
    assert(cardOf(rankOf(card), suitOf(card)) == card, "a rank and a suit give the card back")
end
assert(namesOf([1, 2, 3, 4, 40, 52]) == "AC AD AH AS TS KS", "written as a player says them")
assert(cardsOf("TS").join() == "40" and #cardsOf("") == 0, "and read back")
var reds = deck.filter(isRed)
assert(#reds == 26 and reds.map(suitOf).filter(func(s) return s == Suit.CLUBS or s == Suit.SPADES end).len() == 0, "half of a deck is red: diamonds and hearts")

## ── Two decks ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
var double = newDeck(2)
assert(#double == 104 and double[104] == 104)
assert(rankOf(53) == 1 and suitOf(53) == Suit.CLUBS and rankOf(104) == 13 and suitOf(104) == Suit.SPADES, "the second deck has the same cards as the first")

## ── The numbered deals ───────────────────────────────────────────────────────────────────────────────────────────────────────────
## The two deals that are published everywhere the algorithm is, row by row.
assert(namesOf(numberedDeal(1)) == "JD 2D 9H JC 5D 7H 7C 5H KD KC 9S 5S AD QC KH 3H 2S KS 9D QD JS AS AH 3C 4C 5C TS QH 4H AC 4D 7S "
    + "3S TD 4S TH 8H 2C JH 7D 6D 8S 8D QS 6C 3D 8C TC 6S 9C 2H 6H", "deal 1")
assert(namesOf(numberedDeal(617)) == "7D AD 5C 3S 5S 8C 2D AH TD 7S QD AC 6D 8H AS KH TH QC 3H 9D 6S 8D 3D TC KD 5H 9S 3C 8S 7H 4D JS "
    + "4C QS 9C 9H 7C 6H 2C 2S 4S TS 2H 5D JC 6C JH QH JD KS KC 4H", "deal 617")
for number in [1, 11982, 32000, 1000000] do
    assert(numberedDeal(number).sort().join() == deck.join(), "every card is dealt once")
end

var two = numberedDeal(617, 2)
assert(#two == 2 * DECK and two.join() == numberedDeal(617, 2).join() and two.copy().sort().join() == newDeck(2).join(), "two decks: every card once, always in the same order")

print("cards: ALL GREEN")
