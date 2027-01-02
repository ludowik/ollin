## The marble: a ball to roll to the end of courses hung in the sky, by leaning the world with a finger, the arrows or the phone itself.

import "screens.ol"
import "draw.ol"
import "sounds.ol"

func setup()
    gfx.canvas(W, H, "The marble")
    gfx.fitArea()
    loadProgress()
    restoreLanguage()
    if progress.tilt then
        motion.enable()
    end
    fitField(W, H)
    followPointers()
    sndClick = clickSound()
    buildSounds()
    buildScene()
    run = Run(progress.level)
end

func window.resized(w, h)
    fitField(w, h)
end

## Out of sight, nothing calls update() any more: the ball would go on rolling to the ear, and the phone is not held the same way when it comes back.
func window.hidden()
    if state == "play" then
        pauseRun()
    end
    forgetLevel()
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
