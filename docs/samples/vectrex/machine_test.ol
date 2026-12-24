## The console assembled (docs/samples/vectrex/machine.ol): the resets in their order, and the hooks that carry a write to a port to the
## beam and to the controls. Expected values are worked out by hand from the models in beam.ol and controls.ol.

import "machine.ol"
import "../lib/emu_testlib.ol"

## ── The reset takes everything to its start ─────────────────────────────────────────────────────────────────────────────────
machineReset()
write8(0xC900, 5)
totalCycles = 12345
beamLines.push([0, 0, 1, 1, 50, 10, 1, 1])
button(1, 2, true)
machineReset()
check("the RAM is cleared", read8(0xC900), 0)
check("the clock is zero", totalCycles, 0)
check("and the VIA is at the same time", viaClock, 0)
check("no line is left on the screen", #beamLines, 0)
check("no button is held", buttons, 0xFF)

## ── A DAC value through the mux reaches the beam ───────────────────────────────────────────────────────────────────────────
viaWrite(REG_DDRA, 0xFF)
viaWrite(REG_DDRB, 0xFF)
viaWrite(REG_ORA, 30)
viaWrite(REG_ORB, 0x80)            ## mux enabled, selecting the Y hold
check("the beam took the DAC value into its Y hold", beamYHold, 30)

## ── Time reaches the beam: a ramp moves it ────────────────────────────────────────────────────────────────────────────────
machineReset()
viaWrite(REG_DDRA, 0xFF)
viaWrite(REG_DDRB, 0xFF)
viaWrite(REG_PCR, 0x0E)            ## CA2 high: the beam is not being zeroed
viaWrite(REG_ORB, 0x01)            ## mux off, ramp on (PB7 low)
viaWrite(REG_ORA, 3)               ## X velocity 3
totalCycles += 5
viaCatchUp()
check("five cycles of ramp at velocity 3", beamX, 15)

## ── A button reaches the sound chip's port, through the controls' hook ─────────────────────────────────────────────────────
machineReset()
viaWrite(REG_DDRB, 0x9F)
viaWrite(REG_DDRA, 0xFF)
viaWrite(REG_ORA, 14)              ## the I/O register of the sound chip
viaWrite(REG_ORB, 0x99)            ## BDIR and BC1: latch the register number
viaWrite(REG_ORB, 0x81)
viaWrite(REG_DDRA, 0x00)
button(1, 1, true)
viaWrite(REG_ORB, 0x89)            ## BC1 alone: read
check("button 1 reads as a 0 in bit 0", viaRead(REG_ORA), 0xFE)

## ── The comparator answers through the same hook ───────────────────────────────────────────────────────────────────────────
machineReset()
viaWrite(REG_DDRB, 0x9F)
viaWrite(REG_DDRA, 0xFF)
joystick(1, 50, 0)
viaWrite(REG_ORA, 10)
viaWrite(REG_ORB, 0x81)            ## channel 0: joystick 1, X
check("the stick (50) is above the DAC (10): PB5 is up", viaRead(REG_ORB) & 0x20, 0x20)
viaWrite(REG_ORA, 100)
check("and not above 100", viaRead(REG_ORB) & 0x20, 0)

## ── The fast loop changes nothing the machine can tell ─────────────────────────────────────────────────────────────────────────
## The system ROM and a cartridge run for a while through the loop that keeps the registers in local variables (cpuFast) and through the
## general one (fastCpu off): the registers, the clock, the memory, the VIA, the beam and the skipped cycles must be the same, which also
## checks the waiting loops it skips and the writes to the VIA it makes.
func fingerprint()
    var h = 0
    for i = 1, 0x10000 do
        h = (h * 31 + mem[i]) & 0xFFFFFFF
    end
    var lines = 0
    for l in beamLines do
        lines = (lines * 7 + l[1] + l[2] * 3 + l[5] * 5 + l[6]) & 0xFFFFFFF
    end
    return "{regPC} {regA} {regB} {regDP} {regCC} {rg.join(",")} {totalCycles} {busWrites} {skippedCycles} {viaClock} {viaT1} {viaT2} {viaSr} {viaIfr} {viaIer} {viaOrb} {viaOra} {h} {#beamLines} {lines} {beamX} {beamY}"
end

func session(fast)
    fastCpu = fast
    loadBios(file.read("roms/bios.rom"))
    loadCartridge(file.read("games/vexpawn.bin"))
    machineReset()
    busWrites = 0
    for i = 1, 80 do
        cpuRun(25000)
    end
    fastCpu = true
    return fingerprint()
end

var general = session(false)
var skipping = session(true)
check("the same session run both ways ends alike", skipping, general)
assert(skippedCycles > 0, "the session skipped waiting loops")

print("vectrex machine: ALL GREEN")
