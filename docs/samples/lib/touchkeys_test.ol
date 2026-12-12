## Where the touch keys go, and the button that puts them away in landscape (docs/samples/lib/touchkeys.ol).

import "touchkeys.ol"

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

## A key that toggles acts once in a frame: a touch comes as a touch and as a click, and the second would undo the first.
elapsedTime += 1
assert(firstThisFrame("shift"), "the first time in a frame a key acts")
assert(not firstThisFrame("shift"), "the second time, in the same frame, it does not")
assert(firstThisFrame("caps"), "another key does")
elapsedTime += 1
assert(firstThisFrame("shift"), "in the next frame the key acts again")

## The home bar and the notch are given up: the keys sit above the one and inside the others, and the button keeps clear of the notch.
assert(not keyboardUp() and visibleH() == H, "with no margins and no system keyboard the keys have the whole height")
window = {safeLeft: 47, safeRight: 47, safeBottom: 21}
assert(safeLeft() == 47 and safeRight() == 47 and safeBottom() == 21, "the margins come from the window module")
assert(visibleH() == H - 21, "the keys end above the home bar")
assert(hideKeysRect().x == 51, "and the button starts inside the notch")
