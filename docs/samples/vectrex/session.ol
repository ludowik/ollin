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

## A snapshot at any moment (lib/quicksave.ol)
## It is the console, on the cartridge that is plugged in.
func sessionState()
    return machineState()
end

func sessionStateValid(state)
    return machineStateValid(state)
end

func sessionRestore(state)
    machineRestore(state)
end
