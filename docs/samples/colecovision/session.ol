## A session of the machine, as the program runs it and without anything drawn: power-on with a cartridge, and what goes on from image to image.
## colecovision.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "../lib/quicksave.ol"
import "../lib/textscreen.ol"

## The console as it is at power-on, with the 8 KB BIOS `bios` and the cartridge `cart` (nil for none: the BIOS then says to turn the power off).
func powerOn(bios, cart)
    loadBios(bios)
    loadCart(cart)
    machineReset()
end

const BOOT_CYCLES = 16 * FRAME_T    ## what an image of the host runs while the BIOS shows its title, which lasts twelve seconds of a real console
const BOOT_LOOK = 2000              ## how often the processor is looked at then: a game that has started goes back into the BIOS, and one look an image could miss it for minutes
const BOOT_LIMIT = 60000000         ## the end of it when the BIOS starts no cartridge (seventeen seconds of a real console)

## Whether the BIOS is still at its title.
func booting()
    return not cartEntered and totalCycles < BOOT_LIMIT
end

## One image of the host: the machine runs `budget` T-states, or, until the cartridge has started, as many as go through the title fast, and without sound.
func runSession(budget)
    if not booting() then
        machineRun(budget)
        return
    end
    var stop = totalCycles + BOOT_CYCLES
    while booting() and totalCycles < stop do
        machineRun(BOOT_LOOK)
    end
    snDiscard()
end

## The text on the screen, a row to a string, read from the video chip's name table as the BIOS writes it (an ASCII code to a cell): the tests read it to know that the
## machine has got somewhere.
func screenRows()
    return asciiRows(vdpRam, vdpNameBase + 1, 24, 32, 0xFF)
end

## What lib/quicksave.ol asks for: the state is the console's alone, the cartridge being the one that is plugged in.
func sessionState()
    return machineState()
end

func sessionStateValid(state)
    return machineStateValid(state)
end

func sessionRestore(state)
    machineRestore(state)
end
