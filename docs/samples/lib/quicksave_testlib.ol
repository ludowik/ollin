## The snapshots of a machine, for the tests of the emulators; what quicksave.ol does by itself is in quicksave_test.ol.

import "quicksave.ol"
import "emu_testlib.ol"

## A state that `spoil(state)` has damaged is not one to go back to.
func checkSpoiled(name, spoil)
    var bad = sessionState()
    spoil(bad)
    check(name, sessionStateValid(bad), false)
end

## A snapshot taken where the machine is brings it back whole, from the memory and from the store: `run` makes it go on for a while and returns its fingerprint.
func checkSnapshots(run)
    quickSave()
    var later = run()
    for way in ["from memory", "a second time", "from the store"] do
        if way == "from the store" then
            quick = nil
        end
        check("a snapshot can be gone back to, {way}", quickLoad(), true)
        check("and the machine goes on exactly as it did, {way}", run(), later)
    end
end
