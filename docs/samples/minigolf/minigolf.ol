## Mini-golf: nine holes with slopes, sand, ice, water and things that turn, each to be finished in as few strokes as possible. The stroke is pulled back with a finger, as on a rubber band.

import "screens.ol"
import "draw.ol"
import "sounds.ol"

func setup()
    gfx.canvas(W, H, "Mini-golf")
    setupLevels()
    buildSounds()
    buildScene()
end

func window.resized(w, h)
    fitField(w, h)
end

## Out of sight, nothing calls update() any more: the ball would go on rolling to the ear.
func window.hidden()
    if state == "play" then
        pauseRun()
    end
    rollSound(0, false)
end

func keyboard.pressed(key)
    keyPressed(key)
end

func update(dt)
    releaseLostPointer(touch.count(), mouse.isDown())
    updateGame(dt)
    rollSound(rollSpeed(run.ball), state == "play" and run.ball.grounded)
    playEvents(run.events)
    updateScene(dt)
    run.events.clear()                 ## once everyone who tells them has seen them
end

func draw()
    drawGame()
end
