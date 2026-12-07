## A session of the console, as the program runs it and without anything drawn: power-on with a cartridge in the slot, and what goes on from image
## to image. vectrex.ol puts a screen and the controls on top of this; the tests run it as it is. The system ROM has to be loaded (loadBios) first.

import "machine.ol"
import "cartridges.ol"

const PERSISTENCE = 30000       ## cycles a line stays lit: one frame of the console's 50 Hz

## The console as it is at power-on, with the cartridge of `entry` (a line of CARTRIDGES) in the slot.
func powerOn(entry)
    insertCartridge(entry)
    machineReset()
end

## One image of the host: the console runs `budget` cycles, and the lines the phosphor has stopped showing are forgotten.
func runSession(budget)
    machineRun(budget)
    beamForget(PERSISTENCE)
end
