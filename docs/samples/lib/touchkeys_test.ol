## Where the touch keys go, and the buttons that go with them (docs/samples/lib/touchkeys.ol).

import "touchkeys.ol"
import "keymatrix.ol"
import "emu_testlib.ol"

W = 800
H = 400
touchSeen = false
assert(not keysOut(), "with no touch there are no keys")
touchSeen = true
assert(isLandscape() and not keysOut(), "sideways the keys are put away at first")
keysHidden = false
assert(keysOut(), "and out once they are asked for")
hideKeysToggle()
assert(keysHidden and keysCollapsed() and not keysOut(), "touched, the keys are put away")
hideKeysToggle()
assert(keysHidden, "the click that comes with a touch, in the same frame, does not undo it")
elapsedTime += 1
hideKeysToggle()
assert(not keysCollapsed(), "touched again, in another frame, they come back")

elapsedTime += 1
hideKeysToggle()
W = 400
H = 800
assert(not isLandscape() and not keysCollapsed(), "upright, nothing is hidden, whatever was chosen")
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

## The home bar and the notch are given up: the keys sit above the one and inside the others.
assert(not keyboardUp() and visibleH() == H, "with no margins and no system keyboard the keys have the whole height")
window = {safeLeft: 47, safeRight: 47, safeBottom: 21}
assert(safeLeft() == 47 and safeRight() == 47 and safeBottom() == 21, "the margins come from the window module")
assert(visibleH() == H - 21, "the keys end above the home bar")

## The keyboard of four rows and a row of buttons: a point finds the key or the button under it, and nothing outside.
window = {}
W = 400
H = 800
const TEST_KEYS = [
    [["1", "1", "", ""], ["2", "2", "", ""], ["3", "3", "", ""], ["4", "4", "", ""], ["5", "5", "", ""], ["6", "6", "", ""], ["7", "7", "", ""], ["8", "8", "", ""], ["9", "9", "", ""], ["0", "0", "", ""]],
    [["Q", "q", "", ""], ["W", "w", "", ""], ["E", "e", "", ""], ["R", "r", "", ""], ["T", "t", "", ""], ["Y", "y", "", ""], ["U", "u", "", ""], ["I", "i", "", ""], ["O", "o", "", ""], ["P", "p", "", ""]],
    [["A", "a", "", ""], ["S", "s", "", ""], ["D", "d", "", ""], ["F", "f", "", ""], ["G", "g", "", ""], ["H", "h", "", ""], ["J", "j", "", ""], ["K", "k", "", ""], ["L", "l", "", ""], ["ENTER", "return", "", ""]],
    [["Z", "z", "", ""], ["X", "x", "", ""], ["C", "c", "", ""], ["V", "v", "", ""], ["B", "b", "", ""], ["N", "n", "", ""], ["M", "m", "", ""], [".", ".", "", ""], [",", ",", "", ""], ["SPACE", "space", "", ""]]
]
const TEST_BUTTONS = {BREAK: "escape"}
func buttonRect(name)
    return keyButtons(["BREAK"]).filter(func(b) return b.name == name end)[1].rect
end
var kx, ky, kw, kh = keyRect(keyGrid(), 2, 3)
assert(keyAt(TEST_KEYS, kx + kw / 2, ky + kh / 2)[2] == "e", "the middle of key 3 of row 2 is E")
assert(keyAt(TEST_KEYS, 5, 5) == nil, "a point above the keys is on none")
assert(keyButtons(["BREAK"]).map(func(b) return b.name end).join(",") == "MENU,RESET,LOAD,SAVE,BREAK,KBD", "the buttons of every machine come first, KBD last")
assert(buttonRect("MENU").y >= keyGrid().top + 4 * keyH(), "upright they are under the keys")

## A press on that keyboard: what is under the finger decides who gets it. The shell's part is a record of what it was given.
global shellPressed = []
global keyboardShown = 0
func shellButton(name)
    if name == "MENU" then
        shellPressed.push(name)
        return true
    end
    return false
end
keyboard = {show: func() keyboardShown += 1 end}
keyTable = {"e": [2, 2], "shift": [0, 0], "escape": [7, 0]}
func pressOn(id, row, n)
    var x, y, w, h = keyRect(keyGrid(), row, n)
    pressKeyboard(id, x + w / 2, y + h / 2, SHIFT_KEYS, TEST_BUTTONS, ["shift"])
end
func pressButtonOn(id, name)
    var r = buttonRect(name)
    pressKeyboard(id, r.x + 4, r.y + 4, SHIFT_KEYS, TEST_BUTTONS, ["shift"])
end
global SHIFT_KEYS = TEST_KEYS.copy()
SHIFT_KEYS[4] = TEST_KEYS[4].copy()
SHIFT_KEYS[4][1] = ["SHIFT", "shift", "", ""]
elapsedTime += 1
pressOn(1, 4, 1)
pressOn("mouse", 4, 1)
assert(latchedShifts.has("shift") and not keyDown("shift"), "a shift latches, once for a touch that also comes as the mouse")
pressButtonOn(1, "BREAK")
assert(keyDown("escape") and latchedShifts.has("shift"), "a button holds its key and leaves the shift")
fingerUp(1)
pressOn(1, 2, 3)
assert(keyDown("e") and keyDown("shift"), "a key goes down with it")
fingerUp(1)
assert(not keyDown("e") and not keyDown("shift"), "and both go up with the finger")
pressButtonOn(1, "MENU")
assert(shellPressed.join(",") == "MENU" and fingerKeys[1] == nil, "a button of the shell holds nothing")
pressButtonOn(1, "KBD")
assert(keyboardShown == 1, "KBD raises the system keyboard")
pressKeyboard(1, 5, 5, SHIFT_KEYS, TEST_BUTTONS, ["shift"])
assert(keyboardShown == 2 and fingerKeys[1] == nil, "and so does a press beside the keys")
keyboard = nil

assert(roomAbove(100) == visibleH() - 100, "the picture stands above the keys")
touchSeen = false
assert(roomAbove(100) == pictureRoom(), "and takes their place when they are not out")
touchSeen = true

## The picture between the keys: with its border it is clear of them and of the buttons, whatever the shape of the area.
W = 700
H = 600
keysHidden = false
touchSeen = false
var fx, fy, fw, fh = fitBetweenKeys(200, 150, 600)
assert(fw == 700, "with no touch the picture takes all the room")
touchSeen = true
for shape in [[1366, 922], [700, 600], [700, 690], [844, 340]] do
    W = shape[1]
    H = shape[2]
    for inset in [0, 20] do
        var x, y, w, h = fitBetweenKeys(200, 150, H, inset)
        var pic = rectOf(x - inset, y - inset, w + 2 * inset, h + 2 * inset)
        var g = keyGrid()
        for row = 1, 4 do
            for n = 1, 10 do
                var r = rectOf(keyRect(g, row, n))
                assert(not overlap(r, pic) and inside(r), "{W} x {H}, border {inset}: key {n} of row {row} is beside the picture, in the area")
                assert((n > 5) == (r.x > W / 2), "{W} x {H}: half of the row is on each side")
                assert(r.w >= 26 and r.h >= 34, "{W} x {H}: a key is large enough for a finger")
            end
        end
        for b in keyButtons(["BREAK"]) do
            assert(not overlap(b.rect, pic) and inside(b.rect) and b.rect.y + b.rect.h <= g.top, "{W} x {H}, border {inset}: {b.name} is beside the picture, over the keys")
            assert((b.name <> "BREAK" and b.name <> "KBD") == (b.rect.x > W / 2), "{W} x {H}: the buttons of every machine are on the right")
        end
        assert(math.abs(x + w / 2 - W / 2) < 0.001 and math.abs(y + h / 2 - H / 2) < 0.001, "{W} x {H}, border {inset}: the picture is in the middle")
        assert(x - inset >= 0 and y - inset >= 0 and x + w + inset <= W + 0.001 and y + h + inset <= H + 0.001, "{W} x {H}, border {inset}: and in the area")
    end
end
W = 390
H = 740
fx, fy, fw, fh = fitBetweenKeys(200, 150, 740)
assert(fw == 390, "upright the picture has the whole width")

## The system keyboard: it takes the place of the keys; the bar that a hardware keyboard leaves only pushes them up.
W = 1366
H = 1000
touchSeen = false
keyboard = {covered: func() return 0.45 end, isUp: func() return true end}
assert(keyboardUp() and visibleH() == 550, "the keyboard is up, and the picture has what it leaves")
touchSeen = true
assert(not keysOut() and not keysBeside(), "the keys of the screen are put away for it")
keyboard = {covered: func() return 0.25 end, isUp: func() return false end}
assert(not keyboardUp(), "a bar at the foot is not a keyboard")
assert(math.abs(visibleH() - 750) < 0.001, "and what is on the screen ends above it")
keyboard = {covered: func() return 0 end, isUp: func() return false end}
window = {safeBottom: 21}
assert(not keyboardUp() and visibleH() == 979, "with neither, it ends above the home bar")
window = {}
keyboard = nil
