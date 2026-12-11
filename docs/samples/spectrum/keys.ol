## The Spectrum's keyboard from the host's. The matrix is the machine's: 8 half-rows of 5 keys (caps shift, z, x, c, v / a s d f g / q w e r t / 1 2 3 4 5 /
## 0 9 8 7 6 / p o i u y / enter l k j h / space, symbol shift, m n b), the key at row r and column c being bit c of keyRows[r + 1] (../lib/keymatrix.ol).
## A key reaches the matrix by one of two ways, since a desktop keyboard gives both a key and the character it produces:
##  - the letters, the digits, the space and return are held on the matrix as long as the host holds them (`keyboard.isDown`, by name): that is what a game
##    reads, and a key typed fast enough not to be seen down is typed as a character. The arrows, backspace and escape are made with CAPS SHIFT, as the Spectrum
##    has them (CAPS SHIFT and 5 to 8, 0, and space for BREAK). The host's shift goes with a letter or with those keys, as the CAPS SHIFT of a capital, and
##    ctrl and alt are the SYMBOL SHIFT;
##  - a character typed (`keyboard.typed`, which a phone's keyboard also gives) that no held key accounts for is pressed on the matrix for a few frames, with the
##    shift the Spectrum needs: the symbols are on the keys of the letters and the digits, shifted by SYMBOL SHIFT.
## The keys give the keywords of BASIC at the start of a statement (P is PRINT): `typeLine` types a line of BASIC with its keywords as the single keys they are.

import "../lib/keymatrix.ol"

const KEY_AT = {
    "shift": [0, 0], "z": [0, 1], "x": [0, 2], "c": [0, 3], "v": [0, 4],
    "a": [1, 0], "s": [1, 1], "d": [1, 2], "f": [1, 3], "g": [1, 4],
    "q": [2, 0], "w": [2, 1], "e": [2, 2], "r": [2, 3], "t": [2, 4],
    "1": [3, 0], "2": [3, 1], "3": [3, 2], "4": [3, 3], "5": [3, 4],
    "0": [4, 0], "9": [4, 1], "8": [4, 2], "7": [4, 3], "6": [4, 4],
    "p": [5, 0], "o": [5, 1], "i": [5, 2], "u": [5, 3], "y": [5, 4],
    "return": [6, 0], "l": [6, 1], "k": [6, 2], "j": [6, 3], "h": [6, 4],
    "space": [7, 0], "symbol": [7, 1], "m": [7, 2], "n": [7, 3], "b": [7, 4]
}

const QUOTE = string.fromCode(34)
const NEWLINE = string.fromCode(10)

## The characters that need SYMBOL SHIFT, and the key they are on.
const SHIFTED = {
    "!": "1", "@": "2", "#": "3", "$": "4", "%": "5", "&": "6", "'": "7", "(": "8", ")": "9", "_": "0",
    "<": "r", ">": "t", ";": "o", "-": "j", "+": "k", "=": "l", ":": "z", "£": "x", "?": "c", "/": "v", "*": "b", ",": "n", ".": "m", "^": "h"
}
SHIFTED[QUOTE] = "p"

## The keys of the host that are made with CAPS SHIFT on the Spectrum, and the key each is made with.
const COMBOS = { "backspace": "0", "left": "5", "down": "6", "up": "7", "right": "8", "escape": "space" }
const COMBO_NAMES = ["backspace", "left", "down", "up", "right", "escape"]
const HELD_PLAIN = ["a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v", "w", "x", "y", "z",
                    "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "space"]
global LETTERS = []
for i = 1, 26 do
    LETTERS.push(HELD_PLAIN[i])
end

## The keywords of BASIC: the key that gives it at the start of a statement.
const KEYWORDS = [
    ["PLOT", "q"], ["DRAW", "w"], ["REM", "e"], ["RUN", "r"], ["RAND", "t"], ["RETURN", "y"], ["IF", "u"], ["INPUT", "i"], ["POKE", "o"], ["PRINT", "p"],
    ["NEW", "a"], ["SAVE", "s"], ["DIM", "d"], ["FOR", "f"], ["GOTO", "g"], ["GOSUB", "h"], ["LOAD", "j"], ["LIST", "k"], ["LET", "l"],
    ["COPY", "z"], ["CLEAR", "x"], ["CONT", "c"], ["CLS", "v"], ["BORDER", "b"], ["NEXT", "n"], ["PAUSE", "m"]
]

## The words that SYMBOL SHIFT and a key give anywhere in a line.
const SYMBOL_WORDS = [["AND", "y"], ["OR", "u"], ["AT", "i"], ["STOP", "a"], ["NOT", "s"], ["STEP", "d"], ["THEN", "g"], ["TO", "f"]]

## The signs of two characters, which are one key with SYMBOL SHIFT.
const SIGNS = [["<=", "q"], ["<>", "w"], [">=", "e"]]

keyTable = KEY_AT
pressFrames = 4             ## the ROM scans the keyboard once a frame and wants a key down for a couple of scans, then up again before the next one
releaseFrames = 4

## The arrows are the keys 5 to 8 with CAPS SHIFT, which is what the editor of BASIC wants, but a game reads them as the digit keys alone, and a CAPS SHIFT held
## with them is a key of the bottom row, which Manic Miner takes for a jump (the player jumped without stopping while an arrow was held). So for a program that
## is a game (`plainArrows`, set by the program that starts it) the arrows are the digit keys alone.
global plainArrows = false
const ARROWS = ["left", "down", "up", "right"]

## The key of a name goes down or up: a key the Spectrum makes with CAPS SHIFT goes with it, and ctrl and alt are SYMBOL SHIFT.
func pressSpectrum(name, down)
    var base = COMBOS[name]
    if base <> nil then
        var key = KEY_AT[base]
        setKey(key[1], key[2], down)
        if not (plainArrows and ARROWS.has(name)) then
            setKey(0, 0, down)
        end
        return
    end
    if name == "ctrl" or name == "alt" then
        setKey(7, 1, down)
        return
    end
    var key = KEY_AT[name]
    setKey(key[1], key[2], down)
end
pressHook = pressSpectrum

## A typed key is [row, column, caps shift, symbol shift].
func pressPulse(p, down)
    setKey(p[1], p[2], down)
    if p[3] then
        setKey(0, 0, down)
    end
    if p[4] then
        setKey(7, 1, down)
    end
end

func pushKey(name, caps, symbol)
    var key = KEY_AT[name]
    typedQueue.push([key[1], key[2], caps, symbol])
end

## Queues the key that makes the character `ch`, with the shift it needs; a character the Spectrum cannot make is dropped.
func typeChar(ch)
    if ch == " " then
        pushKey("space", false, false)
    elseif ch == NEWLINE then
        pushKey("return", false, false)
    elseif SHIFTED[ch] <> nil then
        pushKey(SHIFTED[ch], false, true)
    elseif KEY_AT[ch.lower()] <> nil then
        pushKey(ch.lower(), ch <> ch.lower(), false)
    end
end

## Queues a text to be typed key by key (a newline is ENTER). A letter is the letter's key, which at the start of a statement is a keyword.
func typeText(text)
    for i = 1, text.len() do
        typeChar(text.substr(i, 1))
    end
end

## The word of `words` (entries of [word, key]) that `text` has at `at`, and stands alone there: not followed by a letter.
func wordAt(text, at, words)
    for entry in words do
        var n = entry[1].len()
        if text.substr(at, n) == entry[1] then
            var after = text.substr(at + n, 1).lower()
            if after == "" or not (after >= "a" and after <= "z") then
                return entry
            end
        end
    end
    return nil
end

global lineAtStart = true       ## the next thing typed begins a statement, where a keyword is one key
global lineInString = false     ## inside a string: every character is its own key

## Queues a piece of a line of BASIC as the keys that make it: the digits of a line number, then its keyword as one key (the editor adds the space after it),
## and the rest key by key; THEN, TO, AND and the other words of SYMBOL SHIFT are the keys they are, and a statement after THEN or a colon begins with a keyword
## again. A space outside a string is left out: the editor puts its own.
func typeFragment(text)
    var i = 1
    var n = text.len()
    while i <= n do
        var ch = text.substr(i, 1)
        if lineInString then
            typeChar(ch)
            if ch == QUOTE then
                lineInString = false
            end
            i += 1
        elseif ch == " " then
            i += 1
        elseif lineAtStart and ch >= "0" and ch <= "9" then
            typeChar(ch)
            i += 1
        elseif lineAtStart and wordAt(text, i, KEYWORDS) <> nil then
            var entry = wordAt(text, i, KEYWORDS)
            pushKey(entry[2], false, false)
            i += entry[1].len()
            lineAtStart = false
        else
            lineAtStart = false
            var word = nil
            if i == 1 or text.substr(i - 1, 1) == " " then
                word = wordAt(text, i, SYMBOL_WORDS)
            end
            var sign = nil
            for s in SIGNS do
                if text.substr(i, 2) == s[1] then
                    sign = s
                end
            end
            if word <> nil then
                pushKey(word[2], false, true)
                i += word[1].len()
                if word[1] == "THEN" then
                    lineAtStart = true
                end
            elseif sign <> nil then
                pushKey(sign[2], false, true)
                i += 2
            else
                typeChar(ch)
                if ch == QUOTE then
                    lineInString = true
                elseif ch == ":" then
                    lineAtStart = true
                end
                i += 1
            end
        end
    end
end

## Queues a whole line of BASIC.
func typeLine(text)
    lineAtStart = true
    lineInString = false
    typeFragment(text)
end

global hostWord = ""            ## the letters typed on the host's keyboard that may be a keyword, which only the end of the word tells
global hostWordAge = 0          ## frames since the last of them

## What the host's keyboard typed that no held key has covered: a character the host's keys do not hold is pressed for a few frames. A held key is followed by
## `keysTick` as long as it is down, which is what a game needs, so the character it types is not pressed a second time.
func hostType(text)
    for i = 1, text.len() do
        var ch = text.substr(i, 1)
        var plain = ch == NEWLINE and "return" or (ch == " " and "space" or ch.lower())
        if KEY_AT[plain] == nil or not hostHolds(plain) then
            typeChar(ch)
        end
    end
end

## Once a frame (without a keyboard, as in the tests, only the typed characters): the held keys follow the host, and the typed characters go down and up in turn.
func keysTick()
    followHost(["return"], true, true)
    followHost(HELD_PLAIN, true, false)
    followHost(COMBO_NAMES, true, false)
    var withKey = anyHeld(LETTERS) or anyHeld(COMBO_NAMES)
    followHost(["shift"], withKey, false)
    followHost(["ctrl", "alt"], true, false)
    pulseTick(pressPulse)
end

func keysReset()
    keysResetState()
    lineAtStart = true
    lineInString = false
end
