## A Vectrex console in Ollin, work in progress: this file is the screen, the keyboard and the sound output; README.md says what the
## other files are, which ROMs it runs on and what is verified.

import "bus.ol"
import "beam.ol"
import "controls.ol"
import "../lib/psg.ol"
import "touchpad.ol"
import "session.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"

const BIOS_FILE = "bios.bin"

global audioOut = nil          ## the stream the chip's samples go to
global biosLoaded = false

## The console runs once it has its system ROM, a cartridge has been chosen and nothing has gone wrong.
func running()
    return biosLoaded and playing()
end

## Puts a cartridge in the slot and starts the console from power-on.
func startProgram(i)
    try
        powerOn(entries[i])
        quickOpen(entries[i][1])
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

const MAX_CYCLES_PER_FRAME = 100000

func setup()
    setupCanvas("Ollin Vectrex")
    loadBackdrop("menu.jpg")
    onActivate = startProgram
    snapshotSave = quickSave
    snapshotLoad = quickLoad
    biosLoaded = tryLoad(BIOS_FILE, loadBios)
    entries = menuEntries()
    audioOut = sound.stream(psgRate)
    audioOut.start()
    afterRun = func() psgFeed(audioOut) end
end

## Joystick 1 from the keyboard (the arrows, and A S D F for the four buttons) and from the touch pad: what the keyboard says wins on
## an axis it moves, a button is down if either holds it.
const BUTTON_KEYS = ["a", "s", "d", "f"]

func readControls()
    var x = 0
    var y = 0
    if keyboard.isDown("left") then
        x -= 128
    end
    if keyboard.isDown("right") then
        x += 127
    end
    if keyboard.isDown("down") then
        y -= 128
    end
    if keyboard.isDown("up") then
        y += 127
    end
    joystick(1, x <> 0 and x or stickX(), y <> 0 and y or stickY())
    for i = 1, #BUTTON_KEYS do
        button(1, i, keyboard.isDown(BUTTON_KEYS[i]) or buttonHeld(i))
    end
end

## The menu: one button a cartridge (../lib/choices.ol); while a game runs, small buttons in a corner, shown once the screen has been touched: MENU (the keyboard has
## M), and F9 and F8, which go back to a snapshot and keep one (the same keys of the keyboard, lib/quicksave.ol).
const TOUCH_BUTTONS = ["MENU", "F9", "F8"]

func touchButtonRect(n)
    return W - safeRight() - 78 - (n - 1) * 72, 10, 68, 32
end

## The button of the corner that a point is on, by its name, or nil.
func touchButtonAt(x, y)
    if not touchSeen then
        return nil
    end
    for n = 1, #TOUCH_BUTTONS do
        if inRect(x, y, rectOf(touchButtonRect(n))) then
            return TOUCH_BUTTONS[n]
        end
    end
    return nil
end

## A tap or a click: the menu and the errors have it, a game has the buttons of the corner.
func tap(x, y)
    if menuTap(x, y) then
        return
    end
    shellButton(touchButtonAt(x, y))
end

func mouse.pressed(x, y)
    tap(x, y)
end

func keyboard.pressed(key)
    if not menuKey(key, ["m", "escape"]) and running() then
        snapshotKey(key)
    end
end

func touch.pressed(id, x, y)
    touchSeen = true
    if inMenu or problem <> nil or touchButtonAt(x, y) <> nil then
        tap(x, y)
    else
        padPressed(id, x, y)
    end
end

func touch.moved(id, x, y)
    padMoved(id, x, y)
end

func touch.released(id, x, y)
    padReleased(id)
end

func update()
    if not running() then
        speedReset()
        return
    end
    readControls()
    runMachine(frameBudget(MAX_CYCLES_PER_FRAME))
end

## The picture's place: the largest 33 x 41 rectangle the area holds, centred, or at the top while the touch controls need the room below.
func screenRect()
    var w = math.min(W, H * SCREEN_W / SCREEN_H)
    var h = w * SCREEN_H / SCREEN_W
    var y = (H - h) / 2
    if touchSeen and H - h >= 150 then
        y = 0
    end
    return (W - w) / 2, y, w, h
end

## One grey for each brightness a line can have (1 to 127), built once: a colour is an object, and a frame draws hundreds of lines.
global lineColors = []
for b = 0, 127 do
    lineColors.push(Color(b / 127))
end

## A dot (a line that has no length: a shot of the ship in Fortress of Narzod) is a round spot, as wide as DOT_WIDTH of the picture, and at least 1.5 pixels in radius. A glow under
## every short line was tried and removed: it made the letters of the score a white smear.
const DOT_WIDTH = 0.0033

## One line of the beam, `level` being its brightness (1 to 127).
func drawLine(ln, level, cx, cy, k, dotRadius)
    var x0 = cx + ln[1] * k
    var y0 = cy - ln[2] * k
    var x1 = cx + ln[3] * k
    var y1 = cy - ln[4] * k
    if x0 == x1 and y0 == y1 then
        gfx.noStroke()
        gfx.fill(lineColors[level + 1])
        gfx.circle(x0, y0, dotRadius)
    else
        gfx.stroke(lineColors[level + 1])
        gfx.line(x0, y0, x1, y1)
    end
end

func drawBeam()
    var left, top, w, h = screenRect()
    var k = w / SCREEN_W
    var dotRadius = math.max(1.5, w * DOT_WIDTH)
    var cx = left + w / 2
    var cy = top + h / 2
    var alive = beamTime - PERSISTENCE      ## a line that ended after this is still in the picture, and is drawn at full brightness below: its ghost would only be drawn under it
    gfx.strokeSize(2)
    for g in beamGhosts do
        var factor = ghostFactor(beamTime - g[1])
        for ln in g[2] do
            if ln[6] < alive then
                drawLine(ln, math.floor(ln[5] * factor), cx, cy, k, dotRadius)
            end
        end
    end
    for ln in beamLines do
        drawLine(ln, ln[5], cx, cy, k, dotRadius)
    end
    ghostsKeep()
end

func draw()
    gfx.clear(palette.BLACK)
    if running() then
        drawBeam()
        drawPad()
        if touchSeen then
            ## Under the buttons, which take half the width of a phone.
            var x, y, w, h = touchButtonRect(#TOUCH_BUTTONS)
            drawOverPicture(y + h, W - x)
            for n = 1, #TOUCH_BUTTONS do
                var x, y, w, h = touchButtonRect(n)
                gfx.strokeSize(1)
                gfx.fill(Color(0.08))
                gfx.stroke(Color(0.5))
                gfx.rect(x, y, w, h, 8)
                gfx.noStroke()
                label(TOUCH_BUTTONS[n], x + w / 2, y + h / 2, 14, Color(0.75), "center")
            end
        else
            var left, top = screenRect()
            drawOverPicture(top)
            if elapsedTime < 8 then
                label("arrows and A S D F, or touch the screen; M is the menu", CX, H - 16, 13, Color(1, 0.5), "center")
            end
        end
        return
    end
    if biosLoaded and problem == nil then
        drawMenu("OLLIN VECTREX")
        return
    end
    label("OLLIN VECTREX", CX, 90, 32, palette.WHITE, "center")
    label("system ROM ({BIOS_FILE}): {biosLoaded and "loaded" or "not found"}", CX, 230, 18, biosLoaded and palette.GREEN or palette.ORANGE, "center")
    if problem <> nil then
        label("{problem}", CX, 330, 14, palette.RED, "center")
        label("press M or touch the screen for the menu", CX, 380, 14, palette.GRAY, "center")
    end
end
