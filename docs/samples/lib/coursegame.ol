## What a game of levels (levelgame.ol) on a course (course.ol) does at each picture, and when it goes out of sight. Its entry file relays update and window.hidden to updateCourse and
## hideCourse; the game defines updateGame(dt), which plays, and updateScene(dt), which moves what is only seen. Imported with "../lib/coursegame.ol".

import "levelgame.ol"
import "coursedraw.ol"
import "coursesounds.ol"

func updateCourse(dt)
    releaseLostPointer(touch.count(), mouse.isDown())
    updateGame(dt)
    rollSound(rollSpeed(run.ball), state == "play" and run.ball.grounded)
    playEvents(run.events)
    if state == "play" then
        rollBall(run.ball, dt)
    end
    updateScene(dt)
    run.events.clear()                 ## once everyone who tells them has seen them
end

## Out of sight, nothing calls update() any more: the ball would go on rolling to the ear.
func hideCourse()
    if state == "play" then
        pauseRun()
    end
    rollSound(0, false)
end
