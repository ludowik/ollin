## A button that puts away the keys drawn on a touch screen when the phone is held sideways, so that the picture takes the whole height.
## Upright there is room for both, so the button and the hiding exist in landscape only.

import "area.ol"
import "gamekit.ol"

global keysHidden = false
global keysToggledAt = -1       ## when the button last acted (elapsedTime)

func isLandscape()
    return W > H
end

## The keys are out of the way: hidden by the player, and only while the area is wider than it is tall.
func keysCollapsed()
    return keysHidden and isLandscape()
end

func hideKeysRect()
    return rectOf(4, 4, 68, 28)
end

## True when a touch is on the button, which is there in landscape only.
func hideKeysAt(x, y)
    return isLandscape() and inRect(x, y, hideKeysRect())
end

## Touching the button: the keys go away, or come back. A touch on a single finger comes as a touch and as a click both, in the same frame: the second
## would undo the first, so a toggle in a frame that has already had one is ignored.
func hideKeysToggle()
    if elapsedTime == keysToggledAt then
        return
    end
    keysToggledAt = elapsedTime
    keysHidden = not keysHidden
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
