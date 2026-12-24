## The Oric's keyboard from the host's. The matrix is the Atmos's: 8 rows by 8 columns, the key at row r and column c being bit c of
## keyRows[r + 1] (machine.ol). Each key comes in by ONE way, since a desktop keyboard gives both a key and the character it produces, and taking both
## would type everything twice:
##  - the keys that produce no text are held on the matrix as long as the host holds them (`keyboard.isDown`, by name): the arrows, return, escape
##    and backspace (the Oric's DEL). The modifiers (shift, ctrl, alt, the Oric's FUNCT) go with them, but not alone: a modifier held with a key that makes
##    text belongs to that character (a French keyboard types a digit with shift, AltGr is ctrl and alt), which the pulse of the typed character
##    makes with the shift the Oric needs; so shift and alt reach the matrix only while a key without text is down, and ctrl also for a
##    CTRL combination. The letters, digits and space are held that way only while CTRL is down without ALT, since the character a
##    CTRL combination produces is no text;
##  - a character typed (`keyboard.typed`, which a phone's keyboard also gives) is pressed on the matrix for a few frames, with SHIFT when the Oric
##    needs it for it. This is the only way in for the characters the host has no key name for, and it is the same on a phone as on a desktop.
##  - the space bar is held like the first ones, since it is the fire or the jump of most games, until another character is typed: at the prompt the fingers overlap, and the
##    ROM loses a letter that goes down while the space is still there.
## The case of a letter typed follows the Oric's CAPS lock, which it shows at the right of its status line: while it is on, a letter comes out capital
## from the plain key (BASIC wants capitals, and shift does not change that); while it is off, a capital letter is made with shift and a small one
## from the plain key. `toggleCaps` presses CTRL+T, which is how the machine switches it, since the host's own CTRL+T belongs to the browser.

import "machine.ol"
import "ula.ol"
import "../lib/keymatrix.ol"

## [row, column] of each key.
const KEY_AT = {
    "7": [0, 0], "n": [0, 1], "5": [0, 2], "v": [0, 3], "1": [0, 5], "x": [0, 6], "3": [0, 7],
    "j": [1, 0], "t": [1, 1], "r": [1, 2], "f": [1, 3], "escape": [1, 5], "q": [1, 6], "d": [1, 7],
    "m": [2, 0], "6": [2, 1], "b": [2, 2], "4": [2, 3], "ctrl": [2, 4], "z": [2, 5], "2": [2, 6], "c": [2, 7],
    "k": [3, 0], "9": [3, 1], ";": [3, 2], "-": [3, 3], "'": [3, 7],
    "space": [4, 0], ",": [4, 1], ".": [4, 2], "up": [4, 3], "shift": [4, 4], "left": [4, 5], "down": [4, 6], "right": [4, 7],
    "u": [5, 0], "i": [5, 1], "o": [5, 2], "p": [5, 3], "alt": [5, 4], "backspace": [5, 5], "]": [5, 6], "[": [5, 7],
    "y": [6, 0], "h": [6, 1], "g": [6, 2], "e": [6, 3], "a": [6, 5], "s": [6, 6], "w": [6, 7],
    "8": [7, 0], "l": [7, 1], "0": [7, 2], "/": [7, 3], "return": [7, 5], "`": [7, 6], "=": [7, 7]
}

## The characters that need SHIFT, and the key they are on.
const SHIFTED = {
    "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "^": "6", "&": "7", "*": "8", "(": "9", ")": "0",
    "_": "-", "+": "=", ":": ";", "<": ",", ">": ".", "?": "/", "\{": "[", "}": "]", "~": "`"
}

## A backslash is two characters in a string literal.
const BACKSLASH = string.fromCode(92)
KEY_AT[BACKSLASH] = [3, 6]
SHIFTED["|"] = BACKSLASH
SHIFTED[QUOTE] = "'"

## The keys the host holds, polled by name each frame.
const HELD = ["return", "escape", "backspace", "left", "right", "up", "down"]
const HELD_WITH_CTRL = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z",
                        "0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]

keyTable = KEY_AT

## Whether the Oric's CAPS lock is on: "CAPS" is written at the end of the first row of its screen.
func capsOn()
    var at = TEXT_SCREEN + 36 + 1
    return mem[at] == 0x43 and mem[at + 1] == 0x41 and mem[at + 2] == 0x50 and mem[at + 3] == 0x53
end

## Switches the CAPS lock, as the machine does for CTRL+T, once the characters already typed are through.
func toggleCaps()
    var t = keyTable["t"]
    typedQueue.push([t[1], t[2], false, true, false])
end

## Queues a text to be typed (a newline is RETURN): a character the Oric cannot make is dropped. A pulse is [row, column, shift, ctrl, capital]: a
## capital letter takes shift when it goes down if the CAPS lock is off by then.
func typeText(text)
    var n = text.len()
    for i = 1, n do
        var ch = text.substr(i, 1)
        var capital = ch <> ch.lower()
        var shift = false
        if ch == " " then
            ch = "space"
        elseif ch == NEWLINE then
            ch = "return"
        end
        if SHIFTED[ch] <> nil then
            ch = SHIFTED[ch]
            shift = true
        end
        var key = KEY_AT[ch.lower()]
        if key <> nil then
            typedQueue.push([key[1], key[2], shift, false, capital])
        end
    end
end

func pressPulse(p, down)
    if down and p[5] == true and not capsOn() then
        p[3] = true
    end
    setKey(p[1], p[2], down)
    if p[3] then
        pressKey("shift", down)
    end
    if p[4] then
        pressKey("ctrl", down)
    end
end

## What the host's keyboard typed. The space bar is followed by `keysTick` while the host holds it, and is not typed a second time.
func hostType(text)
    if text <> " " or not hostHolds("space") then
        typeText(text)
    end
end

## Once a frame (without a keyboard, as in the tests, only the typed characters): the held keys follow the host, and the typed characters go down and up in turn.
func keysTick()
    followHost(HELD, true, true)
    followHost(["space"], true, true)
    if heldKeys["space"] == true and #typedQueue > 0 then
        pressKey("space", false)
        heldKeys["space"] = "queued"
    end
    var ctrlChord = hostHolds("ctrl") and not hostHolds("alt")
    followHost(HELD_WITH_CTRL, ctrlChord, false)
    var withKey = anyHeld(HELD)
    followHost(["shift", "alt"], withKey, false)
    followHost(["ctrl"], withKey or (ctrlChord and (anyHeld(HELD_WITH_CTRL) or anyHeld(["space"]))), false)
    pulseTick(pressPulse)
end

func keysReset()
    keysResetState()
end
