## The fingers on the keys of a touch screen and the shifts that latch (docs/samples/lib/keymatrix.ol). The matrix itself, the typed characters and the host's keys are
## tested with the machines that have them (the Oric's keys_test.ol first).

import "keymatrix.ol"
import "emu_testlib.ol"

keyTable = {"a": [1, 0], "b": [2, 1], "shift": [0, 0], "symbol": [7, 1]}

func down()
    var names = []
    for name in ["a", "b", "shift", "symbol"] do
        if keyDown(name) then
            names.push(name)
        end
    end
    return names.join(",")
end

fingerDown(0, "a")
check("a finger holds its key, the finger 0 too", down(), "a")
check("which the screen can tell", "{fingerOn("a")},{fingerOn("b")}", "true,false")
fingerDown("mouse", "a")
fingerUp(0)
check("a touch also comes as the mouse: the key stays down until both are up", down(), "a")
fingerUp("mouse")
fingerUp("mouse")
check("then it goes up, and a finger that holds nothing lets go of nothing", down(), "")

latchShift("shift")
check("a shift that is touched is not held", down(), "")
fingerDown(1, "b")
check("a button of the screen does not take it", down() + "/" + latchedShifts.join(","), "b/shift")
fingerUp(1)
latchShift("symbol")
fingerDown(1, "a", true)
check("the next key goes with every shift touched before it", down(), "a,shift,symbol")
fingerDown(2, "b", true)
fingerUp(1)
check("which are used up, and go up with their key", down(), "b")
fingerUp(2)
latchShift("shift")
latchShift("shift")
fingerDown(1, "a", true)
check("a shift touched twice lets go", down(), "a")

latchShift("shift")
keysResetState()
fingerUp(1)
fingerDown(1, "b", true)
check("a reset forgets the fingers and the shifts", down(), "b")

## The typed characters move once in a frame of the machine, however many images the host shows in it.
keysResetState()
typedQueue.push([1, 0])
var seen = []
for image = 0, 17 do
    pulseTick(image // 3)
    seen.push(if keyDown("a") then 1 else 0)
end
check("a typed key is down for `pressFrames` frames of the machine", seen.join(""), "111111111000000000")
keysResetState()
typedQueue.push([1, 0, true])
seen = []
for frame = 1, 5 do
    pulseTick(frame)
    seen.push(down())
end
check("its shift goes down a frame ahead, and up with it", seen.join(" "), "shift a,shift a,shift a,shift ")

## The key that chose the program in the menu.
keyTable["return"] = [6, 0]
keyTable["space"] = [4, 0]
var held = {"return": true}
keyboard = fakeKeyboard(func() return held end)
keysResetState()
holdOff()
followHost(["return", "space"], true, true)
check("a key the host held as the machine began is not the machine's", keyDown("return"), false)
held["space"] = true
followHost(["return", "space"], true, true)
check("another one is", keyDown("space"), true)
held["return"] = false
followHost(["return", "space"], true, true)
held["return"] = true
followHost(["return", "space"], true, true)
check("and so is that one once it has been let go", keyDown("return"), true)
held["space"] = false
followHost(["return", "space"], true, true)
held["space"] = true
holdOff()
for i = 1, pressFrames do
    followHost(["return", "space"], true, true)
end
check("a key that answers a question is not the machine's when the machine goes on", keyDown("space"), false)
check("nor is one that the machine had before", keyDown("return"), false)
keysResetState()
heldOver = []
held = {"return": true}
seen = []
for i = 1, 6 do
    followHost(["return"], true, true)
    held = {}
    seen.push(if keyDown("return") then 1 else 0)
end
check("a key let go at once stays down as long as a typed one", seen.join(""), "111000")
held = {"return": true}
for i = 1, 6 do
    followHost(["return"], true, true)
end
held = {}
followHost(["return"], true, true)
check("and one that was held goes up at once", keyDown("return"), false)
keyboard = nil

print("key matrix: ALL GREEN")
