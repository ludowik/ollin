## The ZX81's keyboard from the host's (docs/samples/zx81/keys.ol): the keys a character is made of, a line of BASIC typed as the keys the ZX81 has for its
## keywords, the keys that need SHIFT, and the host's keys held on the matrix. The matrix itself (the counts of the keys held, the typed characters one
## after the other) is ../lib/keymatrix.ol's, tested with the Oric.

import "keys.ol"

import "../lib/emu_testlib.ol"

## The queue as text: "row,column" for a key, with a "+" when SHIFT goes with it.
func queued()
    var parts = []
    for p in typedQueue do
        parts.push("{p[1]},{p[2]}" + (if p[4] then "+" else ""))
    end
    typedQueue = []
    return parts.join(" ")
end

## What a character is made of

keysReset()
typeText("a1 ")
check("a letter, a digit and a space are one key each", queued(), "1,0 3,0 7,0")
typeText("A")
check("a capital is the letter's key: there is no caps lock", queued(), "1,0")
typeText("(" + QUOTE + "$" + "?:;")
check("a symbol is the key it is on, with SHIFT (I, P, U, C, Z and X)", queued(), "5,2+ 5,0+ 5,3+ 0,3+ 0,1+ 0,2+")
typeText("=+-*/<>,£")
check("and so are the operators (L, K, J, B, V, N, M, the full stop and SPACE)", queued(), "6,1+ 6,2+ 6,3+ 7,4+ 0,4+ 7,3+ 7,2+ 7,1+ 7,0+")
typeText("a" + NEWLINE + "~{}")
check("ENTER is a key, and what the ZX81 cannot make is dropped", queued(), "1,0 6,0")

## A line of BASIC

typeLine("10 PRINT " + QUOTE + "HI " + "A" + QUOTE)
check("the digits of the line number, PRINT as its one key, the string key by key (the space inside it too)", queued(), "3,0 4,0 5,0 5,0+ 6,4 5,2 7,0 1,0 5,0+")
typeLine("LOAD " + QUOTE + QUOTE)
check("a line with no number begins with its keyword (LOAD is J)", queued(), "6,3 5,0+ 5,0+")
typeLine("20 GOTO 10")
check("the spaces outside a string are left out", queued(), "3,1 4,0 1,4 3,0 4,0")
typeLine("30 IF A=1 THEN PRINT A")
check("THEN is SHIFT and 3, and a keyword after it is a key again", queued(), "3,2 4,0 5,3 1,0 6,1+ 3,0 3,2+ 5,0 1,0")

typeLine("40 IF A THEN GOTO10")
check("a digit right after a word ends it", queued(), "3,3 4,0 5,3 1,0 3,2+ 1,4 3,0 4,0")

typeLine("60 LET B=COS PI")
check("a function is SHIFT and ENTER, then its key", queued(), "4,4 4,0 6,1 7,4 6,1+ 6,0+ 2,1 6,0+ 7,2")
typeLine("60 PRINT CHR$X")
check("nothing has to come between a dollar and a letter", queued(), "4,4 4,0 5,0 6,0+ 5,3 0,2")
beginLine()
hostType("50 let a$=chr$ x")
flushHostWord()
check("on the host's keyboard too, the dollar being part of its name and of the variable's", queued(), "3,4 4,0 6,1 1,0 5,3+ 6,1+ 6,0+ 5,3 0,2")

## What the host's keyboard types: the same keys, with a word held back until it is whole.
keysReset()
hostType("print")
check("the letters of a word are held back, not typed as P, R, I, N, T", queued(), "")
hostType(" ")
check("the end of the word makes it the PRINT key", queued(), "5,0")
hostType("x" + QUOTE + "ab" + QUOTE)
check("what follows is typed key by key, the letters of a string at once", queued(), "0,2 5,0+ 1,0 7,4 5,0+")
hostType(NEWLINE)
check("ENTER ends the line, and the next one begins with a keyword again", queued(), "6,0")
hostType("goto")
for i = 1, 26 do
    keysTick()
end
check("a pause also ends a word", queued(), "")
check("(the key is down on the matrix once the queue is served)", keysBusy(), true)
keysReset()
hostType("10 if a then print ")
check("a line with a number, an IF, a THEN and a PRINT", queued(), "3,0 4,0 5,3 1,0 3,2+ 5,0")
keysReset()
check("a reset forgets a half-typed word", hostWord, "")
enterLine("RUN")
hostType("list ")
check("a line entered for the program leaves the next one to begin with a keyword", queued(), "2,3 6,0 6,2")
keysReset()
typeLine("20 FOR I=1 TO 9 STEP 2")
check("TO and STEP are one key each", queued().split(" ").filter(func(k) return k == "3,3+" or k == "2,2+" end).join(" "), "3,3+ 2,2+")
keysReset()
typeLine("IF A<>B**2")
check("so are the signs of two characters", queued(), "5,3 1,0 2,4+ 7,4 6,4+ 3,1")

## The host's ENTER, which is a key it holds and not a character
var hostHeld = {}
keyboard = fakeKeyboard(func() return hostHeld end)
keysReset()
hostType("run")
hostHeld["return"] = true
keysTick()
check("ENTER right after a word lets the word go first", [keyDown("r"), queued()].join(" "), "true 6,0")
hostHeld["return"] = false
keysReset()
hostType("x")
hostHeld["return"] = true
keysTick()
hostHeld["return"] = false
queued()
hostType("save ")
check("and the next line begins with a keyword again", queued(), "1,1")
keyboard = nil

## The keys that need SHIFT, and the host's

keysReset()
pressKey("left", true)
check("the left arrow is SHIFT and 5", keyDown("shift") and keyDown("5"), true)
pressKey("left", false)
check("and lets go of both", keyRows.join(","), "0,0,0,0,0,0,0,0")
for pair in [["backspace", "0"], ["down", "6"], ["up", "7"], ["right", "8"], ["escape", "space"]] do
    pressKey(pair[1], true)
    check("{pair[1]} is SHIFT and {pair[2]}", keyDown("shift") and keyDown(pair[2]), true)
    pressKey(pair[1], false)
end
check("nothing is left down", keyRows.join(","), "0,0,0,0,0,0,0,0")

var held = {}
keyboard = fakeKeyboard(func() return held end)
## A key let go stays down until it has been so for a few images.
func letGo(name)
    held[name] = false
    for i = 1, pressFrames do
        keysTick()
    end
end
held["left"] = true
keysTick()
check("a key the host holds is down on the matrix", keyDown("5") and keyDown("shift"), true)
letGo("left")
check("and goes up with it", keyRows.join(","), "0,0,0,0,0,0,0,0")

## A Return pressed right after a fast line takes its turn behind the characters still to be typed.
keysReset()
typeText("ab")
held["return"] = true
keysTick()
check("a Return the host holds does not overtake the characters waiting", keyDown("return"), false)
check("it queues behind them", queued(), "7,4 6,0")
held["return"] = false
for i = 1, 40 do
    keysTick()
end
keysReset()

## A typed character stays down for a few frames, then up, and the next waits its turn (the ROM wants a key down for a couple of its scans).
keysReset()
typeText("a")
keysTick()
check("a typed character goes down on the next frame", keyDown("a"), true)
for i = 1, pressFrames do
    keysTick()
end
check("and up after its time", keyDown("a"), false)
check("the queue is empty again", keysBusy(), true)
for i = 1, releaseFrames + 2 do
    keysTick()
end
check("until the gap is over", keysBusy(), false)

var touch = touchKeys(".", {}, {})
check("on the touch keyboard, a keyword that needs SHIFT is where the sign of its key is", touch[3][2].join(" "), "S s LPRINT SAVE")

print("zx81 keys: ALL GREEN")
