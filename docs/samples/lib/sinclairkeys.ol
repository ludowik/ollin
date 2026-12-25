## What the keyboards of the ZX81 and of the Spectrum have in common: the places of the keys on the matrix (keymatrix.ol) and what its port gives back, the keys that the
## host has and that they make with SHIFT, and a line of BASIC typed as the keys that make it. The keys give the keywords of BASIC at the start of a statement (P is
## PRINT): `typeLine` types a line with its keywords as the single keys they are. A machine adds its own key at row 7, column 1, and fills the tables declared below.

import "keymatrix.ol"

keyTable = {
    "shift": [0, 0], "z": [0, 1], "x": [0, 2], "c": [0, 3], "v": [0, 4],
    "a": [1, 0], "s": [1, 1], "d": [1, 2], "f": [1, 3], "g": [1, 4],
    "q": [2, 0], "w": [2, 1], "e": [2, 2], "r": [2, 3], "t": [2, 4],
    "1": [3, 0], "2": [3, 1], "3": [3, 2], "4": [3, 3], "5": [3, 4],
    "0": [4, 0], "9": [4, 1], "8": [4, 2], "7": [4, 3], "6": [4, 4],
    "p": [5, 0], "o": [5, 1], "i": [5, 2], "u": [5, 3], "y": [5, 4],
    "return": [6, 0], "l": [6, 1], "k": [6, 2], "j": [6, 3], "h": [6, 4],
    "space": [7, 0], "m": [7, 2], "n": [7, 3], "b": [7, 4]
}

pressFrames = 4             ## the ROM scans the keyboard once a frame and wants a key down for a couple of scans, then up again before the next one
releaseFrames = 4

const LOAD_TEXT = "LOAD " + QUOTE + QUOTE      ## the command that loads the tape in the drive, whatever its name

## The keys of the host that are made with SHIFT, and the key each is made with.
const COMBOS = { "backspace": "0", "left": "5", "down": "6", "up": "7", "right": "8", "escape": "space" }
const COMBO_NAMES = ["backspace", "left", "down", "up", "right", "escape"]

global signKey = "shift"        ## the key held with another for a sign or a word: the ZX81 has one shift, the Spectrum a second one for them
global signKeys = {}            ## character -> the key it is on, with `signKey`
global capitalsShifted = false  ## whether a capital letter is made with SHIFT (the ZX81 has only capitals)
global keywords = []            ## [word, key, whether `signKey` goes with it (nil: no)], at the start of a statement
global lineWords = []           ## [word, key, extended] inside a statement: `signKey` goes with it, or, when there is a third value, the mode that `modeKey` and `signKey` together start comes first (`extended` then says whether `signKey` goes with the key)
global modeKey = "shift"        ## the key that starts, with `signKey`, the mode of the functions: the extended mode of the Spectrum, the function mode of the ZX81
global signPairs = []           ## [sign of two characters, key], the same
global statementEnd = nil       ## the character after which a statement begins, nil for none

## What a port of the keyboard gives: the high byte of its address selects half-rows (a 0 selects), and a key that is down is a 0.
func halfRows(port)
    var down = 0
    for r = 0, 7 do
        if (port & (0x100 << r)) == 0 then
            down = down | keyRows[r + 1]
        end
    end
    return 0xE0 | (~down & 0x1F)
end

## The key of a name goes down or up: a key that is made with SHIFT goes with it.
func pressSinclair(name, down)
    var base = COMBOS[name]
    var key = keyTable[base or name]
    setKey(key[1], key[2], down)
    if base <> nil then
        setKey(0, 0, down)
    end
end
pressHook = pressSinclair

## A typed key is [row, column, whether SHIFT goes with it, whether `signKey` does].
func pressPulse(p, down)
    setKey(p[1], p[2], down)
    if p[3] then
        pressKey("shift", down)
    end
    if p[4] then
        pressKey(signKey, down)
    end
end

func pushKey(name, shift, sign)
    var key = keyTable[name]
    typedQueue.push([key[1], key[2], shift, sign])
end

## Queues the key that makes the character `ch`, with what it needs held; a character the machine cannot make is dropped.
func typeChar(ch)
    var made = keyOfChar(ch, signKeys)
    if made <> nil then
        pushKey(made[1], capitalsShifted and ch <> ch.lower(), made[2])
    end
end

## Queues a text to be typed key by key (a newline is ENTER). A letter is the letter's key, which at the start of a statement is a keyword.
func typeText(text)
    for i = 1, text.len() do
        typeChar(text.substr(i, 1))
    end
end

## The word of `words` (entries of [word, key...]) that `text` has at `at`, and stands alone there: not followed by a letter, unless its own end tells (CHR$).
func wordAt(text, at, words)
    for entry in words do
        var n = entry[1].len()
        if text.substr(at, n) == entry[1] then
            var after = text.substr(at + n, 1).lower()
            if after == "" or entry[1].endsWith("$") or not (after >= "a" and after <= "z") then
                return entry
            end
        end
    end
    return nil
end

global lineAtStart = true       ## the next thing typed begins a statement, where a keyword is one key
global lineInString = false     ## inside a string: every character is its own key

func beginLine()
    lineAtStart = true
    lineInString = false
end

## The entry of `lineWords` or of `signPairs` that `text` has at `at`, nil for none.
func signAt(text, at)
    var before = at > 1 and text.substr(at - 1, 1).lower() or " "
    if not (before >= "a" and before <= "z") then
        var word = wordAt(text, at, lineWords)
        if word <> nil then
            return word
        end
    end
    for pair in signPairs do
        if text.substr(at, 2) == pair[1] then
            return pair
        end
    end
    return nil
end

## Queues a piece of a line of BASIC as the keys that make it, carrying on from the state the pieces before it left: the digits of a line number, then its keyword as
## one key (the editor adds the space after it), and the rest key by key; the words and the signs that are one key with `signKey` are that key, and a statement after THEN
## or `statementEnd` begins with a keyword again. A space outside a string is left out: the editor puts its own.
func typeFragment(text)
    var i = 1
    var n = text.len()
    while i <= n do
        var ch = text.substr(i, 1)
        if lineInString then
            typeChar(ch)
            lineInString = ch <> QUOTE
            i += 1
        elseif ch == " " then
            i += 1
        elseif lineAtStart and ch >= "0" and ch <= "9" then
            typeChar(ch)
            i += 1
        else
            var keyword = lineAtStart and wordAt(text, i, keywords) or nil
            var sign = keyword == nil and signAt(text, i) or nil
            lineAtStart = false
            if keyword <> nil then
                pushKey(keyword[2], false, keyword[3])
                i += keyword[1].len()
            elseif sign <> nil then
                var extended = sign[3]
                if extended <> nil then
                    pushKey(modeKey, false, true)
                end
                pushKey(sign[2], false, extended == nil or extended)
                i += sign[1].len()
                lineAtStart = sign[1] == "THEN"
            else
                typeChar(ch)
                lineInString = ch == QUOTE
                lineAtStart = ch == statementEnd
                i += 1
            end
        end
    end
end

## Queues a whole line of BASIC.
func typeLine(text)
    beginLine()
    typeFragment(text)
end

## The same, and the ENTER that gives it to the machine: what is typed next begins a line.
func enterLine(text)
    typeLine(text)
    typeText(NEWLINE)
    beginLine()
end

func sinclairReset()
    keysResetState()
    beginLine()
end

const TOUCH_ROWS = [["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"], ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
                    ["a", "s", "d", "f", "g", "h", "j", "k", "l", "return"], ["shift", "z", "x", "c", "v", "b", "n", "m"]]

## The keys as a touch screen draws them (touchkeys.ol), row by row: [what is written on the key, its name, what `signKey` makes of it, the keyword it gives at the start of
## a statement], from the tables that say what a typed character is made of. `ownKey` is the machine's own key, `captions` what is written on a key that is not its name, and
## `legends` what `signKey` makes of the keys that no typed character needs.
func touchKeys(ownKey, captions, legends)
    var signs = legends.copy()
    var words = {}
    for ch, key in signKeys do
        signs[key] = ch
    end
    for entry in lineWords.filter(func(w) return w[3] == nil end).concat(signPairs) do
        signs[entry[2]] = entry[1]
    end
    for entry in keywords do
        if entry[3] then
            signs[entry[2]] = entry[1]
        else
            words[entry[2]] = entry[1]
        end
    end
    var rows = TOUCH_ROWS.copy()
    rows[4] = rows[4].concat([ownKey, "space"])
    return rows.map(func(row)
        return row.map(func(name) return [captions[name] or name.upper(), name, signs[name] or "", words[name] or ""] end)
    end)
end
