## FreeCell: bring the 52 cards to the four goals, by suit and from the ace, with four free cells to put cards aside. Nearly every deal can be won, and each has a number, the one
## it has in the FreeCell of Windows. This folder only holds what is its own: the rules, the layout and the words; the rest is lib/cardgame.ol, which other patience games can use.

import "rules.ol"
import "layout.ol"
import "texts.ol"
import "../lib/cardgame.ol"

func setup()
    startCardGame({name: "FreeCell", key: "freecell", deals: 32000, deal: newFreecell, layout: freecellLayout, texts: FREECELL_TEXTS})
end

func update(dt)
    updateCardGame(dt)
end

func draw()
    drawCardGame()
end

func keyboard.pressed(key)
    cardGameKey(key)
end
