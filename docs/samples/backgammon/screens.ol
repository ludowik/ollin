## What a touch, a click and a key do on each screen of backgammon, with no drawing. The rectangles that decide what was hit are the ones the
## drawing uses (layout.ol). A touch acts when it goes down: a checker is chosen by touching its point, and sent where it can go by touching
## that point, or the tray for a checker borne off. The fingers and the mouse are followed one at a time (docs/samples/lib/pointer.ol).

import "play.ol"
import "../lib/pointer.ol"

func chooseLevel(i)
    levelIdx = math.clamp(i, 1, #LEVELS)
    mode = "computer"
    playSound(sndClick)
end

func chooseMode(m)
    mode = m
    playSound(sndClick)
end

func toggleFirst()
    humanFirst = not humanFirst
    playSound(sndClick)
end

## A press on the title.
func pressTitle(x, y)
    var lay = titleLay()
    if inRect(x, y, lay.modes[1]) then
        chooseMode("computer")
        return
    elseif inRect(x, y, lay.modes[2]) then
        chooseMode("two")
        return
    end
    for i, r in lay.levels do
        if inRect(x, y, r) then
            chooseLevel(i)
            return
        end
    end
    if inRect(x, y, lay.first) then
        if mode == "computer" then
            toggleFirst()
        end
    elseif lay.cont <> nil and inRect(x, y, lay.cont) then
        continueGame()
    elseif inRect(x, y, lay.start) then
        newGame()
    end
end

## A touch on a point, the bar or a tray during a turn that is the human's to play.
func touchBoard(lay, x, y)
    if phase == "pass" then
        skipPass()
        return
    end
    if phase <> "move" then
        return
    end
    var tray = trayAt(lay, x, y)
    var spot = pointAt(lay, x, y)
    var to = spot
    if tray <> nil then
        to = OFF
        spot = nil
        if tray <> who then
            return
        end
    end
    if to == nil then
        selected = nil
        return
    end
    if selected <> nil and destinations().has(to) then
        humanMove(selected, to)
    elseif spot <> nil and spot == selected then
        if destinations().has(OFF) then
            humanMove(selected, OFF)     ## the chosen checker touched again is borne off, when it can be
        else
            selected = nil
        end
    elseif spot == nil or not select(spot) then
        selected = nil
    end
end

## A press in a game.
func pressPlay(x, y)
    var lay = playLay()
    if inRect(x, y, lay.left) then
        takeBackMove()
    elseif inRect(x, y, lay.right) then
        goTitle()
    elseif inRect(x, y, lay.dice) then
        if not humanRoll() then
            skipPass()
        end
    elseif humansTurn() then
        touchBoard(lay, x, y)
    elseif phase == "pass" then
        skipPass()
    end
end

func pressOver(x, y)
    var lay = playLay()
    if inRect(x, y, lay.left) then
        newGame()
    elseif inRect(x, y, lay.right) then
        goTitle()
    end
end

## A finger, or the mouse, goes down at x, y. Only one at a time is followed; `id` can be 0, which is why it is compared and never tested.
func pointerDown(id, x, y)
    if pointerId <> nil then
        return
    end
    pointerId = id
    if state == "title" then
        pressTitle(x, y)
    elseif state == "play" then
        pressPlay(x, y)
    else
        pressOver(x, y)
    end
end

func pointerMove(id, x, y)
end

func pointerUp(id, x, y)
    if pointerId <> nil and pointerId == id then
        pointerId = nil
    end
end

func keyTitle(key)
    if key == "left" then
        chooseLevel(levelIdx - 1)
    elseif key == "right" then
        chooseLevel(levelIdx + 1)
    elseif key == "t" then
        chooseMode(mode == "two" and "computer" or "two")
    elseif key == "up" or key == "down" or key == "f" then
        if mode == "computer" then
            toggleFirst()
        end
    elseif key == "c" and resumable <> nil then
        continueGame()
    elseif key == "space" or key == "return" then
        newGame()
    end
end

func keyPlay(key)
    if key == "space" or key == "return" then
        if not humanRoll() then
            skipPass()
        end
    elseif key == "u" or key == "backspace" then
        takeBackMove()
    elseif key == "escape" or key == "m" then
        goTitle()
    end
end

func keyOver(key)
    if key == "space" or key == "return" then
        newGame()
    elseif key == "escape" or key == "m" then
        goTitle()
    end
end

func keyPressed(key)
    if state == "title" then
        keyTitle(key)
    elseif state == "play" then
        keyPlay(key)
    else
        keyOver(key)
    end
end
