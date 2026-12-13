## A session of the machine, as the program runs it and without anything drawn: power-on with a cartridge, and what goes on from image to image.
## colecovision.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "../lib/quicksave.ol"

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

## The text on the screen, a row to a string, read from the video chip's name table as the BIOS writes it (an ASCII code to a cell): the tests read it, and so does the
## program to know that the machine has got somewhere.
func screenRows()
    var rows = []
    for r = 0, 23 do
        var text = ""
        for c = 0, 31 do
            var code = vdpRam[vdpNameBase + r * 32 + c + 1]
            text += (code >= 32 and code < 127) and string.fromCode(code) or " "
        end
        rows.push(text)
    end
    return rows
end

## Whether `text` is on the screen, on one row.
func onScreen(text)
    for row in screenRows() do
        if row.find(text) <> nil then
            return true
        end
    end
    return false
end

## ── A snapshot at any moment ─────────────────────────────────────────────────────────────────────────────────────────────────────
## `quickSave` keeps the console as it is and `quickLoad` puts it back, on the cartridge that is plugged in (the snapshot is of the console, and is kept under the name of
## the game: lib/quicksave.ol). A snapshot read from the store is only trusted when `machineStateValid` accepts it.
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
    controlsReset()
    return true
end
