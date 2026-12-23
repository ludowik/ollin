## Cards written as a player says them, for the tests of the card games: "AS" is the ace of spades, "TD" the ten of diamonds.

import "cards.ol"

const RANK_LETTERS = "A23456789TJQK"
const SUIT_LETTERS = "CDHS"

func letterIndex(letters, letter)
    var i = letters.find(letter)
    if letter == "" or i == nil then
        throw "no card is written with '{letter}'"
    end
    return i
end

## The cards of a text such as "JD 2D 9H", in its order; an empty text has none.
func cardsOf(text)
    var list = []
    for word in text.split(" ") do
        if word <> "" then
            list.push(cardOf(letterIndex(RANK_LETTERS, word.char(1)), letterIndex(SUIT_LETTERS, word.char(2))))
        end
    end
    return list
end

func namesOf(cards)
    return cards.map(func(card) return RANK_LETTERS.char(rankOf(card)) + SUIT_LETTERS.char(suitOf(card)) end).join(" ")
end
