## The console as a whole, run as the program runs it (docs/samples/vectrex/session.ol, and machineRun of machine.ol): power-on with a cartridge,
## the sound chip kept up with the processor, and the lines the phosphor has stopped showing forgotten.

import "session.ol"
import "../lib/emu_testlib.ol"

loadBios(file.read("bios.bin"))

## ── Power-on and machineRun ──────────────────────────────────────────────────────────────────────────────────────────────────
powerOn(CARTRIDGES[1])
check("power-on starts the clock at zero", totalCycles, 0)
var ran = machineRun(25000)
assert(ran >= 25000, "machineRun runs at least its budget: {ran}")
check("and returns what it ran", totalCycles, ran)
var pc = regPC
var samples = #psgOut
assert(samples > 0, "the sound chip is run up to the processor's clock")

## machineRun is cpuRun and then the chip: the same run in two steps ends in the same state.
powerOn(CARTRIDGES[1])
cpuRun(25000)
psgRun(totalCycles)
check("the processor ends where machineRun left it", regPC, pc)
check("and the chip has made the same samples", #psgOut, samples)

## ── runSession forgets the old lines ─────────────────────────────────────────────────────────────────────────────────────────
powerOn(CARTRIDGES[1])
var seen = 0
for i = 1, 160 do
    runSession(25000)
    seen = math.max(seen, #beamLines)
end
assert(seen > 0, "the system ROM has drawn something")
for line in beamLines do
    assert(line[6] >= beamTime - PERSISTENCE, "a line older than the persistence is still there")
end

## ── The cartridge in the slot is the one that runs ──────────────────────────────────────────────────────────────────────────
if file.exists("game.bin") then
    powerOn(CARTRIDGES[2])
    check("a cartridge of the list is in the slot after power-on", mem[1], file.read("game.bin")[1])
end

print("vectrex session: ALL GREEN")
