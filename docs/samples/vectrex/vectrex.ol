## A Vectrex console in Ollin, work in progress: this file is the screen, the keyboard and the sound output; README.md says what the
## other files are, which ROMs it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "touchpad.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"

const BIOS_FILE = "roms/bios.rom"

## Puts a cartridge in the slot and starts the console from power-on.
func startProgram(i)
    startGuarded(entryKey(entries[i]), func()
        powerOn(entryBytes(entries[i]))
    end)
end

const MAX_CYCLES_PER_FRAME = 100000

func setup()
    setupCanvas("Vectrex")
    onActivate = startProgram
    requireFile(BIOS_FILE, loadBios)
    openMenu(menuEntries)
    startSound(psgRate, psgFeed)
end

## Joystick 1 from the keyboard (the arrows, and A S D F for the four buttons), from a game controller and from the touch pad: what the keyboard or the cross says wins on
## an axis that it moves; a button is down if anything holds it.
const BUTTON_KEYS = ["a", "s", "d", "f"]
const BUTTON_PAD = ["x", "y", "a", "b"]         ## two rows of two, as on the touch pad

func wayHeld(name)
    return hostKeyHeld(name) or hostButtonHeld(name)
end

func readControls()
    var x = 0
    var y = 0
    if wayHeld("left") then
        x -= 128
    end
    if wayHeld("right") then
        x += 127
    end
    if wayHeld("down") then
        y -= 128
    end
    if wayHeld("up") then
        y += 127
    end
    joystick(1, if x <> 0 then x else stickX(), if y <> 0 then y else stickY())
    for i = 1, #BUTTON_KEYS do
        button(1, i, hostKeyHeld(BUTTON_KEYS[i]) or hostButtonHeld(BUTTON_PAD[i]) or buttonHeld(i))
    end
end

## A press the menu did not take: the program's own buttons act, the rest is what the fingers hold. A finger also comes as the mouse, which has no part in the controls.
func press(id, x, y)
    if shellButton(stripButtonAt(x, y), id) then
        return
    end
    if id <> "mouse" then
        padPressed(id, x, y)
    end
end

func keyboard.pressed(key)
    shellKey(key, ["tab", "m", "escape"])
end

func update()
    updateMachine(MAX_CYCLES_PER_FRAME, readControls)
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

## The picture of the tube, in the rectangle.
func drawBeam(left, top, w, h)
    var k = w / SCREEN_W
    var dotRadius = math.max(1.5, w * DOT_WIDTH)
    var cx = left + w / 2
    var cy = top + h / 2
    gfx.noStroke()
    gfx.fill(palette.BLACK)
    gfx.rect(left, top, w, h)
    gfx.strokeSize(2)
    beamPicture(func(ln, level) drawLine(ln, level, cx, cy, k, dotRadius) end)
end

func draw()
    gfx.antialias(playing())            ## for the lines of the beam; the letters of the menu are sharp without
    if drawFront() then
        return
    end
    var x, y, w, h = fitPicture(SCREEN_W, SCREEN_H, if touchSeen then padLayout().pic else nil)
    drawBeam(x, y, w, h)
    drawAround(x, y, w, drawPad, "arrows and A S D F, or touch the screen; M is the menu; F10 starts over")
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, padReleased, padMoved)
