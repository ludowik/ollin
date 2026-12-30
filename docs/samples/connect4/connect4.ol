## Connect Four against the computer, between two people on the same screen, or the computer against itself: drop discs in a grid of seven columns by six rows, and be the first to line up four. The computer
## looks ahead with a search that picks the best of what it sees, to a depth that sets the level; the rest is lib/duelgame.ol, as for tic-tac-toe.

import "play.ol"
import "draw.ol"
import "../lib/duelgame.ol"

func setup()
    startDuel("Connect Four")
end

func window.resized(w, h)
    fitField(w, h)
end

func keyboard.pressed(key)
    keyPressed(key)
end

func update(dt)
    updateDuel(dt)
end

func draw()
    drawDuel()
end
