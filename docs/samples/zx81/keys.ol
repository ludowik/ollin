## The ZX81's keyboard from the host's. The matrix is the machine's: 8 half-rows of 5 keys (shift, z, x, c, v / a s d f g / q w e r t / 1 2 3 4 5 /
## 0 9 8 7 6 / p o i u y / enter l k j h / space . m n b), the key at row r and column c being bit c of keyRows[r + 1] (../lib/keymatrix.ol). Each
## key comes in by ONE way, since a desktop keyboard gives both a key and the character it produces, and taking both would type everything twice:
##  - the keys that produce no text are held on the matrix as long as the host holds them: return, and the keys that the ZX81 makes with SHIFT (the
##    arrows are SHIFT+5 to 8, backspace is SHIFT+0 and escape is the BREAK key, SHIFT+SPACE);
##  - a character typed (`keyboard.typed`, which a phone's keyboard also gives) is pressed on the matrix for a few frames, with SHIFT when the ZX81
##    needs it: the symbols are on the keys of the letters and the digits, shifted.
## The keys of the ZX81 give the keywords of BASIC at the start of a line (P is PRINT): a letter typed is that key, and `typeLine` types a line of
## BASIC with its keywords as the single keys they are.

import "../lib/keymatrix.ol"

const KEY_AT = {
    "shift": [0, 0], "z": [0, 1], "x": [0, 2], "c": [0, 3], "v": [0, 4],
    "a": [1, 0], "s": [1, 1], "d": [1, 2], "f": [1, 3], "g": [1, 4],
    "q": [2, 0], "w": [2, 1], "e": [2, 2], "r": [2, 3], "t": [2, 4],
    "1": [3, 0], "2": [3, 1], "3": [3, 2], "4": [3, 3], "5": [3, 4],
    "0": [4, 0], "9": [4, 1], "8": [4, 2], "7": [4, 3], "6": [4, 4],
    "p": [5, 0], "o": [5, 1], "i": [5, 2], "u": [5, 3], "y": [5, 4],
    "return": [6, 0], "l": [6, 1], "k": [6, 2], "j": [6, 3], "h": [6, 4],
    "space": [7, 0], ".": [7, 1], "m": [7, 2], "n": [7, 3], "b": [7, 4]
}

## The characters that need SHIFT, and the key they are on.
const SHIFTED = {
    ":": "z", ";": "x", "?": "c", "/": "v", ")": "o", "(": "i", "$": "u", "=": "l", "+": "k", "-": "j",
    "£": "space", ",": ".", ">": "m", "<": "n", "*": "b"
}

const QUOTE = string.fromCode(34)
const NEWLINE = string.fromCode(10)
SHIFTED[QUOTE] = "p"

const LOAD_TEXT = "LOAD " + QUOTE + QUOTE      ## the command that loads the tape in the drive, whatever its name

## The keys of the host that are made with SHIFT on the ZX81, and the key each is made with.
const COMBOS = { "backspace": "0", "left": "5", "down": "6", "up": "7", "right": "8", "escape": "space" }
const COMBO_NAMES = ["backspace", "left", "down", "up", "right", "escape"]

## The keywords of BASIC: the key that gives it at the start of a line, and whether that key is shifted.
const KEYWORDS = [
    ["UNPLOT", "w", false], ["SCROLL", "b", false], ["RETURN", "y", false], ["GOSUB", "h", false], ["PRINT", "p", false], ["INPUT", "i", false],
    ["CLEAR", "x", false], ["PAUSE", "m", false], ["PLOT", "q", false], ["POKE", "o", false], ["LOAD", "j", false], ["SAVE", "s", false],
    ["LIST", "k", false], ["GOTO", "g", false], ["NEXT", "n", false], ["COPY", "z", false], ["CONT", "c", false], ["RAND", "t", false],
    ["STOP", "a", true], ["SLOW", "d", true], ["FAST", "f", true], ["LPRINT", "s", true], ["LLIST", "g", true],
    ["NEW", "a", false], ["DIM", "d", false], ["FOR", "f", false], ["RUN", "r", false], ["REM", "e", false], ["CLS", "v", false],
    ["LET", "l", false], ["IF", "u", false]
]

## The words the shifted number keys give inside a line.
const INFIX = [["THEN", "3"], ["AND", "2"], ["TO", "4"], ["OR", "w"]]

keyTable = KEY_AT
pressFrames = 4             ## the ROM wants a key down for a couple of its scans (a frame each) and up again before the next one
releaseFrames = 4

## The key of a name goes down or up: a key the ZX81 makes with SHIFT goes with it.
func pressZx(name, down)
    var base = COMBOS[name]
    if base <> nil then
        var key = KEY_AT[base]
        setKey(key[1], key[2], down)
        setKey(0, 0, down)
        return
    end
    var key = KEY_AT[name]
    setKey(key[1], key[2], down)
end
pressHook = pressZx

func pressPulse(p, down)
    setKey(p[1], p[2], down)
    if p[3] then
        setKey(0, 0, down)
    end
end

## Queues the key that makes the character `ch`, with SHIFT when it needs it; a character the ZX81 cannot make is dropped.
func typeChar(ch)
    var shift = false
    if ch == " " then
        ch = "space"
    elseif ch == NEWLINE then
        ch = "return"
    elseif SHIFTED[ch] <> nil then
        ch = SHIFTED[ch]
        shift = true
    end
    var key = KEY_AT[ch.lower()]
    if key <> nil then
        typedQueue.push([key[1], key[2], shift])
    end
end

## Queues a text to be typed key by key (a newline is ENTER). A letter is the letter's key, which at the start of a line is a keyword.
func typeText(text)
    for i = 1, text.len() do
        typeChar(text.substr(i, 1))
    end
end

func typeKeyword(entry)
    var key = KEY_AT[entry[2]]
    typedQueue.push([key[1], key[2], entry[3]])
end

## The word of `words` (entries of [word, key...]) that `text` has at `at`, and stands alone there: not followed by a letter.
func wordAt(text, at, words)
    for entry in words do
        var n = entry[1].len()
        if text.substr(at, n) == entry[1] then
            var after = text.substr(at + n, 1)
            if after == "" or after == " " or after == QUOTE or after == NEWLINE then
                return entry
            end
        end
    end
    return nil
end

global lineAtStart = true       ## the next thing typed begins a statement, where a keyword is one key
global lineInString = false     ## inside a string: every character is its own key

## Queues a piece of a line of BASIC as the keys that make it, carrying on from the state the pieces before it left: the digits of a line number, then
## its keyword as one key (the editor adds the space after it), and the rest key by key; THEN, TO, AND and OR are the shifted keys they are, and a
## statement after THEN begins with a keyword again. A space outside a string is left out: the ZX81 ignores it.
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
        elseif lineAtStart then
            var entry = wordAt(text, i, KEYWORDS)
            if entry <> nil then
                typeKeyword(entry)
                i += entry[1].len()
            end
            lineAtStart = false
        else
            var infix = nil
            if i == 1 or text.substr(i - 1, 1) == " " then
                infix = wordAt(text, i, INFIX)
            end
            if infix <> nil then
                var key = KEY_AT[infix[2]]
                typedQueue.push([key[1], key[2], true])
                i += infix[1].len()
                if infix[1] == "THEN" then
                    lineAtStart = true
                end
            else
                typeChar(ch)
                if ch == QUOTE then
                    lineInString = true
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

func flushHostWord()
    if hostWord <> "" then
        typeFragment(hostWord.upper())
        hostWord = ""
    end
end

## What the host's keyboard types: a word is held back until it is whole (a non-letter, or a pause), so that "print" is the PRINT key and not P, R, I, N, T;
## the ENTER of the line starts the next one.
func hostType(text)
    for i = 1, text.len() do
        var ch = text.substr(i, 1)
        var letter = (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z")
        if letter and not lineInString then
            hostWord += ch
            hostWordAge = 0
        else
            flushHostWord()
            if ch == NEWLINE then
                typeChar(ch)
                lineAtStart = true
                lineInString = false
            else
                typeFragment(ch)
            end
        end
    end
end

## Once a frame (without a keyboard, as in the tests, only the typed characters): the held keys follow the host, and the typed characters go down and
## up in turn.
func keysTick()
    hostWordAge += 1
    if hostWordAge > 25 then
        flushHostWord()
    end
    followHost(["return"], true, true)
    followHost(COMBO_NAMES, true, false)
    pulseTick(pressPulse)
end

func keysReset()
    keysResetState()
    hostWord = ""
    lineAtStart = true
    lineInString = false
end
