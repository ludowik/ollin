## Mini-golf: nine holes with slopes, sand, ice, water and things that turn, each to be finished in as few strokes as possible. The stroke is pulled back with a finger, as on a rubber band.

import "screens.ol"
import "draw.ol"
import "sounds.ol"
import "../lib/coursegame.ol"

func setup()
    gfx.canvas(W, H, "Mini-golf")
    setupLevels()
    buildSounds()
    buildScene()
end

func window.resized(w, h)
    fitField(w, h)
end

func window.hidden()
    hideCourse()
end

func keyboard.pressed(key)
    keyPressed(key)
end

func update(dt)
    updateCourse(dt)
end

func draw()
    drawGame()
end
