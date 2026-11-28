## Letting go of a pointer that was lost (docs/samples/lib/pointer.ol). The callbacks themselves need a screen, and are only installed there.

import "pointer.ol"

pointerId = 0
releaseLostPointer(1, false)
assert(pointerId == 0, "a finger is down: the pointer is kept, and 0 is a pointer")
releaseLostPointer(0, true)
assert(pointerId == 0, "so is a mouse button")
releaseLostPointer(0, false)
assert(pointerId == nil, "with neither down it is let go")
releaseLostPointer(0, false)
assert(pointerId == nil, "and nothing happens when nobody holds the screen")
print("pointer ok")
