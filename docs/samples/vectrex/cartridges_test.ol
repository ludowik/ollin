## The cartridge list and the slot (docs/samples/vectrex/cartridges.ol): what the menu offers, what a cartridge puts on the bus, and that the
## system ROM runs with and without one.

import "cartridges.ol"
import "machine.ol"
import "../lib/choices.ol"
import "../lib/emu_testlib.ol"

## ── The menu lists what is there ──────────────────────────────────────────────────────────────────────────────────────────────
var entries = availableEntries(CARTRIDGES)
check("the built-in game is always first", entries[1][1], "Mine Storm")
check("a cartridge whose file is there is listed", entries[2][1], "Vexpawn")
check("and nothing else", #entries, 2)

## ── The slot ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
busReset()
insertCartridge(entries[2])
var game = file.read("game.bin")
check("the cartridge is on the bus", read8(0), game[1])
check("up to its last byte", read8(#game - 1), game[#game])
check("and the rest of the slot is 0xFF", read8(#game), 0xFF)
insertCartridge(entries[1])
check("taking it out empties the slot", read8(0), 0xFF)
check("every byte of it", read8(#game - 1), 0xFF)

## A file too big for the slot is refused, and says so.
check("a file of more than 32 KB is refused", failure(func() loadCartridge([0].repeat(0x8001)) end) <> nil, true)

## ── The system ROM runs with either ───────────────────────────────────────────────────────────────────────────────────────────
## The lowest address the processor was seen at in the first 24 million cycles (16 seconds): the system ROM keeps to its own addresses, and a
## cartridge that was started runs from its own, below 0x8000, once the logo is shown. The processor is looked at every 20 000 cycles.
func lowestPc(entry)
    busReset()
    loadBios(file.read("bios.bin"))
    insertCartridge(entry)
    machineReset()
    var done = 0
    var lowest = 0xFFFF
    while done < 24000000 do
        done += cpuRun(20000)
        lowest = math.min(lowest, regPC)
    end
    check("the console draws", #beamLines > 1000, true)
    return lowest
end

check("with no cartridge the system ROM stays in its own addresses", lowestPc(entries[1]) >= BIOS_BASE, true)
check("with Vexpawn the cartridge runs", lowestPc(entries[2]) < CART_END, true)

print("vectrex cartridges: ALL GREEN")
