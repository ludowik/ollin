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
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

const MAX_CYCLES_PER_FRAME = 100000

func setup()
    setupCanvas("Ollin Vectrex")
    onActivate = startProgram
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

## The menu: one button a cartridge (../lib/choices.ol); while a game runs, a small MENU button in a corner, which is shown once the screen has
## been touched (the keyboard has M).
func menuButtonRect()
    return W - 78, 10, 68, 32
end

func onMenuButton(x, y)
    return touchSeen and inRect(x, y, rectOf(menuButtonRect()))
end

## A tap or a click: the menu and the errors have it, a game has the button that leaves it.
func tap(x, y)
    if not menuTap(x, y) and onMenuButton(x, y) then
        backToMenu()
    end
end

func mouse.pressed(x, y)
    tap(x, y)
end

func keyboard.pressed(key)
    menuKey(key, ["m", "escape"])
end

func touch.pressed(id, x, y)
    touchSeen = true
    if inMenu or problem <> nil or onMenuButton(x, y) then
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

## The beam is a spot of light with a size and a glow, not a line a pixel wide. A long line hides that; a shot, a spark or a letter is a few units of beam, and
## drawn as a thin grey line it is nearly invisible (the shots of Fortress of Narzod are stars of 200 to 300 units, about 4 pixels). A line shorter than GLOW_PX on the
## screen gets a soft disc under it, and everything is drawn additively, as light is: the glows of the lines of a star add up to the dim round spot a screen shows.
const GLOW_SCREEN = 525         ## the width of the picture, in pixels, that the sizes below are for: on a larger screen they grow with it
const GLOW_PX = 6
const GLOW_RADIUS = 4
const DOT_RADIUS = 2.5          ## the bright core of a dot (a line that has no length)
const GLOW_SHARE = 0.5         ## the brightness of the glow, as a part of the brightness of the line
global glowColors = []
for b = 0, 127 do
    glowColors.push(Color(b / 127 * GLOW_SHARE))
end

## One line of the beam, `level` being its brightness (1 to 127).
func drawLine(ln, level, cx, cy, k, scale)
    var x0 = cx + ln[1] * k
    var y0 = cy - ln[2] * k
    var x1 = cx + ln[3] * k
    var y1 = cy - ln[4] * k
    var length = math.abs(x1 - x0) + math.abs(y1 - y0)
    if length < GLOW_PX * scale then
        gfx.noStroke()
        gfx.fill(glowColors[level + 1])
        gfx.circle((x0 + x1) / 2, (y0 + y1) / 2, GLOW_RADIUS * scale)
    end
    if length < 1 then
        gfx.noStroke()
        gfx.fill(lineColors[level + 1])
        gfx.circle(x0, y0, DOT_RADIUS * scale)
    else
        gfx.stroke(lineColors[level + 1])
        gfx.line(x0, y0, x1, y1)
    end
end

func drawBeam()
    var left, top, w, h = screenRect()
    var k = w / SCREEN_W
    var scale = math.max(1, w / GLOW_SCREEN)
    var cx = left + w / 2
    var cy = top + h / 2
    gfx.blendMode("add")
    gfx.strokeSize(2)
    for g in beamGhosts do
        var factor = ghostFactor(beamTime - g[1])
        for ln in g[2] do
            drawLine(ln, math.floor(ln[5] * factor), cx, cy, k, scale)
        end
    end
    for ln in beamLines do
        drawLine(ln, ln[5], cx, cy, k, scale)
    end
    ghostsKeep()
end

func draw()
    gfx.clear(palette.BLACK)
    if running() then
        drawBeam()
        drawPad()
        drawSpeed(touchSeen and W - 84 or W - 4)
        if touchSeen then
            var x, y, w, h = menuButtonRect()
            gfx.strokeSize(1)
            gfx.fill(Color(0.08))
            gfx.stroke(Color(0.5))
            gfx.rect(x, y, w, h, 8)
            gfx.noStroke()
            label("MENU", x + w / 2, y + h / 2, 14, Color(0.75), "center")
        elseif elapsedTime < 8 then
            label("arrows and A S D F, or touch the screen; M is the menu", CX, H - 16, 13, Color(1, 0.5), "center")
        end
        return
    end
    if biosLoaded and problem == nil then
        drawMenu("OLLIN VECTREX", "choose a cartridge", "up and down, then return - or touch a line")
        return
    end
    label("OLLIN VECTREX", CX, 90, 32, palette.WHITE, "center")
    label("system ROM ({BIOS_FILE}): {biosLoaded and "loaded" or "not found"}", CX, 230, 18, biosLoaded and palette.GREEN or palette.ORANGE, "center")
    if problem <> nil then
        label("{problem}", CX, 330, 14, palette.RED, "center")
        label("press M or touch the screen for the menu", CX, 380, 14, palette.GRAY, "center")
    end
end
