## The button that puts the touch keys away in landscape (docs/samples/lib/hidekeys.ol).

import "hidekeys.ol"

W = 800
H = 400
assert(isLandscape() and not keysCollapsed(), "the keys are out until the button is touched")
assert(hideKeysAt(10, 10) and not hideKeysAt(200, 200), "the button is a corner of the area")
hideKeysToggle()
assert(keysHidden and keysCollapsed(), "touched, the keys are put away")
hideKeysToggle()
assert(keysHidden, "the click that comes with a touch, in the same frame, does not undo it")
elapsedTime += 1
hideKeysToggle()
assert(not keysCollapsed(), "touched again, in another frame, they come back")

elapsedTime += 1
hideKeysToggle()
W = 400
H = 800
assert(not isLandscape() and not keysCollapsed() and not hideKeysAt(10, 10), "upright, nothing is hidden and there is no button, whatever was chosen")
W = 800
H = 400
assert(keysCollapsed(), "and the choice is remembered when the phone is turned back")
