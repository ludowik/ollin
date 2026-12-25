## The ZX81's keyboard from the host's. The matrix is the machine's: 8 half-rows of 5 keys (shift, z, x, c, v / a s d f g / q w e r t / 1 2 3 4 5 /
## 0 9 8 7 6 / p o i u y / enter l k j h / space . m n b), the key at row r and column c being bit c of keyRows[r + 1] (../lib/keymatrix.ol). Each
## key comes in by ONE way, since a desktop keyboard gives both a key and the character it produces, and taking both would type everything twice:
##  - the keys that produce no text are held on the matrix as long as the host holds them: return, and the keys that the ZX81 makes with SHIFT (the
##    arrows are SHIFT+5 to 8, backspace is SHIFT+0 and escape is the BREAK key, SHIFT+SPACE);
##  - a character typed (`keyboard.typed`, which a phone's keyboard also gives) is pressed on the matrix for a few frames, with SHIFT when the ZX81
##    needs it: the symbols are on the keys of the letters and the digits, shifted.
## The matrix and the way a line of BASIC is typed are those of ../lib/sinclairkeys.ol; the tables below are the ZX81's.

import "../lib/sinclairkeys.ol"

keyTable["."] = [7, 1]

## The characters that need SHIFT, and the key they are on.
signKeys = {
    ":": "z", ";": "x", "?": "c", "/": "v", ")": "o", "(": "i", "$": "u", "=": "l", "+": "k", "-": "j",
    "£": "space", ",": ".", ">": "m", "<": "n", "*": "b", [QUOTE]: "p"
}

## The keywords of BASIC: the key that gives it at the start of a line, and whether that key is shifted.
keywords = [
    ["UNPLOT", "w", false], ["SCROLL", "b", false], ["RETURN", "y", false], ["GOSUB", "h", false], ["PRINT", "p", false], ["INPUT", "i", false],
    ["CLEAR", "x", false], ["PAUSE", "m", false], ["PLOT", "q", false], ["POKE", "o", false], ["LOAD", "j", false], ["SAVE", "s", false],
    ["LIST", "k", false], ["GOTO", "g", false], ["NEXT", "n", false], ["COPY", "z", false], ["CONT", "c", false], ["RAND", "t", false],
    ["STOP", "a", true], ["SLOW", "d", true], ["FAST", "f", true], ["LPRINT", "s", true], ["LLIST", "g", true],
    ["NEW", "a", false], ["DIM", "d", false], ["FOR", "f", false], ["RUN", "r", false], ["REM", "e", false], ["CLS", "v", false],
    ["LET", "l", false], ["IF", "u", false]
]

## The words that SHIFT and a key give inside a line, those of the function mode (SHIFT and ENTER, then the key), and the signs of two characters that are one key too.
modeKey = "return"
lineWords = [["THEN", "3"], ["AND", "2"], ["TO", "4"], ["OR", "w"], ["STEP", "e"],
    ["SIN", "q", false], ["COS", "w", false], ["TAN", "e", false], ["INT", "r", false], ["RND", "t", false], ["STR$", "y", false], ["CHR$", "u", false], ["CODE", "i", false],
    ["PEEK", "o", false], ["TAB", "p", false], ["ASN", "a", false], ["ACS", "s", false], ["ATN", "d", false], ["SGN", "f", false], ["ABS", "g", false], ["SQR", "h", false],
    ["VAL", "j", false], ["LEN", "k", false], ["USR", "l", false], ["LN", "z", false], ["EXP", "x", false], ["AT", "c", false], ["INKEY$", "b", false], ["NOT", "n", false],
    ["PI", "m", false]
]
signPairs = [["<=", "r"], ["<>", "t"], [">=", "y"], ["**", "h"]]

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
        if (letter or (ch == "$" and hostWord <> "")) and not lineInString then
            hostWord += ch
            hostWordAge = 0
        else
            flushHostWord()
            if ch == NEWLINE then
                typeChar(ch)
                beginLine()
            else
                typeFragment(ch)
            end
        end
    end
end

## Once a frame (without a keyboard, as in the tests, only the typed characters): the held keys follow the host, and the typed characters go down and
## up in turn.
func keysTick(frame = nil)
    hostWordAge += 1
    if hostWordAge > 25 then
        flushHostWord()
    end
    ## The host gives its ENTER as a key and not as a character: it ends the word that is held back, which goes first, and the next one begins a line.
    if hostHolds("return") and not heldKeys["return"] then
        flushHostWord()
        beginLine()
    end
    followHost(["return"], true, true)
    followHost(COMBO_NAMES, true, false)
    pulseTick(pressPulse, frame)
end

func keysReset()
    sinclairReset()
    hostWord = ""
end
