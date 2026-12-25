## A Vectrex console in Ollin, work in progress: this file is the screen, the keyboard and the sound output; README.md says what the
## other files are, which ROMs it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "touchpad.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"

const BIOS_FILE = "roms/bios.rom"

global audioOut = nil          ## the stream the chip's samples go to

## Puts a cartridge in the slot and starts the console from power-on.
func startProgram(i)
    startGuarded(func()
        powerOn(entryBytes(entries[i]), entries[i][1])
    end)
end

const MAX_CYCLES_PER_FRAME = 100000

func setup()
    setupCanvas("Ollin Vectrex")
    loadBackdrop("menu.jpg")
    onActivate = startProgram
    snapshotSave = quickSave
    snapshotLoad = quickLoad
    requireFile(BIOS_FILE, loadBios)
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
    joystick(1, x or stickX(), y or stickY())
    for i = 1, #BUTTON_KEYS do
        button(1, i, keyboard.isDown(BUTTON_KEYS[i]) or buttonHeld(i))
    end
end

## A press the menu did not take: the buttons of the corner act, the rest is what the fingers hold. A finger also comes as the mouse, which has no part in the controls.
func press(id, x, y)
    if menuTap(x, y) or shellButton(cornerButtonAt(x, y)) then
        return
    end
    if id <> "mouse" then
        padPressed(id, x, y)
    end
end

func keyboard.pressed(key)
    if not menuKey(key, ["m", "escape"]) then
        snapshotKey(key)
    end
end

func update()
    if not playing() then
        speedReset()
        return
    end
    readControls()
    runMachine(frameBudget(MAX_CYCLES_PER_FRAME))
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
    var left, top, w, h = picturePlace(SCREEN_W, SCREEN_H)
    var k = w / SCREEN_W
    var dotRadius = math.max(1.5, w * DOT_WIDTH)
    var cx = left + w / 2
    var cy = top + h / 2
    gfx.strokeSize(2)
    beamPicture(func(ln, level) drawLine(ln, level, cx, cy, k, dotRadius) end)
end

func draw()
    gfx.clear(palette.BLACK)
    if drawFront("OLLIN VECTREX") then
        return
    end
    drawBeam()
    drawPad()
    if touchSeen then
        ## Under the buttons, which take half the width of a phone.
        var corner = cornerRow()[1]
        drawOverPicture(corner.y + corner.h, W - corner.x)
    else
        var left, top = picturePlace(SCREEN_W, SCREEN_H)
        drawOverPicture(top)
        drawHelp("arrows and A S D F, or touch the screen; M is the menu")
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, padReleased, padMoved)
