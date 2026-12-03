## The keyboard of the host onto the Oric's matrix (docs/samples/oric/keys.ol): what a typed text presses, with SHIFT where the Oric needs it, and
## how several sources holding the same key add up.

import "keys.ol"
import "../lib/emu_testlib.ol"

func down(name)
    var key = KEY_AT[name]
    return (keyRows[key[1] + 1] & (1 << key[2])) <> 0
end

## Runs the queue of typed characters and records, one string per character, the keys that were down at its peak.
func pressedWhileTyping(text)
    keysReset()
    typeText(text)
    var seen = []
    var before = ""
    var guard = 0
    while (#typedQueue > 0 or pulse <> nil or pulseFrames <> 0) and guard < 1000 do
        keysTick()
        var now = ""
        for name in ["a", "1", "space", "return", "shift", "-", "'", "7"] do
            if down(name) then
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
check("the case of a letter does not matter", pressedWhileTyping("A"), "a+")
check("a digit", pressedWhileTyping("1"), "1+")
check("a space", pressedWhileTyping(" "), "space+")
check("a newline is return", pressedWhileTyping(string.fromCode(10)), "return+")
check("a character that needs SHIFT presses it too", pressedWhileTyping("!"), "1+shift+")
check("the double quote is SHIFT and the quote key", pressedWhileTyping(string.fromCode(34)), "shift+'+")
check("the underscore is SHIFT and the minus key", pressedWhileTyping("_"), "shift+-+")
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
check("the key is still down after the character is typed", down("a"), true)
setKey(a[1], a[2], false)
check("and up when the host lets go", down("a"), false)

## What the host holds. A key that makes text is left to the typed character, so a real keystroke is pressed once, not twice.
var held = {}
hostDown = func(name) return held[name] == true end
func hold(names)
    held = {}
    for n in names do
        held[n] = true
    end
    keysReset()
    keysTick()
end
hold(["8"])
check("a digit held on the host is not pressed: its character is typed", down("8"), false)
hold(["shift", "8"])
check("nor is the shift held with it", down("shift"), false)
hold(["shift"])
check("a shift alone is not pressed", down("shift"), false)
hold(["shift", "left"])
check("a shift held with an arrow is", down("shift") and down("left"), true)
hold(["ctrl", "c"])
check("with CTRL down, a letter held on the host is pressed", down("c"), true)
check("and CTRL with it", down("ctrl"), true)
hold(["ctrl"])
check("a CTRL alone is not pressed", down("ctrl"), false)
hold(["ctrl", "alt", "2"])
check("AltGr (CTRL and ALT) makes a character, not a CTRL combination", down("ctrl") or down("alt") or down("2"), false)
for name in ["return", "left", "escape", "backspace", "up"] do
    hold([name])
    check("{name} follows the host", down(name), true)
end

## The shift of the host does not change the character that is typed: on a keyboard where a digit is typed with shift, the Oric still gets the
## digit, and the shift it needs for "*" is the pulse's own.
held = {shift: true}
check("a digit typed while the host holds shift", pressedWhileTyping("7"), "7+")
held = {}
print("oric keys: ALL GREEN")
