## A session of the console, as the program runs it and without anything drawn: power-on with a cartridge in the slot, and what goes on from image
## to image. vectrex.ol puts a screen and the controls on top of this; the tests run it as it is. The system ROM has to be loaded (loadBios) first.

import "machine.ol"
import "../lib/quicksave.ol"

## The console as it is at power-on, with `cart` in the slot (the bytes of a cartridge, none for the game of the system ROM), whose snapshots are kept under `name`.
func powerOn(cart, name)
    loadCartridge(cart)
    machineReset()
    quickOpen(name)
end

## One image of the host: the console runs `budget` cycles, and what the phosphor shows goes on: the picture of the last image is kept as a ghost, the lines that
## went out are forgotten.
func runSession(budget)
    ghostsKeep()
    machineRun(budget)
    beamForget(PERSISTENCE)
end

## A snapshot at any moment
## `quickSave` keeps the console as it is and `quickLoad` puts it back, in the slot's cartridge (the snapshot is of the console, not of the cartridge, and is kept
## under the name of the program: lib/quicksave.ol). A snapshot read from the store is only trusted when `machineStateValid` accepts it.
func quickSave()
    quickKeep(machineState())
end

func hasQuick()
    return quickHas(machineStateValid)
end

## Returns whether there was a snapshot to go back to.
func quickLoad()
    if not hasQuick() then
        return false
    end
    machineRestore(quick)
    return true
end
