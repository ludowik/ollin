## The parts of a touch controller that are shared (lib/thumbpad.ol): the directions a thumb holds and the test of a point in a disc.

import "thumbpad.ol"
import "emu_testlib.ol"

check("in the dead zone nothing is held", stickDirs(5, 5, 100), 0)
check("a thumb to the right holds right", stickDirs(80, 0, 100), 2)
check("to the left holds left", stickDirs(-80, 0, 100), 8)
check("up the screen (a smaller y) holds up", stickDirs(0, -80, 100), 1)
check("down holds down", stickDirs(0, 80, 100), 4)
check("a diagonal holds both: up and right", stickDirs(60, -60, 100), 3)
check("down and left", stickDirs(-60, 60, 100), 12)
check("a thumb a little off the axis holds the axis alone", stickDirs(80, -20, 100), 2)

var disc = {x: 50, y: 50, r: 10}
check("the middle is in the disc", inCircle(50, 50, disc), true)
check("its edge is", inCircle(60, 50, disc), true)
check("beyond it is not", inCircle(61, 50, disc), false)
check("a corner of its square is not", inCircle(58, 58, disc), false)

print("thumbpad: ALL GREEN")
