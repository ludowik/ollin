## Klondike, the patience that most people call Solitaire: seven columns that hide their cards, a stock to turn, four goals. This folder only holds what is its own: the rules, the
## layout and the words; the rest is lib/cardgame.ol, as for FreeCell.

import "rules.ol"
import "layout.ol"
import "texts.ol"
import "../lib/cardgame.ol"

func setup()
    startCardGame({name: "Klondike", key: "klondike", deals: 32000, variants: #TURNED, deal: newKlondike, layout: klondikeLayout, texts: KLONDIKE_TEXTS})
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
