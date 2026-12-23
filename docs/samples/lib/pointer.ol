## The fingers and the mouse of a game that follows ONE pointer at a time (connect4, backgammon). The game defines pointerDown(id, x, y),
## pointerMove(id, x, y) and pointerUp(id, x, y) (all three, even if one does nothing), calls followPointers() in setup() and
## releaseLostPointer in update(), and keeps `pointerId` itself: it sets it when it takes a pointer and clears it when that one lifts. A finger also
## emulates the mouse, and touch.count() tells the two apart (it is already counted when the mouse callback runs), so each gesture is
## followed by the path that knows about every finger. The callbacks are installed by a function and not declared here: `mouse` is nil
## where there is no screen, and a test must be able to import this file; for the same reason the game's functions are called and never named as
## values, a value having to exist when the file is compiled. Imported with "../lib/pointer.ol".

global pointerId = nil      ## the finger or the mouse that is down: `id` can be 0, which is why it is compared and never tested

func followPointers()
    mouse.pressed = func(x, y)
        if touch.count() == 0 then
            pointerDown("mouse", x, y)
        end
    end
    mouse.moved = func(x, y)
        if touch.count() == 0 then
            pointerMove("mouse", x, y)
        end
    end
    mouse.released = func(x, y)
        if touch.count() == 0 then
            pointerUp("mouse", x, y)
        end
    end
    touch.pressed = func(id, x, y)
        pointerDown(id, x, y)
    end
    touch.moved = func(id, x, y)
        pointerMove(id, x, y)
    end
    touch.released = func(id, x, y)
        pointerUp(id, x, y)
    end
end

## A lift that was never seen must not leave the screen deaf to the next touch: with no finger and no button down, nobody holds the
## screen. Called every frame with what the engine says.
func releaseLostPointer(touches, mouseHeld)
    if pointerId <> nil and touches == 0 and not mouseHeld then
        pointerId = nil
    end
end
