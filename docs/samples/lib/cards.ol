## Playing cards, for any game that uses them: what a card is, a deck, and the deals that have a number. A card is a whole number from 1, so that a pile is an array of
## numbers that goes through `data` as it is: 1 to 52 are the aces, the twos… up to the kings, four suits each, and a second deck goes on at 53.
## Imported with a path relative to the importing file, "../lib/cards.ol".

const DECK = 52
const CARD_RATIO = 1.45         ## the height of a card, in widths

enum Suit
    CLUBS, DIAMONDS, HEARTS, SPADES
end

func suitOf(card)
    return (card - 1) % 4 + 1
end

## 1 for an ace, 11, 12 and 13 for a jack, a queen and a king.
func rankOf(card)
    return (card - 1) % DECK // 4 + 1
end

## The card of a rank and a suit, in the first deck.
func cardOf(rank, suit)
    return (rank - 1) * 4 + suit
end

func isRed(card)
    var suit = suitOf(card)
    return suit == Suit.DIAMONDS or suit == Suit.HEARTS
end

## The cards of `decks` decks, in order.
func newDeck(decks = 1)
    var list = []
    for card = 1, DECK * decks do
        list.push(card)
    end
    return list
end

## The cards in the order in which the FreeCell of Windows deals its game `number`: a player can give a friend the number of a game, or
## look it up. Several decks are shuffled together in the same way. The arithmetic is that of the C library it was built with, and the order of the suits in `Suit` is the one it counts on.
func numberedDeal(number, decks = 1)
    var left = newDeck(decks)
    var order = []
    var seed = number
    for remaining = #left, 1, -1 do
        seed = (seed * 214013 + 2531011) & 0x7FFFFFFF
        var pick = (seed >> 16) % remaining + 1
        order.push(left[pick])
        left[pick] = left[remaining]
    end
    return order
end
