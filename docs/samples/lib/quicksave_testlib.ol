## A snapshot of the store that was damaged, for the tests of the emulators that keep one with quicksave.ol; `hasQuick` is the program's.

import "quicksave.ol"
import "emu_testlib.ol"

## Damages the stored snapshot of the program with `spoil(snapshot)` and checks that it is not gone back to; the good one is put back after.
func checkSpoiled(name, spoil)
    var good = data.get(quickKey())
    var bad = data.get(quickKey())
    spoil(bad)
    data.set(quickKey(), bad)
    quick = nil
    check(name, hasQuick(), false)
    data.set(quickKey(), good)
end
