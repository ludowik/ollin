## The marble: a ball to roll to the end of courses hung in the sky, by leaning the world with a finger, the arrows or the phone itself.

import "screens.ol"
import "draw.ol"
import "sounds.ol"
import "../lib/coursegame.ol"

func setup()
    gfx.canvas(W, H, "The marble")
    setupLevels()
    if progress.tilt then
        motion.enable()
    end
    buildSounds()
    buildScene()
end

func window.resized(w, h)
    fitField(w, h)
end

## The phone is not held the same way when the game comes back.
func window.hidden()
    hideCourse()
    forgetLevel()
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
