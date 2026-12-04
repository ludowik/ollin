## Whether an emulated machine runs at its real speed, and how much room it has left: a small indicator the emulators draw over their picture, in a corner,
## and only while the machine is running slow (it takes no room, and it goes away by itself once the machine keeps up again).
##
## Two numbers, measured over a second of the program: the SPEED (the machine's own time that went by, over the real time: 100% is the real machine, less is
## slow motion) and the MARGIN (the machine's time emulated per second of the processor's work: x2 means the emulation could run twice as fast as it must,
## x0.8 that it can only do four fifths of it). The margin counts the emulation alone (what `speedBegin` and `speedEnd` surround), not the drawing.

import "gamekit.ol"

const SPEED_WINDOW = 1.0        ## seconds of the program over which a reading is made
const SPEED_OK = 0.97           ## from this speed on the machine is taken for running at its real speed (green)
const SPEED_SHOW = 0.95         ## the indicator appears when a reading falls below this speed...
const SPEED_HIDE = 0.98         ## ...and goes away once a reading gets back to this one: the gap keeps it from blinking around a single threshold

global speedEmu = 0             ## the machine's time emulated in the reading being made, in seconds
global speedSpent = 0           ## the processor's time that took
global speedWall = 0            ## the real time that went by
global speedShown = nil         ## [speed, margin] of the last whole reading, or nil before the first
global speedAlarm = false       ## the last readings say the machine is slow: the indicator is drawn
global speedT0 = 0
global speedC0 = 0

func speedReset()
    speedEmu = 0
    speedSpent = 0
    speedWall = 0
    speedShown = nil
    speedAlarm = false
end

## One frame, measured: `emu` seconds of the machine were run in `spent` seconds of work, in a frame of `wall` seconds. A reading is closed once a
## second of frames is in.
func speedAdd(emu, spent, wall)
    speedEmu += emu
    speedSpent += spent
    speedWall += wall
    if speedWall >= SPEED_WINDOW then
        var margin = 99
        if speedSpent > 0 then
            margin = math.min(speedEmu / speedSpent, 99)
        end
        speedShown = [speedEmu / speedWall, margin]
        speedAlarm = speedShown[1] < SPEED_SHOW or (speedAlarm and speedShown[1] < SPEED_HIDE)
        speedEmu = 0
        speedSpent = 0
        speedWall = 0
    end
end

## Around what runs the machine, which has run for `cycles` more when `speedEnd` is called.
func speedBegin(cycles)
    speedT0 = cpuTime()
    speedC0 = cycles
end

func speedEnd(cycles, hz)
    speedAdd((cycles - speedC0) / hz, cpuTime() - speedT0, deltaTime)
end

## The reading as text, "speed 100%  margin x2.4", and in colour: green when the machine is at its real speed, orange when it is a little behind, red
## when it is clearly in slow motion.
func speedText()
    if speedShown == nil then
        return ""
    end
    var pct = math.floor(speedShown[1] * 100 + 0.5)
    var margin = math.floor(speedShown[2] * 10 + 0.5) / 10
    return "speed {pct}%  margin x{margin}"
end

func speedColor()
    if speedShown == nil or speedShown[1] >= SPEED_OK then
        return Color(0.4, 1, 0.5)
    end
    if speedShown[1] >= 0.75 then
        return Color(1, 0.75, 0.2)
    end
    return Color(1, 0.4, 0.35)
end

## Drawn with its right edge at `right`, at the top of the area, on a dark ground so that it reads over any picture; nothing while the machine keeps up.
func drawSpeed(right)
    if not speedAlarm then
        return
    end
    var text = speedText()
    gfx.push()
    gfx.fontSize(13)
    var tw = gfx.measureText(text)
    gfx.pop()
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.6))
    gfx.rect(right - tw - 12, 3, tw + 12, 20, 5)
    label(text, right - 6, 13, 13, speedColor(), "right")
end
