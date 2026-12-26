## The Vectrex's controls on a touch screen: an analogue stick under the left thumb and the four buttons under the right one, with the row of the program's buttons, where
## every machine has them (`thumbLayout`, ../lib/thumbpad.ol): under the picture or beside it.
##
## The stick is the shared floating joystick (../lib/joystick.ol): it is armed wherever a finger lands on the left half of the area,
## and gives a position from -1 to 1 on each axis, which is what the console's own stick gives. A button takes the finger that lands
## on it (a generous disc) and keeps it while it slides to another. Several fingers work at once, the stick and any buttons together.
##
## Wiring, on the program's side: the three touch callbacks call padPressed, padMoved and padReleased; each frame it asks stickX,
## stickY and buttonHeld, and draws drawPad. The controls only show once a finger has touched the screen (`touchSeen`, which the program sets).

import "beam.ol"
import "../lib/area.ol"
import "../lib/joystick.ol"
import "../lib/thumbpad.ol"
import "../lib/touchscreen.ol"

global pad = Joystick()
pad.floating = true             ## armed wherever a finger lands on the left half
global padId = nil              ## the finger that holds the stick
global holding = {}             ## finger -> the button it holds

const BUTTON_COUNT = 4

## The program's buttons: the menu (the keyboard has M), start over (F10), and F9 and F8, which go back to a snapshot and keep one (the same keys of the keyboard, lib/quicksave.ol).
const TOUCH_BUTTONS = ["MENU", "RESET", "F9", "F8"]

## Where everything is, for the area as it is: the picture (`pic`), the resting place of the stick, the four discs (two rows of two, 1 2 above and 3 4 below, so that 4 is under the
## thumb) and the program's buttons. The discs fill the square of the stick, on the other side: the shared layout keeps clear of both what it keeps clear of the stick.
func padLayout()
    var g = thumbLayout(SCREEN_W, SCREEN_H, #TOUCH_BUTTONS)
    var r = g.stick.r * 0.46
    var gap = g.stick.r - r
    var cx = g.right - (g.stick.x - g.left)
    var discs = []
    for n = 0, BUTTON_COUNT - 1 do
        discs.push({x: cx + (n % 2 * 2 - 1) * gap, y: g.stick.y + (n // 2 * 2 - 1) * gap, r: r})
    end
    return {pic: g.pic, stick: g.stick, discs: discs, strip: namedRects(TOUCH_BUTTONS, g.cells)}
end

## The button a finger at (x, y) is on, or nil. The disc is a quarter wider than the drawn one.
func buttonAt(x, y)
    for n, c in padLayout().discs do
        if math.hypot(x - c.x, y - c.y) <= c.r * 1.25 then
            return n
        end
    end
    return nil
end

## Puts the stick's resting disc in its place.
func layoutPad()
    var c = padLayout().stick
    pad.radiusFrac = c.r / H
    pad.centerXFrac = c.x / W
    pad.centerFrac = c.y / H
end

## The name of the program's button that the point is on, or nil.
func stripButtonAt(x, y)
    return touchSeen and namedRectAt(padLayout().strip, x, y) or nil
end

func padPressed(id, x, y)
    var n = buttonAt(x, y)
    if n <> nil then
        holding[id] = n
        return
    end
    if x < CX and padId == nil then
        layoutPad()
        pad.press(x, y)
        padId = id
    end
end

func padMoved(id, x, y)
    if padId == id then
        pad.move(x, y)
    elseif holding[id] <> nil then
        holding[id] = buttonAt(x, y)
    end
end

func padReleased(id)
    if padId == id then
        padId = nil
        pad.release()
    end
    holding[id] = nil
end

## A position of the stick as the console reads it: -128 to 127, right and up being positive.
func toStick(v)
    return math.clamp(math.round(v * 128), -128, 127)
end

func stickX()
    return toStick(pad.steer())
end

func stickY()
    return toStick(pad.throttle())
end

func buttonHeld(n)
    return holding.values().has(n)
end

func drawPad()
    if not touchSeen then
        return
    end
    var l = padLayout()
    layoutPad()
    pad.draw()
    for n, c in l.discs do
        var down = buttonHeld(n)
        gfx.stroke(Color(1, down and 0.9 or 0.4), 2)
        gfx.fill(Color(0.45, 0.65, 1.0, down and 0.6 or 0.12))
        gfx.circle(c.x, c.y, c.r)
        label("{n}", c.x, c.y, c.r * 0.8, Color(1, down and 1.0 or 0.6), "center")
    end
    for b in l.strip do
        drawTouchKey(b.rect.x, b.rect.y, b.rect.w, b.rect.h, b.name, "", "", false, nil)
    end
end
