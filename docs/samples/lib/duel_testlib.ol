## What the tests of the games of lib/duel.ol share: touches, frames, and whether a rectangle is in the field.

import "duelscreens.ol"

const FRAME = 0.016

func tapPoint(x, y)
    pointerDown(0, x, y)
    pointerUp(0, x, y)
end

func tapRect(r)
    tapPoint(r.x + r.w / 2, r.y + r.h / 2)
end

## Runs until `done()`, half a minute at most; whether it came.
func runUntil(done)
    for i = 1, 2000 do
        if done() then
            return true
        end
        updateFrame(FRAME)
    end
    return false
end

func run(seconds)
    for i = 1, math.floor(seconds / FRAME + 0.5) do
        updateFrame(FRAME)
    end
end

func inField(r)
    return r.x >= 0 and r.y >= 0 and r.x + r.w <= VIEW_W and r.y + r.h <= viewH
end
