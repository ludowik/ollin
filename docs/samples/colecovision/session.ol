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

## One image of the host: the machine runs `budget` T-states.
func runSession(budget)
    machineRun(budget)
end

## The text on the screen, a row to a string, read from the video chip's name table as the BIOS writes it (an ASCII code to a cell): the tests read it to know that the
## machine has got somewhere.
func screenRows()
    return asciiRows(vdpRam, vdpNameBase + 1, 24, 32, 0xFF)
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
    controlsReset()
end
