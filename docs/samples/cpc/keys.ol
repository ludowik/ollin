## The CPC's keyboard and its joystick, which is a row of it, from the host's. The matrix is the machine's: 10 rows of 8 keys, the key at row r and column c being bit c of keyRows[r + 1]
## (../lib/keymatrix.ol). The host's letters, digits and named keys are held as long as the host holds them; a sign is typed as the key that makes it, with its SHIFT.
##
## COPY is F7. The arrows are the cursor keys in BASIC. In a game (`inGame`, set by `powerOn`) they are the joystick, and the space bar is its fire button as well as itself, alt being the second one.

import "../lib/keymatrix.ol"
import "../lib/firepad.ol"

keyTable = {
    "up": [0, 0], "right": [0, 1], "down": [0, 2], "f6": [0, 4], "f3": [0, 5],
    "left": [1, 0], "f7": [1, 1], "f5": [1, 4], "f1": [1, 5], "f2": [1, 6],
    "delete": [2, 0], "[": [2, 1], "return": [2, 2], "]": [2, 3], "f4": [2, 4], "shift": [2, 5], "ctrl": [2, 7],
    "^": [3, 0], "-": [3, 1], "@": [3, 2], "p": [3, 3], ";": [3, 4], ":": [3, 5], "/": [3, 6], ".": [3, 7],
    "0": [4, 0], "9": [4, 1], "o": [4, 2], "i": [4, 3], "l": [4, 4], "k": [4, 5], "m": [4, 6], ",": [4, 7],
    "8": [5, 0], "7": [5, 1], "u": [5, 2], "y": [5, 3], "h": [5, 4], "j": [5, 5], "n": [5, 6], "space": [5, 7],
    "6": [6, 0], "5": [6, 1], "r": [6, 2], "t": [6, 3], "g": [6, 4], "f": [6, 5], "b": [6, 6], "v": [6, 7],
    "4": [7, 0], "3": [7, 1], "e": [7, 2], "w": [7, 3], "s": [7, 4], "d": [7, 5], "c": [7, 6], "x": [7, 7],
    "1": [8, 0], "2": [8, 1], "escape": [8, 2], "q": [8, 3], "a": [8, 5], "z": [8, 7],
    "joyup": [9, 0], "joydown": [9, 1], "joyleft": [9, 2], "joyright": [9, 3], "fire": [9, 4], "fire2": [9, 5], "backspace": [9, 7]
}

## The characters that need SHIFT, and the key they are on.
const SHIFTED = {
    "!": "1", [QUOTE]: "2", "#": "3", "$": "4", "%": "5", "&": "6", "'": "7", "(": "8", ")": "9", "_": "0",
    "=": "-", "£": "^", "|": "@", "*": ":", "+": ";", "<": ",", ">": ".", "?": "/", "\{": "[", "}": "]", "`": BACKSLASH
}
keyTable[BACKSLASH] = [2, 6]

setMatrixRows(10)
pressFrames = 3
releaseFrames = 3

global inGame = false

## What the keys of the host are in a game.
const GAME_KEYS = {"up": ["joyup"], "down": ["joydown"], "left": ["joyleft"], "right": ["joyright"], "space": ["space", "fire"], "alt": ["fire2"]}
const HELD = ["up", "down", "left", "right", "escape", "backspace", "delete", "f1", "f2", "f3", "f4", "f5", "f6", "f7"]

func pressCpc(name, down)
    var names = [name]
    if inGame and GAME_KEYS[name] <> nil then
        names = GAME_KEYS[name]
    end
    for n in names do
        var key = keyTable[n]
        setKey(key[1], key[2], down)
    end
end
pressHook = pressCpc

## Queues the key that makes the character `ch`, with its SHIFT; a character the CPC cannot make is dropped. A pulse is [row, column, shift].
func typeChar(ch)
    var made = keyOfChar(ch, SHIFTED)
    if made <> nil then
        var key = keyTable[made[1]]
        typedQueue.push([key[1], key[2], made[2] or ch <> ch.lower()])
    end
end

## Once a frame (without a keyboard, as in the tests, only the typed characters): the held keys follow the host, and the typed characters go down and up in turn. The host's shift alone may belong to a
## sign, which has its own.
func keysTick(frame = nil)
    followHost(["return"], true, true)
    followPlain()
    followHost(HELD, true, false)
    followHost(["ctrl"], not altGr(), false)
    followHost(["alt"], inGame, false)
    followHost(["shift"], anyHeld(HOST_LETTERS) or anyHeld(HELD), false)
    pulseTick(pressShifted, frame)
end

const TOUCH_KEYPAD = DIGIT_ROWS.concat([["y", "0", "n"]])

const STICK_KEYS = ["joyup", "joyright", "joydown", "joyleft"]
global stickHeld = {}               ## what the controls of the touch screen hold

func holdByTouch(name, down)
    if (stickHeld[name] == true) <> down then
        stickHeld[name] = down
        pressKey(name, down)
    end
end

## The controls of the touch screen: the directions (bits 0 to 3: up, right, down, left), the two buttons, and the key of the keypad (nil for none).
func stickTick(dirs, fire, second, key)
    for i, name in STICK_KEYS do
        holdByTouch(name, (dirs & (1 << (i - 1))) <> 0)
    end
    holdByTouch("fire", fire)
    holdByTouch("fire2", second)
    for names in TOUCH_KEYPAD do
        for name in names do
            holdByTouch(name, key == name)
        end
    end
end

func keysReset()
    stickHeld = {}
    keysResetState()
end
