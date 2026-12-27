## The CPC's keyboard and its joystick, which is a row of it, from the host's. The matrix is the machine's: 10 rows of 8 keys, the key at row r and column c being bit c of keyRows[r + 1]
## (../lib/keymatrix.ol). The host's letters, digits and named keys are held as long as the host holds them; a sign is typed as the key that makes it, with its SHIFT.
##
## COPY is F4, and only the first three of the function keys are there: F6 and up are the emulator's. The arrows are the cursor keys in BASIC. In a game (`inGame`, set by `powerOn`) they are the joystick, or the keys that the game has in its place (`playWith`), and the space bar is its fire button as well as itself, alt being the second one.

import "../lib/keymatrix.ol"

keyTable = {
    "up": [0, 0], "right": [0, 1], "down": [0, 2], "f3": [0, 5],
    "left": [1, 0], "f4": [1, 1], "f1": [1, 5], "f2": [1, 6],
    "delete": [2, 0], "[": [2, 1], "return": [2, 2], "]": [2, 3], "shift": [2, 5], "ctrl": [2, 7],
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

const JOYSTICK = ["joyup", "joyright", "joydown", "joyleft", "fire", "fire2"]
global gameKeys = {}            ## what the arrows, the space bar and alt are in a game

## The game is played with the keys of `stick`: up, right, down, left, then the two buttons.
func playWith(stick)
    gameKeys = {"up": [stick[1]], "right": [stick[2]], "down": [stick[3]], "left": [stick[4]], "space": ["space", stick[5]], "alt": [stick[6]]}
end
playWith(JOYSTICK)

const HELD = ["up", "down", "left", "right", "escape", "backspace", "delete", "f1", "f2", "f3", "f4"]

func pressCpc(name, down)
    var names = [name]
    if inGame and gameKeys.has(name) then
        names = gameKeys[name]
    end
    for n in names do
        if n <> "" then
            var key = keyTable[n]
            setKey(key[1], key[2], down)
        end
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
    pulseTick(frame)
end

func keysReset()
    keysResetState()
end
