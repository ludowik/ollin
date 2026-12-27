## A session of the CPC (session.ol): the boot, the keyboard (keys.ol) as the BASIC sees it, the joystick, the sound and the snapshots.

import "session.ol"
import "programs.ol"
import "cpc_testlib.ol"

global held = {}
keyboard = fakeKeyboard(func() return held end)

## The row under the one that has `text`.
func after(text)
    var rows = screenRows()
    for i = #rows - 1, 1, -1 do
        if rows[i].find(text) <> nil then
            return rows[i + 1].trim()
        end
    end
    return "?"
end
start()
check("the boot ends with BASIC ready", screenRows()[9].trim(), "Ready")

## The characters
enter("print 6*7")
check("a sum", after("print 6*7"), "42")
const SIGNS = "!#$%&'()_=|*+<>?-@[]^;:/.,\{}`" + BACKSLASH
enter("mode 2")
enter("a$=" + QUOTE + SIGNS + "Ab" + QUOTE + ":?a$")
check("every sign of the keyboard is typed", after("a$="), SIGNS + "Ab")
enter("cls:?himem")
check("the memory that BASIC has", screenRows()[1].trim(), "42619")

## A sign is itself even if its keys go down while the machine reads the keyboard, after the row of the shift (2) and before the one of the "2" (8).
start()
for i = 1, 10 do
    var limit = totalCycles + 2 * FRAME_T
    while (ppiC & 15) <> 5 and totalCycles < limit do
        machineRun(16)
    end
    check("the machine is reading the keyboard", ppiC & 15, 5)
    typeText(QUOTE)
    keysTick()
    frames(12)
end
check("ten quotes", screenRows()[10].substr(1, 10), QUOTE.repeat(10))

## The keys the host holds
start()
held["left"] = true
frames(3)
check("in BASIC the arrows are the cursor keys", [keyDown("left"), keyDown("joyleft")].join(","), "true,false")
held["left"] = false
held["space"] = true
frames(1)
check("and space is space", [keyDown("space"), keyDown("fire")].join(","), "true,false")
held = {}
frames(pressFrames)
inGame = true
held = {left: true, space: true, alt: true}
frames(1)
check("in a game they are the joystick, and space is itself and the button", ["left", "joyleft", "space", "fire", "fire2", "f4"].map(func(n) return keyDown(n) end).join(","), "false,true,true,true,true,false")
held = {["delete"]: true}
frames(1)
check("delete, which is also the name of a method of the maps, is the CLR key", keyDown("delete"), true)
held = {}
frames(pressFrames)
check("all let go", keyRows.map(func(r) return "{r}" end).join(""), "0000000000")
fingerHolds("stick", ["joyup", "joyleft", "fire", "5"])
check("the controls of the touch screen hold the same keys", ["joyup", "joyleft", "joydown", "fire", "5"].map(func(n) return keyDown(n) end).join(","), "true,true,false,true,true")
fingerHolds("stick", ["joyright", "fire2"])
check("and let go of them", ["joyup", "joyright", "fire", "fire2", "5"].map(func(n) return keyDown(n) end).join(","), "false,true,false,true,false")
fingerHolds("stick", [])

start()
typeText("10 mode 1:while joy(0)=0:wend:?joy(0)" + NEWLINE + "run" + NEWLINE)
while keysBusy() do
    frames(1)
end
frames(20)
fingerHolds("stick", ["joyup", "fire"])
frames(20)
check("BASIC reads the joystick: up and the button", screenRows()[1].trim(), "17")
fingerHolds("stick", [])

## The right alt of a French keyboard is ctrl and alt: the sign it makes is typed alone
start()
held = {ctrl: true, alt: true, ["3"]: true}
hostType("#")
frames(2)
check("a sign made with the right alt", [keyDown("ctrl"), keyDown("shift"), keyDown("3")].join(","), "false,true,true")
held = {}
frames(20)
check("is typed", screenRows()[10].startsWith("#"), true)
held = {ctrl: true, ["2"]: true}
frames(1)
check("ctrl and a digit type nothing, and are both held", [keyDown("ctrl"), keyDown("2")].join(","), "true,true")
held = {}
frames(1)

## The sound: a note of 440 Hz is 440 changes of level in half a second
start()
enter("sound 1,142,300")
psgDiscard()
frames(25)
var out = psgOut
var least, most = out[1], out[1]
for v in out do
    least = math.min(least, v)
    most = math.max(most, v)
end
var middle = (least + most) / 2
var changes = 0
for i = 2, #out do
    if (out[i] > middle) <> (out[i - 1] > middle) then
        changes += 1
    end
end
check("a note of 440 Hz is heard", changes > 420 and changes < 460, true)

## A snapshot
start()
enter("a=1234")
var kept = sessionState()
check("a snapshot is accepted", sessionStateValid(kept), true)
enter("a=5")
sessionRestore(kept)
enter("cls:?a")
check("and gives the machine back", screenRows()[1].trim(), "1234")

## The controls of a touch screen
checkControls(PROGRAMS, CONTROLS, keyTable)
inGame = true
playWith(controlsOf(["Cheril of the Bosque"]).stick)
pressKey("left", true)
check("in a game that has no use for the joystick the arrows are the keys it is played with", [keyDown("left"), keyDown("joyleft")].join(","), "true,false")
pressKey("left", false)
playWith(JOYSTICK)
pressKey("alt", true)
check("and in the others they and alt are the joystick", keyDown("fire2"), true)
pressKey("alt", false)

print("cpc session: ALL GREEN")
