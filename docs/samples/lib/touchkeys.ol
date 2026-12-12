## The keys drawn on a touch screen: where the picture and the keys have room (above the home bar and the system keyboard), and a button that puts the
## keys away when the phone is held sideways, so that the picture takes the whole height. Upright there is room for both, so the button and the hiding
## exist in landscape only.

import "area.ol"
import "gamekit.ol"

## The system keyboard of a phone is up: it has the letters, so the keys of the screen are put away and the picture takes their room.
func keyboardUp()
    return keyboard and keyboard.covered and keyboard.covered() > 0
end

## The height that the picture and the keys share: above the system keyboard when it is up, above the home bar of the device otherwise.
func visibleH()
    if keyboardUp() then
        return H * (1 - keyboard.covered())
    end
    return H - safeBottom()
end

global keysHidden = false

func isLandscape()
    return W > H
end

## The keys are out of the way: hidden by the player, and only while the area is wider than it is tall.
func keysCollapsed()
    return keysHidden and isLandscape()
end

func hideKeysRect()
    return rectOf(safeLeft() + 4, 4, 68, 28)
end

## True when a touch is on the button, which is there in landscape only.
func hideKeysAt(x, y)
    return isLandscape() and inRect(x, y, hideKeysRect())
end

global actedAt = {}             ## name -> when it last acted (elapsedTime)

## Whether the key or button `name` has not yet acted in this frame, and from now on it has. A touch on a single finger comes as a touch and as a click both,
## in the same frame: a key that toggles (SHIFT, CAPS, SYM, the button that puts the keys away) would be undone by the second, so it acts only for the first.
func firstThisFrame(name)
    if actedAt[name] == elapsedTime then
        return false
    end
    actedAt[name] = elapsedTime
    return true
end

## Touching the button: the keys go away, or come back.
func hideKeysToggle()
    if firstThisFrame("hide keys") then
        keysHidden = not keysHidden
    end
end

func drawHideKeys()
    if not isLandscape() then
        return
    end
    var r = hideKeysRect()
    gfx.strokeSize(1)
    gfx.fill(Color(0.1))
    gfx.stroke(Color(0.5))
    gfx.rect(r.x, r.y, r.w, r.h, 6)
    gfx.noStroke()
    label(keysHidden and "KEYS" or "HIDE", r.x + r.w / 2, r.y + r.h / 2, 13, Color(0.85), "center")
end
