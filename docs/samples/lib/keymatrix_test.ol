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

print("key matrix: ALL GREEN")
