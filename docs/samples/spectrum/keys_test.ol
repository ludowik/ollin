## The Spectrum's keyboard from the host's (docs/samples/spectrum/keys.ol): the keys a character is made of, a line of BASIC typed as the keys the Spectrum has for its
## keywords, the keys that need a shift, the host's keys held on the matrix, and what the machine's port gives back. The matrix itself (the counts of the keys held, the
## typed characters one after the other) is ../lib/keymatrix.ol's, tested with the Oric.

import "machine.ol"
import "keys.ol"
import "../lib/emu_testlib.ol"

## The queue as text: "row,column" for a key, with "c" when CAPS SHIFT goes with it and "s" when SYMBOL SHIFT does.
func queued()
    var parts = []
    for p in typedQueue do
        parts.push("{p[1]},{p[2]}" + (if p[3] then "c" else "") + (if p[4] then "s" else ""))
    end
    typedQueue = []
    return parts.join(" ")
end

## What a character is made of
keysReset()
typeText("a1 ")
check("a letter, a digit and a space are one key each", queued(), "1,0 3,0 7,0")
typeText("A")
check("a capital is the letter with CAPS SHIFT", queued(), "1,0c")
typeText("$")
check("a symbol is its key with SYMBOL SHIFT ($ is 4)", queued(), "3,3s")
typeText(QUOTE + ";" + "-")
check("a quote is P, a semicolon O, a minus J, all shifted", queued(), "5,0s 5,1s 6,3s")
typeText(NEWLINE)
check("a newline is ENTER", queued(), "6,0")
typeText("{}~")
check("a character the Spectrum cannot make with two keys is dropped", queued(), "")

## A line of BASIC
typeLine("PRINT 6*7")
check("PRINT is the P key, and the rest key by key: 6, * is SYMBOL SHIFT B, 7", queued(), "5,0 4,4 7,4s 4,3")
typeLine("10 PRINT " + QUOTE + "Hi" + QUOTE)
check("a line number is digits, then the keyword, and a string is every character as it is", queued(), "3,0 4,0 5,0 5,0s 6,4c 5,2 5,0s")
typeLine("LOAD " + QUOTE + QUOTE)
check("LOAD is the J key, and the two quotes", queued(), "6,3 5,0s 5,0s")
typeLine("IF a=1 THEN PRINT 2")
check("a keyword, a variable, =, a digit, THEN with SYMBOL SHIFT, and a keyword again after it", queued(), "5,3 1,0 6,1s 3,0 1,4s 5,0 3,1")
typeLine("FOR i=1 TO 3")
check("TO is a word of SYMBOL SHIFT too", queued(), "1,3 5,2 6,1s 3,0 1,3s 3,2")
typeLine("a<=b")
check("<= is one key with SYMBOL SHIFT", queued(), "1,0 2,0s 7,4")
typeLine("BEEP VAL$")
check("a word of the extended mode is the two shifts, then its key, with SYMBOL SHIFT or not; VAL$ is not VAL", queued(), "0,0s 0,1s 0,0s 6,3s")
typeLine("x: PRINT 1")
check("a colon begins a new statement: PRINT is a keyword again", queued(), "0,2 0,1s 5,0 3,0")
typeLine("PRINTER")
check("a word that only begins with a keyword is not one: its letters are typed one by one, as capitals", queued(), "5,0c 2,3c 5,2c 7,3c 2,4c 2,2c 2,3c")

## The matrix, and what the port gives
keysReset()
pressKey("return", true)
checkHex("a key down is a 0 in its half-row (ENTER, row 6, bit 0)", ioInSpectrum(0xBFFE), 0xFE)
checkHex("the other half-rows do not show it", ioInSpectrum(0xFEFE), 0xFF)
checkHex("a port selecting two half-rows shows both", ioInSpectrum(0xBEFE), 0xFE)
pressKey("a", true)
checkHex("A is in the second half-row", ioInSpectrum(0xFDFE), 0xFE)
checkHex("a port that selects no row (the high byte is all ones) shows no key", ioInSpectrum(0xFFFE), 0xFF)
checkHex("all the half-rows at once show every key down: ENTER and A", ioInSpectrum(0x00FE), 0xFE)
checkHex("a port with bit 0 set is not the keyboard: the bus is not driven", ioInSpectrum(0xBFFF), 0xFF)
pressKey("return", false)
pressKey("a", false)

## The host's keys
var held = {}
keyboard = fakeKeyboard(func() return held end)
## A key let go stays down until it has been so for a few images.
func letGo(name)
    held[name] = false
    for i = 1, pressFrames do
        keysTick()
    end
end
keysReset()
held["o"] = true
keysTick()
check("a held key goes down on the matrix", keyDown("o"), true)
letGo("o")
check("and up with the host's", keyDown("o"), false)
held["left"] = true
keysTick()
check("the left arrow is CAPS SHIFT and 5", keyDown("shift") and keyDown("5"), true)
letGo("left")
plainArrows = true
held["left"] = true
keysTick()
check("for a game the left arrow is the key 5 alone: CAPS SHIFT with it is a key of the bottom row, a jump", keyDown("5") and not keyDown("shift"), true)
letGo("left")
plainArrows = false
held["escape"] = true
keysTick()
check("escape is BREAK: CAPS SHIFT and space", keyDown("shift") and keyDown("space"), true)
letGo("escape")
check("and everything is up again", keyDown("shift") or keyDown("space") or keyDown("5"), false)
held["shift"] = true
keysTick()
check("the host's shift alone is not CAPS SHIFT: it may belong to a character", keyDown("shift"), false)
held["a"] = true
keysTick()
check("with a letter it is", keyDown("shift") and keyDown("a"), true)
held["a"] = false
letGo("shift")
held["ctrl"] = true
keysTick()
check("ctrl is SYMBOL SHIFT", keyDown("symbol"), true)
letGo("ctrl")
check("and lets go", keyDown("symbol"), false)

## Characters typed on the host
keysReset()
held["o"] = true
hostType("o")
check("a character whose key the host holds is not typed again", queued(), "")
held["o"] = false
hostType("o")
check("one it does not hold is", queued(), "5,1")
held["1"] = true
hostType("&")
keysTick()
keysTick()
check("a digit's key that types a sign, on a French keyboard, is the sign alone", keyDown("1") or not keyDown("6"), false)
hostType("1")
check("and one that types its digit is held", queued(), "")
keysTick()
check("on the matrix", keyDown("1"), true)
letGo("1")
check("until the host lets go", keyDown("1"), false)
hostType("$")
check("a symbol is always typed: its key is not the character", queued(), "3,3s")

## The keys that follow the typed ones
keysReset()
typeText("a")
held["return"] = true
keysTick()
check("a held ENTER takes its turn behind the characters already waiting: the first of them is down, ENTER is not", keyDown("a") and not keyDown("return"), true)
check("and is queued after them", queued(), "6,0")
held["return"] = false
keysReset()
held["escape"] = true
holdOff()
keysTick()
check("escape, when it answered a question, does not break into the program", keyRows.join(","), "0,0,0,0,0,0,0,0")
letGo("escape")
held["escape"] = true
keysTick()
check("it does the next time", keyRows.join(","), "1,0,0,0,0,0,0,1")
held["escape"] = false
keysReset()
keyboard = nil

## The keys of the touch screen
var touch = touchKeys("symbol", {"symbol": "SYM"}, {"1": "EDIT"})
check("a key of the touch screen says its sign and its keyword", touch[2][1].join(" "), "Q q <= PLOT")
check("a word of SYMBOL SHIFT is on its key too", touch[3][5].join(" "), "G g THEN GOTO")
check("the machine's own key is beside the space, under its caption", touch[4][9].join(" "), "SYM symbol  ")
check("a legend that no typed character needs is given, a sign of the table stays", touch[1][1][3] + touch[1][2][3], "!@")

print("spectrum keys: ALL GREEN")
