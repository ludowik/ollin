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
## The case of a letter typed follows the Oric's CAPS lock, which it shows at the right of its status line: while it is on, a letter comes out capital
## from the plain key (BASIC wants capitals, and shift does not change that); while it is off, a capital letter is made with shift and a small one
## from the plain key. `toggleCaps` presses CTRL+T, which is how the machine switches it, since the host's own CTRL+T belongs to the browser.

import "machine.ol"
import "ula.ol"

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

## The two characters a string literal cannot hold (a backslash is two, a double quote ends it).
const BACKSLASH = string.fromCode(92)
const QUOTE = string.fromCode(34)
const NEWLINE = string.fromCode(10)
KEY_AT[BACKSLASH] = [3, 6]
SHIFTED["|"] = BACKSLASH
SHIFTED[QUOTE] = "'"

## The keys the host holds, polled by name each frame.
const HELD = ["return", "escape", "backspace", "left", "right", "up", "down"]
const HELD_WITH_CTRL = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z",
                        "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "space"]

const PRESS_FRAMES = 3          ## how long a typed character stays down, then up
const RELEASE_FRAMES = 2

global typedQueue = []          ## [row, column, shift] still to press
global pulse = nil              ## the one being pressed
global pulseFrames = 0
global heldKeys = {}            ## name -> true while the host holds it
global hostDown = nil           ## a function (name) -> whether the host holds the key: the keyboard module when nil (tests give their own)
global keyCount = [0].repeat(64)    ## how many sources hold each key, row by row

## A key is down while at least one source holds it (the host's key, a typed character, a button of the touch strip): each press is matched by
## its own release, so the end of a typed character does not let go of a key the host still holds.
func setKey(row, col, down)
    var at = row * 8 + col + 1
    keyCount[at] = math.max(0, keyCount[at] + (down and 1 or -1))
    if keyCount[at] > 0 then
        keyRows[row + 1] = keyRows[row + 1] | (1 << col)
    else
        keyRows[row + 1] = keyRows[row + 1] & ~(1 << col) & 0xFF
    end
end

## The key of that name goes down or up.
func pressKey(name, down)
    var key = KEY_AT[name]
    setKey(key[1], key[2], down)
end

## Whether typed characters are still waiting to go down and up.
func keysBusy()
    return #typedQueue > 0 or pulse <> nil or pulseFrames <> 0
end

## Whether the Oric's CAPS lock is on: "CAPS" is written at the end of the first row of its screen.
func capsOn()
    var at = TEXT_SCREEN + 36 + 1
    return mem[at] == 0x43 and mem[at + 1] == 0x41 and mem[at + 2] == 0x50 and mem[at + 3] == 0x53
end

## Switches the CAPS lock, as the machine does for CTRL+T, once the characters already typed are through.
func toggleCaps()
    var t = KEY_AT["t"]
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

## Once a frame (without a keyboard, as in the tests, only the typed characters): the held keys follow the host, and the typed characters go down and up in turn.
func hostHolds(name)
    if hostDown <> nil then
        return hostDown(name)
    end
    return keyboard <> nil and keyboard.isDown(name)
end

## Follows the host's keys of `names`: one goes down on the matrix when the host's does, and up when it lets go. With `ordered`, a key that goes down
## while typed characters are still waiting takes its turn behind them, as a pulse of its own, instead of overtaking them: a Return pressed right
## after a fast line would otherwise run the line before its last characters were typed.
func followHost(names, allowed, ordered)
    for name in names do
        var down = allowed and hostHolds(name)
        var state = heldKeys[name]          ## nil or false: not down; true: down on the matrix; "queued": went down behind the typed characters
        if down and not state then
            if ordered and keysBusy() then
                var key = KEY_AT[name]
                typedQueue.push([key[1], key[2], false])
                heldKeys[name] = "queued"
            else
                heldKeys[name] = true
                pressKey(name, true)
            end
        elseif state and not down then
            if state == true then
                pressKey(name, false)
            end
            heldKeys[name] = false
        end
    end
end

func anyHeld(names)
    for name in names do
        if heldKeys[name] then
            return true
        end
    end
    return false
end

func keysTick()
    followHost(HELD, true, true)
    var ctrlChord = hostHolds("ctrl") and not hostHolds("alt")
    followHost(HELD_WITH_CTRL, ctrlChord, false)
    var withKey = anyHeld(HELD)
    followHost(["shift", "alt"], withKey, false)
    followHost(["ctrl"], withKey or (ctrlChord and anyHeld(HELD_WITH_CTRL)), false)
    if pulse <> nil then
        pulseFrames -= 1
        if pulseFrames <= 0 then
            pressPulse(pulse, false)
            pulse = nil
            pulseFrames = -RELEASE_FRAMES
        end
    elseif pulseFrames < 0 then
        pulseFrames += 1
    elseif #typedQueue > 0 then
        pulse = typedQueue.dequeue()
        pressPulse(pulse, true)
        pulseFrames = PRESS_FRAMES
    end
end

func keysReset()
    typedQueue = []
    pulse = nil
    pulseFrames = 0
    heldKeys = {}
    keyCount = [0].repeat(64)
    clearKeys()
end
