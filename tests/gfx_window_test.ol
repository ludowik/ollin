## What a native window says about itself that only a browser changes: no part of the area is under a notch or a rounded corner (window.safeTop, safeRight, safeBottom
## and safeLeft are 0), and no keyboard of a phone hides any of it (keyboard.covered() is 0, keyboard.isUp() false). The page gives other values at run time; this is the value a program gets without one.
global seen = false

func draw()
    if not seen then
        seen = true
        assert(window.safeTop == 0 and window.safeRight == 0 and window.safeBottom == 0 and window.safeLeft == 0, "the safe margins of a native window are 0")
        assert(keyboard.covered() == 0 and keyboard.isUp() == false, "no keyboard hides the picture of a native window")
        gfx.quit()
    end
end
