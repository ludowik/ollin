## Tic-tac-toe against the computer or between two people on the same screen, or the computer against itself: the game is searched to its end, and a level is how often the computer plays at random instead. The rest is
## lib/duelgame.ol, as for Connect Four.

import "play.ol"
import "draw.ol"
import "../lib/duelgame.ol"

func setup()
    startDuel("Tic-tac-toe")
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
