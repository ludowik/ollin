## What a touch, a click and a key do on each screen, and what leans the world, with no drawing. The rectangles that decide what was hit are the ones the drawing uses.

import "progress.ol"
import "texts.ol"
import "../lib/area.ol"
import "../lib/gamekit.ol"
import "../lib/helppage.ol"
import "../lib/joystick.ol"
import "../lib/languagekeys.ol"
import "../lib/pointer.ol"
import "../lib/tilt.ol"

const FIELD = 400               ## the shorter side of the area in the units the screens are laid out in
const TITLE_W = 380
const TITLE_H = 378
const PER_ROW = 5
const LEAN_RATE = 12.0          ## how fast the world follows the keys
const LEVEL_WAIT = 1.0          ## how long the ball waits, at a start, for the phone to be level again
const WON_WAIT = 0.6            ## the finger that was steering does not press a button of the panel that comes up under it

global state = "title"          ## title, play, pause or won
global run = nil                ## the game, or on the title the level that is shown behind
global lean = {x: 0.0, z: 0.0}  ## what the world leans by, from -1 to 1 each way
global field = {scale: 1, x: 0, y: 0, w: FIELD, h: FIELD}
global pad = Joystick()
global rollTilt = Tilt(18, 1.5)
global pitchTilt = Tilt(18, 1.5)
global levelWait = 0.0          ## what is left of LEVEL_WAIT
global isRecord = false
global wonFor = 0.0
global sndClick = nil

pad.floating = true
rollTilt.recentre()
pitchTilt.recentre()

## The field the screens are laid out in, for an area of w by h pixels, clear of what the device cuts off.
func fitField(w, h)
    var availW = w - safeLeft() - safeRight()
    var availH = h - safeTop() - safeBottom()
    var s = math.max(math.min(availW, availH) / FIELD, 0.01)
    field = {scale: s, x: safeLeft(), y: safeTop(), w: availW / s, h: availH / s}
    pad.radiusFrac = 70 * s / math.max(h, 1)
end

func titleLayout()
    var x = (field.w - TITLE_W) / 2
    var y = (field.h - TITLE_H) / 2
    var lay = {panel: rectOf(x - 8, y - 6, TITLE_W + 16, TITLE_H + 12), titleY: y + 20, levels: []}
    y += 44
    for i = 0, (#LEVELS - 1) // PER_ROW do
        lay.levels = lay.levels.concat(rowOf(x, y + i * 62, TITLE_W, 54, PER_ROW, 8))
    end
    lay.levels = firstOf(lay.levels, #LEVELS)
    lay.nameY = y + 136
    lay.goalsY = y + 158
    lay.bestY = y + 178
    lay.controls = rowOf(x, y + 194, TITLE_W, 40, 2, 8)
    var halves = rowOf(x, y + 242, TITLE_W, 40, 2, 8)
    lay.languages = rowOf(x, y + 242, halves[1].w, 40, 2, 8)
    lay.help = halves[2]
    lay.play = rectOf(x, y + 290, TITLE_W, 44)
    return lay
end

## The panel of a pause or of a finish: its buttons under its lines.
func panelLayout()
    var n = #panelActions()
    var pw = 280
    var top = if state == "won" then 128 else 60
    var ph = top + n * 54 + 8
    var x = (field.w - pw) / 2
    var y = (field.h - ph) / 2
    var lay = {panel: rectOf(x, y, pw, ph), headY: y + 30, starsY: y + 66, timeY: y + 104, buttons: []}
    for i = 1, n do
        lay.buttons.push(rectOf(x + 16, y + top + (i - 1) * 54, pw - 32, 46))
    end
    return lay
end

func pauseButton()
    return rectOf(10, 10, 44, 44)
end

## The buttons of the panel, from the top: [the key of its text, what it does].
func panelActions()
    if state == "pause" then
        return [["resume", resumeRun], ["again", startRun], ["levels", goTitle]]
    end
    var list = [["again", startRun], ["levels", goTitle]]
    return if run.number < #LEVELS then [["next", nextRun]].concat(list) else list
end

## Whether the way the phone is held leans the world; the finger does otherwise.
func tiltOn()
    return progress.tilt and motion.state() == "on"
end

## What the title says of the level that is chosen, after what keeps the phone from being tilted.
func bestText()
    var number = progress.level
    var sensor = if progress.tilt then motion.state() else "on"
    if sensor == "unsupported" then
        return tr("noSensor")
    elseif sensor == "denied" then
        return tr("denied")
    elseif not isOpen(number) then
        return tr("locked")
    end
    var best = progress.best[number]
    return if best > 0 then tr("best")(timeText(best)) else tr("noBest")
end

func chooseLevel(number)
    progress.level = number
    run = Run(number)
    saveProgress()
    playSound(sndClick)
end

func chooseControl(tilt)
    progress.tilt = tilt
    if tilt then
        motion.enable()
    end
    saveProgress()
    playSound(sndClick)
end

func goTitle()
    state = "title"
    run = Run(progress.level)
    playSound(sndClick)
end

func startRun()
    if not isOpen(progress.level) then
        return
    end
    run = Run(progress.level)
    resumeRun()
end

func resumeRun()
    state = "play"
    lean.x = 0.0
    lean.z = 0.0
    rollTilt.steer = 0.0
    pitchTilt.steer = 0.0
    levelWait = LEVEL_WAIT
    playSound(sndClick)
end

func nextRun()
    progress.level = run.number + 1
    saveProgress()
    startRun()
end

func dropPointer()
    pad.release()
    pointerId = nil
end

func pauseRun()
    state = "pause"
    dropPointer()
end

func pressPause()
    pauseRun()
    playSound(sndClick)
end

func pressTitle(x, y)
    var lay = titleLayout()
    if pressRows([[lay.levels, chooseLevel], [lay.controls, func(i) chooseControl(i == 2) end], [lay.languages, func(i) pickLanguage(i18n.languages[i], sndClick) end]], x, y) then
        return
    end
    if inRect(x, y, lay.help) then
        openHelp(sndClick)
    elseif inRect(x, y, lay.play) then
        startRun()
    end
end

## A pointer goes down at a point of the area, in pixels.
func pointerDown(id, x, y)
    var fx = (x - field.x) / field.scale
    var fy = (y - field.y) / field.scale
    if helpOpen then
        closeHelp(sndClick)
    elseif state == "title" then
        pressTitle(fx, fy)
    elseif state == "play" then
        if inRect(fx, fy, pauseButton()) then
            pressPause()
        elseif pointerId == nil then
            pointerId = id
            pad.press(x, y)
        end
    elseif state == "pause" or wonFor > WON_WAIT then
        var i = rectIndexAt(panelLayout().buttons, fx, fy)
        if i <> nil then
            panelActions()[i][2]()
        end
    end
end

func pointerMove(id, x, y)
    if pointerId == id then
        pad.move(x, y)
    end
end

func pointerUp(id, x, y)
    if pointerId == id then
        dropPointer()
    end
end

func keyTitle(key)
    var moves = {left: -1, right: 1, up: -PER_ROW, down: PER_ROW}
    if moves.has(key) then
        var to = progress.level + moves[key]
        if to >= 1 and to <= #LEVELS then
            chooseLevel(to)
        end
    elseif key == "t" then
        chooseControl(not progress.tilt)
    elseif key == "l" then
        pickLanguage(nextLanguage(), sndClick)
    elseif key == "h" then
        openHelp(sndClick)
    elseif key == "space" or key == "return" then
        startRun()
    end
end

func keyPressed(key)
    if helpOpen then
        closeHelp(sndClick)
    elseif state == "title" then
        keyTitle(key)
    elseif key == "r" then
        startRun()
    elseif state == "play" then
        if key == "p" or key == "escape" then
            pressPause()
        end
    elseif key == "escape" or key == "m" then
        goTitle()
    elseif key == "space" or key == "return" or key == "p" then
        panelActions()[1][2]()
    end
end

## The way the phone is held at its first answer from now on is level: iOS may ask for the sensors at the very tap that starts a run.
func forgetLevel()
    rollTilt.recentre()
    pitchTilt.recentre()
end

## Whether the phone leans the world. At a start it is often still leaning from the run before, and the way it is then must not be taken for level, or the ball would roll off once it is held
## flat: the ball waits for it. A phone that does not come back is held in another way, which is level from then on.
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
    wonFor = if state == "won" then wonFor + dt else 0.0
    if pointerId == nil then
        pad.release()                  ## its lift may have been missed (releaseLostPointer)
    end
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
    if state <> "play" then
        return
    end
    run.update(math.min(dt, 0.1), lean.x, lean.z)
    if run.over then
        state = "won"
        isRecord = countTime(run.number, run.time)
        dropPointer()
    end
end
