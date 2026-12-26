## The Vectrex's controls on a touch screen: an analogue stick under the left thumb and the four buttons under the right one.
##
## The stick is the shared floating joystick (../lib/joystick.ol): it is armed wherever a finger lands on the left half of the area,
## and gives a position from -1 to 1 on each axis, which is what the console's own stick gives. A button takes the finger that lands
## on it (a generous disc) and keeps it while it slides to another. Several fingers work at once, the stick and any buttons together.
##
## Wiring, on the program's side: the three touch callbacks call padPressed, padMoved and padReleased; each frame it asks stickX,
## stickY and buttonHeld, and draws drawPad. The controls only show once a finger has touched the screen (`touchSeen`, which the program sets).

import "../lib/area.ol"
import "../lib/joystick.ol"
import "../lib/thumbpad.ol"
import "../lib/touchscreen.ol"

global pad = Joystick()
pad.floating = true             ## armed wherever a finger lands on the left half
global padId = nil              ## the finger that holds the stick
global holding = {}             ## finger -> the button it holds

const BUTTON_COUNT = 4

## The radius of a button, on its disc.
func buttonRadius()
    return math.clamp(SIZE * 0.085, 28, 46)
end

## The disc of button `n`, in a block of two rows of two at the bottom right: 1 2 above, 3 4 below, so that 4 is under the thumb.
func buttonDisc(n)
    var r = buttonRadius()
    var step = r * 2 + r * 0.35
    var col = (n - 1) % 2
    var row = (n - 1) // 2
    return {x: W - safeRight() - r * 1.8 - (1 - col) * step, y: H - safeBottom() - r * 1.9 - (1 - row) * step, r: r}
end

## The button a finger at (x, y) is on, or nil. The disc is a quarter wider than the drawn one.
func buttonAt(x, y)
    for n = 1, BUTTON_COUNT do
        var c = buttonDisc(n)
        if math.hypot(x - c.x, y - c.y) <= c.r * 1.25 then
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

## The small buttons of the top right corner, shown once the screen has been touched: MENU (the keyboard has M), RESET (F10), and F9 and F8, which go back to a snapshot and keep one (the same
## keys of the keyboard, lib/quicksave.ol).
const TOUCH_BUTTONS = ["F8", "F9", "RESET", "MENU"]

## Under the tab that brings back the bar of the page, which reaches 30 px down in the middle of the top edge.
func cornerRow()
    return rowOf(W - safeRight() - 222, 32, 212, 32, #TOUCH_BUTTONS, 4)
end

## The name of the corner's button that the point is on, or nil.
func cornerButtonAt(x, y)
    var n = touchSeen and rectIndexAt(cornerRow(), x, y) or nil
    return n <> nil and TOUCH_BUTTONS[n] or nil
end

## The place of the picture, `picW` by `picH`: the largest the area holds, in the middle; once the controls show, the largest that is not under them, between the two sides or between
## the corner's buttons and the stick.
func picturePlace(picW, picH)
    if not touchSeen then
        return fitLargest(picW, picH, [rectOf(0, 0, W, H)])
    end
    var corner = cornerRow()[1]
    var c = buttonDisc(1)
    var side = math.max(safeLeft() + stickRadius() * 2.25, W - math.min(c.x - c.r, corner.x)) + MARGIN
    var top = corner.y + corner.h + MARGIN
    var bottom = math.min(c.y - c.r, H - safeBottom() - stickRadius() * 2.2) - MARGIN
    return fitLargest(picW, picH, [rectOf(side, 0, W - 2 * side, H), rectOf(0, top, W, bottom - top)])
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
    layoutPad()
    pad.draw()
    for n = 1, BUTTON_COUNT do
        var c = buttonDisc(n)
        var down = buttonHeld(n)
        gfx.stroke(Color(1, down and 0.9 or 0.4), 2)
        gfx.fill(Color(0.45, 0.65, 1.0, down and 0.6 or 0.12))
        gfx.circle(c.x, c.y, c.r)
        label("{n}", c.x, c.y, c.r * 0.8, Color(1, down and 1.0 or 0.6), "center")
    end
    for n, r in cornerRow() do
        drawTouchKey(r.x, r.y, r.w, r.h, TOUCH_BUTTONS[n], "", "", false, nil)
    end
end
