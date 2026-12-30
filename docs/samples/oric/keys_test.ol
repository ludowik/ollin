## The keyboard of the host onto the Oric's matrix (docs/samples/oric/keys.ol): what a typed text presses, with SHIFT where the Oric needs it, and
## how several sources holding the same key add up.

import "session.ol"
import "keys.ol"
import "../lib/emu_testlib.ol"

## Runs the queue of typed characters and records, one string per character, the keys that were down at its peak.
func pressedWhileTyping(text)
    keysReset()
    typeText(text)
    var seen = []
    var before = ""
    var guard = 0
    while keysBusy() and guard < 1000 do
        keysTick()
        var now = ""
        for name in ["a", "1", "space", "return", "shift", "-", "'", "7"] do
            if keyDown(name) then
                now += name + "+"
            end
        end
        if now <> "" and now <> before then
            seen.push(now)
        end
        before = now
        guard += 1
    end
    return seen.join(" ")
end

check("a letter is its key", pressedWhileTyping("a"), "a+")
check("a small letter is its plain key", pressedWhileTyping("a"), "a+")
check("a capital takes shift while the CAPS lock is off", pressedWhileTyping("A"), "shift+ a+shift+")
for i = 0, 3 do
    mem[TEXT_SCREEN + 36 + i + 1] = "CAPS".substr(i + 1, 1).code()
end
check("and the plain key while it is on", pressedWhileTyping("A"), "a+")
check("a small letter too: the lock decides", pressedWhileTyping("a"), "a+")
for i = 0, 3 do
    mem[TEXT_SCREEN + 36 + i + 1] = 0
end
check("a digit", pressedWhileTyping("1"), "1+")
check("a space", pressedWhileTyping(" "), "space+")
check("a newline is return", pressedWhileTyping(NEWLINE), "return+")
check("a character that needs SHIFT presses it first, or the ROM could take the plain key", pressedWhileTyping("!"), "shift+ 1+shift+")
check("the double quote is SHIFT and the quote key", pressedWhileTyping(QUOTE), "shift+ shift+'+")
check("the underscore is SHIFT and the minus key", pressedWhileTyping("_"), "shift+ shift+-+")
check("two characters go down one after the other", pressedWhileTyping("a1"), "a+ 1+")
check("two equal characters are told apart by a gap", pressedWhileTyping("77"), "7+ 7+")
check("a character the Oric cannot make is dropped", pressedWhileTyping("é"), "")
check("and the line goes on", pressedWhileTyping("éa"), "a+")
check("nothing is left down at the end", keyRows.join(","), "0,0,0,0,0,0,0,0")

## Sources that hold the same key add up: letting go of one does not release the key.
keysReset()
setKey(0, 0, true)
setKey(0, 0, true)
setKey(0, 0, false)
check("a key held by two sources stays down when one lets go", keyRows[1], 1)
setKey(0, 0, false)
check("and goes up when the last does", keyRows[1], 0)
setKey(0, 0, false)
setKey(0, 0, true)
check("an extra release does not make the next press free", keyRows[1], 1)
setKey(0, 0, false)

## A typed character on a key the host holds does not let it go (the case of a desktop keyboard, which gives a key and a character together).
keysReset()
var a = KEY_AT["a"]
setKey(a[1], a[2], true)
typeText("a")
for i = 1, 30 do
    keysTick()
end
check("the key is still down after the character is typed", keyDown("a"), true)
setKey(a[1], a[2], false)
check("and up when the host lets go", keyDown("a"), false)

## What the host holds. A key that makes text is left to the typed character, so a real keystroke is pressed once, not twice.
var held = {}
keyboard = fakeKeyboard(func() return held end)
func hold(names)
    held = {}
    keysReset()
    for n in names do
        held[n] = true
    end
    keysTick()
end
hold(["8"])
check("a digit held on the host is not pressed: its character is typed", keyDown("8"), false)
hold(["space"])
check("the space bar is: it is the fire of the games", keyDown("space"), true)
hostType(" ")
check("and the character it makes is not typed as well", keysBusy(), false)
typeText("a")
keysTick()
check("another character ends it", keyDown("space"), false)
while keysBusy() do
    keysTick()
end
keysTick()
check("and it does not come back until it is let go", keyDown("space"), false)
held = {}
keysTick()
hostType(" ")
check("a space the host does not hold (a phone's keyboard) is typed", keysBusy(), true)
keysReset()
held = {ctrl: true, space: true}
keysTick()
check("CTRL goes with the space bar", keyDown("ctrl") and keyDown("space"), true)
hold(["shift", "8"])
check("nor is the shift held with it", keyDown("shift"), false)
hold(["shift"])
check("a shift alone is not pressed", keyDown("shift"), false)
hold(["shift", "left"])
check("a shift held with an arrow is", keyDown("shift") and keyDown("left"), true)
hold(["ctrl", "c"])
check("with CTRL down, a letter held on the host is pressed", keyDown("c"), true)
check("and CTRL with it", keyDown("ctrl"), true)
hold(["ctrl"])
check("a CTRL alone is not pressed", keyDown("ctrl"), false)
holdOff()
held.c = true
keysTick()
check("a CTRL that was down as the machine began does not press the letter, whose character is typed", keyDown("c") or keyDown("ctrl"), false)
hold(["ctrl", "alt", "2"])
check("AltGr (CTRL and ALT) makes a character, not a CTRL combination", keyDown("ctrl") or keyDown("alt") or keyDown("2"), false)
for name in ["return", "left", "escape", "backspace", "up"] do
    hold([name])
    check("{name} follows the host", keyDown(name), true)
end

## The shift of the host does not change the character that is typed: on a keyboard where a digit is typed with shift, the Oric still gets the
## digit, and the shift it needs for "*" is the pulse's own.
held = {shift: true}
check("a digit typed while the host holds shift", pressedWhileTyping("7"), "7+")
held = {}
## A key held on the host while typed characters are waiting takes its turn behind them.
held = {}
keysReset()
typeText("a")
held["return"] = true
var order = []
for i = 1, 30 do
    keysTick()
    var now = (if keyDown("a") then "a" else "") + (if keyDown("return") then "return" else "")
    if now <> "" and (#order == 0 or order[#order] <> now) then
        order.push(now)
    end
end
check("a Return pressed with a character waiting comes after it", order.join(" "), "a return")
held["return"] = false
for i = 1, 10 do
    keysTick()
end
check("and is let go with the host's", keyDown("return"), false)
held = {}

## CTRL+T, which switches the CAPS lock of the machine: both keys go down together, then up.
keysReset()
toggleCaps()
var seenBoth = false
for i = 1, 20 do
    keysTick()
    if keyDown("ctrl") and (keyRows[2] & 2) <> 0 then
        seenBoth = true
    end
end
check("toggleCaps presses CTRL and T together", seenBoth, true)
check("and lets go of them", keyRows.join(","), "0,0,0,0,0,0,0,0")

print("oric keys: ALL GREEN")
