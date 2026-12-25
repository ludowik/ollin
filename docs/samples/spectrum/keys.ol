## The Spectrum's keyboard from the host's. The matrix is the machine's: 8 half-rows of 5 keys (caps shift, z, x, c, v / a s d f g / q w e r t / 1 2 3 4 5 /
## 0 9 8 7 6 / p o i u y / enter l k j h / space, symbol shift, m n b), the key at row r and column c being bit c of keyRows[r + 1] (../lib/keymatrix.ol).
## A key reaches the matrix by one of two ways, since a desktop keyboard gives both a key and the character it produces:
##  - the letters, the digits, the space and return are held on the matrix as long as the host holds them (`keyboard.isDown`, by name): that is what a game
##    reads, and a key typed fast enough not to be seen down is typed as a character. The arrows, backspace and escape are made with CAPS SHIFT, as the Spectrum
##    has them (CAPS SHIFT and 5 to 8, 0, and space for BREAK). The host's shift goes with a letter or with those keys, as the CAPS SHIFT of a capital, and
##    ctrl and alt are the SYMBOL SHIFT;
##  - a character typed (`keyboard.typed`, which a phone's keyboard also gives) that no held key accounts for is pressed on the matrix for a few frames, with the
##    shift the Spectrum needs: the symbols are on the keys of the letters and the digits, shifted by SYMBOL SHIFT.
## The matrix and the way a line of BASIC is typed are those of ../lib/sinclairkeys.ol; the tables below are the Spectrum's.

import "../lib/sinclairkeys.ol"

keyTable["symbol"] = [7, 1]
signKey = "symbol"
capitalsShifted = true
statementEnd = ":"

## The characters that need SYMBOL SHIFT, and the key they are on.
signKeys = {
    "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "&": "6", "'": "7", "(": "8", ")": "9", "_": "0",
    "<": "r", ">": "t", ";": "o", "-": "j", "+": "k", "=": "l", ":": "z", "£": "x", "?": "c", "/": "v", "*": "b", ",": "n", ".": "m", "^": "h", [QUOTE]: "p"
}

const LETTERS = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z"]
const HELD_PLAIN = LETTERS.concat(["0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "space"])

## The keywords of BASIC: the key that gives it at the start of a statement.
keywords = [
    ["PLOT", "q"], ["DRAW", "w"], ["REM", "e"], ["RUN", "r"], ["RAND", "t"], ["RETURN", "y"], ["IF", "u"], ["INPUT", "i"], ["POKE", "o"], ["PRINT", "p"],
    ["NEW", "a"], ["SAVE", "s"], ["DIM", "d"], ["FOR", "f"], ["GOTO", "g"], ["GOSUB", "h"], ["LOAD", "j"], ["LIST", "k"], ["LET", "l"],
    ["COPY", "z"], ["CLEAR", "x"], ["CONT", "c"], ["CLS", "v"], ["BORDER", "b"], ["NEXT", "n"], ["PAUSE", "m"]
]

## The words that SYMBOL SHIFT and a key give anywhere in a line, then those of the extended mode (CAPS SHIFT and SYMBOL SHIFT, then the key, with SYMBOL SHIFT or not).
lineWords = [["AND", "y"], ["OR", "u"], ["AT", "i"], ["STOP", "a"], ["NOT", "s"], ["STEP", "d"], ["THEN", "g"], ["TO", "f"],
    ["VAL$", "j", true], ["READ", "a", false], ["BIN", "b", false], ["DATA", "d", false], ["TAN", "e", false], ["SGN", "f", false], ["ABS", "g", false], ["SQR", "h", false],
    ["CODE", "i", false], ["VAL", "j", false], ["LEN", "k", false], ["USR", "l", false], ["PI", "m", false], ["PEEK", "o", false], ["TAB", "p", false],
    ["SIN", "q", false], ["INT", "r", false], ["RESTORE", "s", false], ["RND", "t", false], ["COS", "w", false], ["EXP", "x", false],
    ["LN", "z", false], ["INKEY$", "n", false], ["CHR$", "u", false], ["STR$", "y", false], ["BRIGHT", "b", true], ["PAPER", "c", true],
    ["ATN", "e", true], ["CIRCLE", "h", true], ["IN", "i", true], ["ATTR", "l", true], ["INVERSE", "m", true], ["OVER", "n", true], ["OUT", "o", true],
    ["ASN", "q", true], ["VERIFY", "r", true], ["MERGE", "t", true], ["FLASH", "v", true], ["ACS", "w", true], ["INK", "x", true], ["BEEP", "z", true],
    ["FN", "2", true], ["LINE", "3", true], ["POINT", "8", true], ["SCREEN$", "k", true], ["DEF FN", "1", true]
]

## The signs of two characters, which are one key with SYMBOL SHIFT.
signPairs = [["<=", "q"], ["<>", "w"], [">=", "e"]]

## The arrows are the keys 5 to 8 with CAPS SHIFT, which is what the editor of BASIC wants, but a game reads them as the digit keys alone, and a CAPS SHIFT held
## with them is a key of the bottom row, which Manic Miner takes for a jump. So for a program that is
## a game (`plainArrows`, set by `powerOn`) the arrows are the digit keys alone.
global plainArrows = false
const ARROWS = ["left", "down", "up", "right"]

## The key of a name goes down or up: ctrl and alt are SYMBOL SHIFT, and an arrow of a game is its digit.
func pressSpectrum(name, down)
    if name == "ctrl" or name == "alt" then
        name = "symbol"
    elseif plainArrows and ARROWS.has(name) then
        name = COMBOS[name]
    end
    pressSinclair(name, down)
end
pressHook = pressSpectrum

## What the host's keyboard typed that no held key has covered: a character the host's keys do not hold is pressed for a few frames. A held key is followed by
## `keysTick` as long as it is down, which is what a game needs, so the character it types is not pressed a second time.
func hostType(text)
    for i = 1, text.len() do
        var ch = text.substr(i, 1)
        var plain = keyOfChar(ch, {})
        if plain == nil or not hostHolds(plain[1]) then
            typeChar(ch)
        end
    end
end

## Once a frame (without a keyboard, as in the tests, only the typed characters): the held keys follow the host, and the typed characters go down and up in turn.
func keysTick(frame = nil)
    followHost(["return"], true, true)
    followHost(HELD_PLAIN, true, false)
    followHost(COMBO_NAMES, true, false)
    var withKey = anyHeld(LETTERS) or anyHeld(COMBO_NAMES)
    followHost(["shift"], withKey, false)
    followHost(["ctrl", "alt"], true, false)
    pulseTick(pressPulse, frame)
end

func keysReset()
    sinclairReset()
end
