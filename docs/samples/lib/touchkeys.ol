## The keys drawn on a touch screen: where the picture and the keys have room (above the home bar and the system keyboard), and a button that puts the
## keys away when the phone is held sideways, for the controls that a game is played with (keystick.ol).
## Upright the keys are under the picture. Held sideways they are half on its left and half on its right, so that it takes the whole height, in the middle.

import "area.ol"
import "gamekit.ol"
import "touchscreen.ol"

## The buttons that every machine has, first and in this order (`shellButton`, emushell.ol): the menu, starting over, going back to the snapshot, keeping one. The machine's own come after them, KBD last.
const SHELL_BUTTONS = ["MENU", "RESET", "LOAD", "SAVE"]

global keysHidden = true        ## a phone held sideways starts with the whole height for the picture (the user's choice)

## The keys are out of the way: hidden, until the player asks for them, and only while the area is wider than it is tall.
func keysCollapsed()
    return keysHidden and isLandscape()
end

## The keys of the screen are drawn: a touch screen, no system keyboard up, and the keys not put away.
func keysOut()
    return touchSeen and not keyboardUp() and not keysCollapsed()
end

## The keys are out in two halves, beside the picture. The button that puts them away is there with them; what takes their place has one that brings them back (KEYS, keystick.ol).
func keysBeside()
    return keysOut() and isLandscape()
end

const KEYS_ASIDE = 5                  ## the keys of a row that are on each side of the picture
const CLEAR = 4                 ## between the keys and the picture beside them

## The place of a picture of `picW` by `picH` in the room `room` high, `inset` pixels being left round it for a border: as large as it can be, in the middle, and
## between the two halves of the keys when they are beside it. Gives x, y, width and height.
func fitBetweenKeys(picW, picH, room, inset = 0)
    if not keysBeside() then
        return fitClearOf(picW, picH, room, inset)
    end
    var side = math.max(safeLeft(), safeRight()) + KEYS_ASIDE * sideKeyW() + CLEAR + inset
    return fitLargest(picW, picH, [rectOf(side, inset + PICTURE_GAP, W - 2 * side, room - 2 * (inset + PICTURE_GAP))])
end

## The height left for the picture: above the keys of the screen, which take `taken`, while they are out under it.
func roomAbove(taken)
    return keysOut() and not isLandscape() and visibleH() - taken or pictureRoom()
end

## The start of a press on the screen of a machine that has a keyboard: what `find(x, y)` says is under it. Anywhere that is not a key raises the system keyboard.
func keyPressed(x, y, find)
    var hit = keysOut() and find(x, y) or nil
    if hit == nil and keyboard.show then
        keyboard.show()
    end
    return hit
end

## The keys go away, or come back (KEYS).
func hideKeysToggle()
    if firstThisFrame("hide keys") then
        keysHidden = not keysHidden
    end
end

## ── A keyboard of four rows of ten keys and a row of buttons ─────────────────────────────────────────────────────────────────
## `keys` is row by row [what is written on the key, its name, what a shift makes of it, the keyword it gives]; `buttons` is the machine's own, name to
## the key it holds. The host owns both tables (a module cannot read a `const` of the program that imports it).

## The width of a key beside the picture: what a finger needs, and no more, the picture having the rest.
func sideKeyW()
    return math.clamp(W * 0.034, 32, 40)
end

## The height of a row of keys, from the area. A key is as large as the width allows, but the keyboard under the picture never takes more than
## about three fifths of the height, so that the picture keeps its place above it. Beside the picture it has all that the buttons leave.
func keyH()
    if keysBeside() then
        return math.min(sideKeyW() * 1.6, (visibleH() - buttonsTop() - footHeight() - CLEAR) / 4)
    end
    return math.min(math.clamp(W * 0.115, 36, 64), (visibleH() * 0.58 - footHeight()) / 4)
end

## The height of the four rows and of the buttons under them.
func keyboardHeight()
    return 4 * keyH() + footHeight()
end

## What the place of every key follows from, worked out once for all of them: each measure asks the page what its keyboard covers. `side` is the width of a half beside the picture.
func keyGrid()
    var h = keyH()
    var left = safeLeft()
    var width = W - safeLeft() - safeRight()
    if keysBeside() then
        return {h: h, top: visibleH() - 4 * h, left: left, width: width, side: KEYS_ASIDE * sideKeyW()}
    end
    return {h: h, top: visibleH() - keyboardHeight(), left: left, width: width, side: nil}
end

## The rectangle of key `n` of row `row` (1 to 4, ten to a row) in the grid `g`. With a `side`, the second half of each row is on the right.
func keyRect(g, row, n)
    var cell = (g.side <> nil and 2 * g.side or g.width) / (2 * KEYS_ASIDE)
    var x = g.left + (n - 1) * cell
    if g.side <> nil and n > KEYS_ASIDE then
        x += g.width - 2 * g.side
    end
    return x + 2, g.top + (row - 1) * g.h + 2, cell - 4, g.h - 3
end

## The buttons that go with the keys, as `namedRects`: those of the shell, then the machine's `own` and KBD. Under the keys, or, beside the picture, over them: the shell's on the right with KEYS,
## which puts the keys away, and the others on the left.
func keyButtons(own)
    var others = own.concat(["KBD"])
    if not keysBeside() then
        var names = SHELL_BUTTONS.concat(others)
        return namedRects(names, footRow(#names))
    end
    var g = keyGrid()
    var cells = func(x, n) return firstOf(rowOf(x + 2, buttonsTop(), g.side - 4, footHeight() - 4, KEYS_ASIDE, 4), n) end
    var names = SHELL_BUTTONS.concat(["KEYS"])
    return namedRects(names, cells(g.left + g.width - g.side, #names)).concat(namedRects(others, cells(g.left, #others)))
end

## The entry of `keys` that a point is on; nil for none.
func keyAt(keys, x, y)
    var g = keyGrid()
    for row = 1, 4 do
        for n = 1, 10 do
            if inRect(x, y, rectOf(keyRect(g, row, n))) then
                return keys[row][n]
            end
        end
    end
    return nil
end

## A press on the button `name`: KBD raises the system keyboard, KEYS puts the keys away, those of the shell act, and another holds the key `key` of the machine, when it has one.
func pressButton(id, name, key)
    if name == "KBD" then
        keyboard.show()
    elseif name == "KEYS" then
        hideKeysToggle()
    elseif not shellButton(name) and key <> nil then
        fingerDown(id, key)
    end
end

## A press on the screen of a machine with this keyboard: a key is held while the finger is down, with the shifts touched before it, the keys of `shifts` latch and the
## buttons act (KBD raises the system keyboard, and so does a press that is on no key). The program imports emushell.ol and keymatrix.ol, and gives `fingerUp` for the release.
func pressKeyboard(id, x, y, keys, buttons, shifts)
    var button = nil
    var key = keyPressed(x, y, func(px, py)
        button = namedRectAt(keyButtons(buttons.keys()), px, py)
        return button or keyAt(keys, px, py)
    end)
    if key == nil then
        return
    end
    if button <> nil then
        pressButton(id, button, buttons[button])
    elseif not shifts.has(key[2]) then
        fingerDown(id, key[2], true)
    elseif firstThisFrame(key[2]) then
        latchShift(key[2])
    end
end

func drawTouchKey(x, y, w, h, text, legend, keyword, lit, legendColour)
    gfx.strokeSize(1)
    gfx.fill(lit and Color(0.35) or Color(0.1))
    gfx.stroke(Color(0.5))
    gfx.rect(x, y, w, h, 6)
    gfx.noStroke()
    var big = text.len() > 1 and (w < 34 and 9 or 11) or 17
    label(text, x + w / 2, y + h * (legend == "" and keyword == "" and 0.5 or 0.62), big, Color(0.9), "center")
    var small = keyword.len() + legend.len() > 8 and 6 or 7
    if keyword <> "" then
        label(keyword, x + 2, y + h * 0.17, small, Color(0.55, 0.8, 1), "left")
    end
    if legend <> "" then
        ## A key beside the picture is too narrow for the two words on one line.
        label(legend, x + w - 2, y + h * (w < 41 and h > w and 0.88 or 0.17), small, legendColour, "right")
    end
end

## A button of a list of `namedRects` (thumbpad.ol), with its name or `text`.
func drawNamedRect(b, lit = false, text = nil)
    drawTouchKey(b.rect.x, b.rect.y, b.rect.w, b.rect.h, text or b.name, "", "", lit, nil)
end

## Draws the keys and the buttons, a latched shift lit.
func drawKeyboard(keys, buttons, legendColour)
    var g = keyGrid()
    for row = 1, 4 do
        for n = 1, 10 do
            var k = keys[row][n]
            var x, y, w, h = keyRect(g, row, n)
            drawTouchKey(x, y, w, h, k[1], k[3], k[4], shiftLatched(k[2]), legendColour)
        end
    end
    for b in keyButtons(buttons.keys()) do
        drawNamedRect(b)
    end
end
