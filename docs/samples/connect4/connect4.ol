## Connect Four against the computer: drop discs in a grid of seven columns by six rows, and be the first to line up four. The computer
## looks ahead with a search that picks the best of what it sees, to a depth that sets the level; the game in progress and the scores are
## kept between two runs.

import "play.ol"
import "screens.ol"
import "draw.ol"

func setup()
    gfx.canvas(W, H, "Connect Four")
    gfx.fitArea()
    fitView(window.width, window.height)
    followPointers()
    restoreLanguage()
    loadBook(book)
    loadGame()
    buildSounds()
end

## The field for an area of w x h pixels.
func fitView(w, h)
    viewH = viewHeight(w, h)
    gfx.viewport(VIEW_W, viewH)
end

func window.resized(w, h)
    fitView(w, h)
    gfx.redraw()                ## a page drawn once (lib/helppage.ol) is laid out for a size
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
