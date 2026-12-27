## The keys drawn on a touch screen: where the picture and the keys have room (above the home bar and the system keyboard), and a button that puts the
## keys away when the phone is held sideways, so that the picture takes the whole height. Upright there is room for both, so the button and the hiding
## exist in landscape only.

import "area.ol"
import "gamekit.ol"
import "touchscreen.ol"

## The share of the area, from its foot, that the system covers with its keyboard or its bar.
func coveredShare()
    return keyboard and keyboard.covered and keyboard.covered() or 0
end

## The system keyboard of a phone is up: it has the letters, so the keys of the screen are put away and the picture takes their room.
func keyboardUp()
    return keyboard and keyboard.isUp and keyboard.isUp() or false
end

## The height that the picture and the keys share: above the system keyboard or its bar, above the home bar of the device otherwise.
func visibleH()
    return math.min(H * (1 - coveredShare()), H - safeBottom())
end

## The height that a picture may use with nothing under it: down to the edge of the device, the home bar being over it.
func pictureRoom()
    return H * (1 - coveredShare())
end

global keysHidden = true        ## a phone held sideways starts with the whole height for the picture (the user's choice)

## The keys are out of the way: hidden, until the player asks for them, and only while the area is wider than it is tall.
func keysCollapsed()
    return keysHidden and isLandscape()
end

## The keys of the screen are drawn: a touch screen, no system keyboard up, and the keys not put away.
func keysOut()
    return touchSeen and not keyboardUp() and not keysCollapsed()
end

## The button that puts them away is there. What takes their place has one that brings them back (KEYS, keystick.ol).
func hideKeysShown()
    return keysOut() and isLandscape()
end

func hideKeysRect()
    return rectOf(safeLeft() + 4, 4, 68, 28)
end

func hideKeysAt(x, y)
    return hideKeysShown() and inRect(x, y, hideKeysRect())
end

const CLEAR = 4                 ## between that button and the picture

## The place of a picture of `picW` by `picH` in the room `room` high, `inset` pixels being left round it for a border: as large as it can be, in the middle, and clear of the button
## that puts the keys away. Gives x, y, width and height.
func fitClearOfHide(picW, picH, room, inset = 0)
    if not hideKeysShown() then
        return fitClearOf(picW, picH, room, 0, 0, inset)
    end
    var r = hideKeysRect()
    return fitClearOf(picW, picH, room, r.x + r.w + CLEAR, r.y + r.h + CLEAR, inset)
end

## The height left for the picture: above the keys of the screen, which take `taken`, while they are out.
func roomAbove(taken)
    return keysOut() and visibleH() - taken or pictureRoom()
end

## The start of a press on the screen of a machine that has a keyboard: what `find(x, y)` says is under it, nil when the press is already dealt with. The button that
## puts the keys away comes first, and anywhere that is not a key raises the system keyboard.
func keyPressed(x, y, find)
    if hideKeysAt(x, y) then
        hideKeysToggle()
        return nil
    end
    var hit = keysOut() and find(x, y) or nil
    if hit == nil and keyboard.show then
        keyboard.show()
    end
    return hit
end

## The keys go away (the button), or come back (KEYS, keystick.ol).
func hideKeysToggle()
    if firstThisFrame("hide keys") then
        keysHidden = not keysHidden
    end
end

func drawHideKeys()
    if not hideKeysShown() then
        return
    end
    var r = hideKeysRect()
    gfx.strokeSize(1)
    gfx.fill(Color(0.1))
    gfx.stroke(Color(0.5))
    gfx.rect(r.x, r.y, r.w, r.h, 6)
    gfx.noStroke()
    label("HIDE", r.x + r.w / 2, r.y + r.h / 2, 13, Color(0.85), "center")
end

## ── A keyboard of four rows of ten keys and a row of buttons ─────────────────────────────────────────────────────────────────
## `keys` is row by row [what is written on the key, its name, what a shift makes of it, the keyword it gives]; `buttons` is [what is written on it, the key it
## holds, a small word over it]. The host owns both tables (a module cannot read a `const` of the program that imports it).

## The keyboard's height, from the area: its rows and the row of buttons. A key is as large as the width allows, but the keyboard never takes more than
## about three fifths of the height (a phone held sideways), so that the picture keeps its place above it.
func keyH()
    var byWidth = math.clamp(W * 0.115, 36, 64)
    var byHeight = (visibleH() * 0.58 - 6) / 5
    return math.min(byWidth, byHeight)
end

func keyboardHeight()
    return 5 * keyH() + 6
end

## What the place of every key follows from, worked out once for all of them: each measure asks the page what its keyboard covers.
func keyGrid()
    return {h: keyH(), top: visibleH() - keyboardHeight(), left: safeLeft(), width: W - safeLeft() - safeRight()}
end

## The rectangle of key `n` of row `row` (1 to 4, ten to a row), and of button `n` of row 5 (one of `buttons`), in the grid `g`.
func keyRect(g, buttons, row, n)
    if row == 5 then
        var cell = g.width / #buttons
        return g.left + (n - 1) * cell + 2, g.top + 4 * g.h + 4, cell - 4, g.h - 4
    end
    var cell = g.width / 10
    return g.left + (n - 1) * cell + 2, g.top + (row - 1) * g.h + 2, cell - 4, g.h - 3
end

## The key or button that a point is on: ["key" or "button", its entry]; nil for none.
func keyAt(keys, buttons, x, y)
    var g = keyGrid()
    for row = 1, 4 do
        for n = 1, 10 do
            if inRect(x, y, rectOf(keyRect(g, buttons, row, n))) then
                return ["key", keys[row][n]]
            end
        end
    end
    for n = 1, #buttons do
        if inRect(x, y, rectOf(keyRect(g, buttons, 5, n))) then
            return ["button", buttons[n]]
        end
    end
    return nil
end

## A press on the screen of a machine with this keyboard: a key is held while the finger is down, with the shifts touched before it, the keys of `shifts` latch and the
## buttons act (KBD raises the system keyboard, and so does a press that is on no key). The program imports emushell.ol and keymatrix.ol, and gives `fingerUp` for the release.
func pressKeyboard(id, x, y, keys, buttons, shifts)
    var hit = keyPressed(x, y, func(px, py) return keyAt(keys, buttons, px, py) end)
    if hit == nil then
        return
    end
    var name = hit[2][2]
    if hit[1] == "button" then
        if hit[2][1] == "KBD" then
            keyboard.show()
        elseif not shellButton(hit[2][1]) then
            fingerDown(id, name)
        end
    elseif shifts.has(name) then
        if firstThisFrame(name) then
            latchShift(name)
        end
    else
        fingerDown(id, name, true)
    end
end

func drawTouchKey(x, y, w, h, text, legend, keyword, lit, legendColour)
    gfx.strokeSize(1)
    gfx.fill(lit and Color(0.35) or Color(0.1))
    gfx.stroke(Color(0.5))
    gfx.rect(x, y, w, h, 6)
    gfx.noStroke()
    var big = text.len() > 1 and 11 or 17
    label(text, x + w / 2, y + h * 0.62, big, Color(0.9), "center")
    var small = keyword.len() + legend.len() > 8 and 6 or 7
    if keyword <> "" then
        label(keyword, x + 2, y + h * 0.17, small, Color(0.55, 0.8, 1), "left")
    end
    if legend <> "" then
        label(legend, x + w - 2, y + h * 0.17, small, legendColour, "right")
    end
end

## Draws the keys and the buttons, a latched shift lit.
func drawKeyboard(keys, buttons, legendColour)
    var g = keyGrid()
    for row = 1, 4 do
        for n = 1, 10 do
            var k = keys[row][n]
            var x, y, w, h = keyRect(g, buttons, row, n)
            drawTouchKey(x, y, w, h, k[1], k[3], k[4], shiftLatched(k[2]), legendColour)
        end
    end
    for n = 1, #buttons do
        var x, y, w, h = keyRect(g, buttons, 5, n)
        drawTouchKey(x, y, w, h, buttons[n][1], "", buttons[n][3], false, legendColour)
    end
end
