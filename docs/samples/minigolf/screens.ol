## How a stroke is aimed, with a finger, the mouse or the keys, with no drawing. The screens are those of ../lib/levelgame.ol.

import "play.ol"
import "texts.ol"
import "../lib/levelgame.ol"
import "../lib/joystick.ol"

const PULL = 130                ## how far a finger pulls for the strongest stroke, in the units of the screens
const PULL_LEAST = 12           ## a shorter pull is no stroke
const POWER_LEAST = 0.06
const TURN = 70                 ## what the keys do in a second: degrees, and a part of the strength
const MORE = 0.5
const AHEAD = -90               ## the angle of the way on, up the screen

global aim = {by: nil, angle: AHEAD, power: 0.0, x: 0, y: 0}        ## `by` is "finger" or "keys" while a stroke is being aimed

func pressAim(x, y)
    aim.by = "finger"
    aim.power = 0.0
    aim.x = x
    aim.y = y
end

## The ball goes the other way from the finger; the camera never turns, so that up the screen is always the same way.
func pullAim(x, y)
    var dx = (aim.x - x) / field.scale
    var dy = (aim.y - y) / field.scale
    var far = math.hypot(dx, dy)
    aim.power = if far < PULL_LEAST then 0.0 else math.clamp((far - PULL_LEAST) / (PULL - PULL_LEAST), POWER_LEAST, 1)
    if far > 0 then
        aim.angle = math.deg(math.atan2(dy, dx))
    end
end

func strikeAim()
    if aim.by <> nil and aim.power > 0 and run.ready() then
        run.strike(aim.angle, aim.power)
        aim.by = nil
    end
end

func forgetAim()
    if aim.by == "finger" then
        aim.by = nil
    end
end

func aimWithKeys(dt)
    var turn, more = arrowStick()
    if turn == 0 and more == 0 then
        return
    end
    if aim.by <> "keys" then
        aim.by = "keys"
        aim.power = math.max(aim.power, 0.4)
    end
    aim.angle += turn * TURN * dt
    aim.power = math.clamp(aim.power + more * MORE * dt, POWER_LEAST, 1)
end

func updateGame(dt)
    updateLevels(dt)
    if state <> "play" then
        return
    end
    aimWithKeys(dt)
    run.play(math.min(dt, 0.1))
    if run.over then
        finishLevel(run.strokes)
    end
end

## What golfers call it.
func scoreName()
    var over = lastResult - run.level.gold
    if lastResult == 1 then
        return tr("ace")
    end
    return if over >= -2 and over <= 1 then tr("names")[over + 3] else tr("won")
end

useLevels({
    levels: HOLES, key: "minigolf", most: STROKES_MAX,
    newRun: func(number)
        aim = {by: nil, angle: AHEAD, power: 0.0, x: 0, y: 0}
        return Hole(number)
    end,
    stars: starsFor, resultText: func(n) return tr("strokes")(n) end, playText: func() return tr("now")(run.strokes) end,
    playNote: func() return "{nameOfLevel(run.number)} - {tr("par")(run.level.gold)}" end, headline: scoreName,
    press: pressAim, move: pullAim,
    lift: func(x, y)
        pullAim(x, y)
        strikeAim()
    end,
    letGo: forgetAim,
    playKey: func(key)
        if key == "space" or key == "return" then
            strikeAim()
        end
    end
})
