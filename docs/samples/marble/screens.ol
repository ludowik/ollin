## What leans the world of the marble: a finger, the arrows or the phone, with no drawing. The screens are those of ../lib/levelgame.ol.

import "play.ol"
import "texts.ol"
import "../lib/levelgame.ol"
import "../lib/joystick.ol"
import "../lib/tilt.ol"

const LEAN_RATE = 12.0          ## how fast the world follows the keys
const LEVEL_WAIT = 1.0          ## how long the run waits, when it begins or goes on, for the phone to be level again
const PAD = 70                  ## how far a finger slides for the full tilt, in the units of the screens

global lean = {x: 0.0, z: 0.0}  ## what the world leans by, from -1 to 1 each way
global pad = Joystick()
global rollTilt = Tilt(18, 1.5)
global pitchTilt = Tilt(18, 1.5)
global levelWait = 0.0          ## what is left of LEVEL_WAIT

pad.floating = true
rollTilt.recentre()
pitchTilt.recentre()

## Whether the way the phone is held leans the world; the finger does otherwise.
func tiltOn()
    return progress.tilt and motion.state() == "on"
end

func chooseControl(i)
    progress.tilt = i == 2
    if progress.tilt then
        motion.enable()
    end
    saveProgress()
    playSound(sndClick)
end

func forgetLean()
    lean.x = 0.0
    lean.z = 0.0
    rollTilt.steer = 0.0
    pitchTilt.steer = 0.0
    levelWait = LEVEL_WAIT
end

## The way the phone is held at its first answer from now on is level: iOS may ask for the sensors at the very tap that starts a run.
func forgetLevel()
    rollTilt.recentre()
    pitchTilt.recentre()
end

## Whether the phone leans the world. At a start it is often still leaning from the run before, and the way it is then must not be taken for level, or the ball would roll off once it is held
## flat: the run waits for it. A phone that does not come back is held in another way, which is level from then on.
func phoneReady(dt, roll, pitch)
    if levelWait > 0 and not (rollTilt.isLevel(roll) and pitchTilt.isLevel(pitch)) then
        levelWait -= dt
        if levelWait <= 0 then
            forgetLevel()
        end
        return false
    end
    levelWait = 0.0
    return true
end

## What the world has to lean by now, from the keys, the finger and the phone.
func wantedLean(dt)
    var x, up = arrowStick()
    x += pad.steer()
    var z = -up - pad.throttle()
    if tiltOn() then
        var roll, pitch = motion.tilt()
        if phoneReady(dt, roll, pitch) then
            x += rollTilt.update(dt, roll)
            z -= pitchTilt.update(dt, pitch)
        end
    end
    ## A diagonal is no steeper than a straight line.
    var most = math.max(math.hypot(x, z), 1)
    return x / most, z / most
end

func updateGame(dt)
    updateLevels(dt)
    var x, z = 0.0, 0.0
    if state == "play" then
        x, z = wantedLean(dt)
    elseif state == "title" and tiltOn() then
        var roll, pitch = motion.tilt()
        rollTilt.follow(dt, roll)
        pitchTilt.follow(dt, pitch)
    end
    lean.x = math.approach(lean.x, x, LEAN_RATE, dt)
    lean.z = math.approach(lean.z, z, LEAN_RATE, dt)
    if state <> "play" or (tiltOn() and levelWait > 0) then
        return
    end
    run.update(math.min(dt, 0.1), lean.x, lean.z)
    if run.over then
        finishLevel(run.time)
    end
end

## What the title has to say of the sensors, when the phone is to be tilted.
func sensorNotice()
    var sensor = if progress.tilt then motion.state() else "on"
    return if sensor == "unsupported" then tr("noSensor") elseif sensor == "denied" then tr("denied") else nil
end

func starsOfTime(level, time)
    return starsFor(level, tenthsOf(time) / 10)
end

useLevels({
    levels: LEVELS, key: "marble", most: TIME_MAX, fresh: {tilt: false}, valid: func(t) return isBool(t.tilt) end,
    newRun: func(number) return Run(number) end, stars: starsOfTime, resultText: timeText, playText: func() return timeText(run.time) end, notice: sensorNotice, onPlay: forgetLean,
    press: func(x, y)
        pad.radiusFrac = PAD * field.scale / H
        pad.press(x, y)
    end,
    move: func(x, y) pad.move(x, y) end,
    letGo: func() pad.release() end,
    titleKey: func(key)
        if key == "t" then
            chooseControl(if progress.tilt then 1 else 2)
        end
        return key == "t"
    end,
    controls: ["finger", "phone"], controlOn: func() return if progress.tilt then 2 else 1 end, chooseControl: chooseControl
})
