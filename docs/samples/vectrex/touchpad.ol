## The Vectrex's controls on a touch screen: an analogue stick under the left thumb and the four buttons under the right one.
##
## The stick is the shared floating joystick (../lib/joystick.ol): it is armed wherever a finger lands on the left half of the area,
## and gives a position from -1 to 1 on each axis, which is what the console's own stick gives. A button takes the finger that lands
## on it (a generous disc) and keeps it while it slides to another. Several fingers work at once, the stick and any buttons together.
##
## Wiring, on the program's side: the three touch callbacks call padPressed, padMoved and padReleased; each frame it asks stickX,
## stickY and buttonHeld, and draws drawPad. The controls only show once a finger has touched the screen.

import "../lib/area.ol"
import "../lib/gamekit.ol"
import "../lib/joystick.ol"
import "../lib/touchscreen.ol"

global pad = Joystick()
pad.floating = true             ## armed wherever a finger lands on the left half
global padId = nil              ## the finger that holds the stick
global holding = {}             ## finger -> the button it holds

const BUTTON_COUNT = 4

## The disc of a button, and its place in a block of two rows of two at the bottom right: 1 2 above, 3 4 below, so that 4 is under the thumb.
func buttonRadius()
    return math.clamp(SIZE * 0.085, 28, 46)
end

func buttonCenter(n)
    var r = buttonRadius()
    var step = r * 2 + r * 0.35
    var col = (n - 1) % 2
    var row = (n - 1) // 2
    var x = W - safeRight() - r * 1.8 - (1 - col) * step
    var y = H - safeBottom() - r * 1.9 - (1 - row) * step
    return x, y
end

## The button a finger at (x, y) is on, or nil. The disc is a quarter wider than the drawn one.
func buttonAt(x, y)
    var r = buttonRadius() * 1.25
    for n = 1, BUTTON_COUNT do
        var bx, by = buttonCenter(n)
        if math.hypot(x - bx, y - by) <= r then
            return n
        end
    end
    return nil
end

func stickRadius()
    return math.clamp(SIZE * 0.17, 50, 90)
end

## Puts the stick's resting disc at the bottom left, as large as a thumb needs.
func layoutPad()
    var radius = stickRadius()
    pad.radiusFrac = radius / H
    pad.centerXFrac = (safeLeft() + radius * 1.25) / W
    pad.centerFrac = (H - safeBottom() - radius * 1.2) / H
end

## The small buttons of the top right corner, shown once the screen has been touched: MENU (the keyboard has M), and F9 and F8, which go back to a snapshot and keep one (the same
## keys of the keyboard, lib/quicksave.ol).
const TOUCH_BUTTONS = ["MENU", "F9", "F8"]

func touchButtonRect(n)
    return W - safeRight() - 78 - (n - 1) * 72, 10, 68, 32
end

const CLEAR = 8                 ## between the controls and the picture

## The place of the picture, `picW` by `picH`: the largest the area holds, in the middle; once the controls show, the largest that is not under them, between the two sides or between
## the corner's buttons and the stick.
func picturePlace(picW, picH)
    var s = math.min(W / picW, H / picH)
    var y = (H - picH * s) / 2
    if touchSeen then
        var cornerX, cornerY, cornerW, cornerH = touchButtonRect(#TOUCH_BUTTONS)
        var bx, by = buttonCenter(1)
        var r = buttonRadius()
        var side = math.max(safeLeft() + stickRadius() * 2.25, W - math.min(bx - r, cornerX)) + CLEAR
        var top = cornerY + cornerH + CLEAR
        var bottom = math.min(by - r, H - safeBottom() - stickRadius() * 2.2) - CLEAR
        var beside = math.min((W - 2 * side) / picW, H / picH)
        var above = math.min(W / picW, (bottom - top) / picH)
        s = math.max(beside, above)
        y = above > beside and top or (H - picH * s) / 2
    end
    return (W - picW * s) / 2, y, picW * s, picH * s
end

func padPressed(id, x, y)
    touchSeen = true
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
    layoutPad()
    pad.draw()
    var r = buttonRadius()
    for n = 1, BUTTON_COUNT do
        var bx, by = buttonCenter(n)
        var down = buttonHeld(n)
        gfx.stroke(Color(1, down and 0.9 or 0.4), 2)
        gfx.fill(Color(0.45, 0.65, 1.0, down and 0.6 or 0.12))
        gfx.circle(bx, by, r)
        label("{n}", bx, by, r * 0.8, Color(1, down and 1.0 or 0.6), "center")
    end
end
