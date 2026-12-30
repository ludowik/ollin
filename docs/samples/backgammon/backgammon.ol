## Backgammon against the computer, between two people at one screen, or the computer against itself: throw the dice, play your checkers round the board and bear them
## off before the other side does. The computer looks at every way of playing a roll and picks the position it likes best; the game in
## progress and the scores are kept between two runs.

import "layout.ol"
import "texts.ol"
import "scores.ol"
import "save.ol"
import "sounds.ol"
import "play.ol"
import "screens.ol"
import "draw.ol"

func setup()
    gfx.canvas(W, H, "Backgammon")
    gfx.fitArea()
    fitView(window.width, window.height)
    followPointers()
    restoreLanguage()
    loadBook(book)
    buildSounds()
    resumeKept()
end

## The field for an area of w x h pixels.
func fitView(w, h)
    viewH = viewHeight(w, h)
    gfx.viewport(VIEW_W, viewH)
end

func window.resized(w, h)
    fitView(w, h)
end

func keyboard.pressed(key)
    keyPressed(key)
end

func update(dt)
    releaseLostPointer(touch.count(), mouse.isDown())
    updateFrame(dt)
end

func draw()
    drawScreen()
end
