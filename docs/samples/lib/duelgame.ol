## A whole game of lib/duel.ol around its rules, its words and its board. The entry file calls startDuel in setup() and relays window.resized, update, draw and
## keyboard.pressed to fitField, updateDuel, drawDuel and keyPressed (connect4/connect4.ol is an example). Besides what those files ask for, the game defines buildSounds(),
## which makes sndPlace and sndLand.

import "dueldraw.ol"
import "dueltexts.ol"

## `least` is the height of the lowest field that the game's screens fit in.
func startDuel(name, least)
    gfx.canvas(W, H, name)
    gfx.fitArea()
    duel.leastHeight = least
    fitField(window.width, window.height)
    followPointers()
    restoreLanguage()
    loadBook(book)
    loadGame()
    buildDuelSounds()
    buildSounds()
end

## The field for an area of w x h pixels.
func fitField(w, h)
    viewH = fieldHeight(w, h, duel.leastHeight)
    gfx.viewport(VIEW_W, viewH)
end

func updateDuel(dt)
    releaseLostPointer(touch.count(), mouse.isDown())
    updateFrame(dt)
end
