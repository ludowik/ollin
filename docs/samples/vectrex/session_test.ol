## The console as a whole, run as the program runs it (docs/samples/vectrex/session.ol, and machineRun of machine.ol): power-on with a cartridge,
## the sound chip kept up with the processor, and the lines the phosphor has stopped showing forgotten.

import "session.ol"
import "../lib/emu_testlib.ol"
import "../lib/quicksave_testlib.ol"

loadBios(file.read("roms/bios.rom"))

## Power-on and machineRun
powerOn([], "")
check("power-on starts the clock at zero", totalCycles, 0)
var ran = machineRun(25000)
assert(ran >= 25000, "machineRun runs at least its budget: {ran}")
check("and returns what it ran", totalCycles, ran)
var pc = regPC
var samples = #psgOut
assert(samples > 0, "the sound chip is run up to the processor's clock")

## machineRun is cpuRun and then the chip: the same run in two steps ends in the same state.
powerOn([], "")
cpuRun(25000)
psgRun(totalCycles)
check("the processor ends where machineRun left it", regPC, pc)
check("and the chip has made the same samples", #psgOut, samples)

## runSession forgets the old lines
powerOn([], "")
var seen = 0
for i = 1, 160 do
    runSession(25000)
    seen = math.max(seen, #beamLines)
end
assert(seen > 0, "the system ROM has drawn something")
check("the pictures of the last images are kept as ghosts", #beamGhosts > 0, true)
for line in beamLines do
    assert(line[6] >= beamTime - PERSISTENCE, "a line older than the persistence is still there")
end

## The picture is the ghosts, dimmed, without what is still lit, then the lines at full brightness.
beamLines = [[0, 0, 1, 1, 100, beamTime, 1, 1]]
beamGhosts = [[beamTime - GHOST_HALF_LIFE, [[2, 2, 3, 3, 100, beamTime - PERSISTENCE - 1, 1, 1], beamLines[1]]]]
var painted = []
beamPicture(func(ln, level) painted.push("{ln[1]}:{level}") end)
check("a ghost is dimmed, and one that is still lit is not drawn twice", painted.join(" "), "2:50 0:100")

## The cartridge in the slot is the one that runs
if file.exists("games/vexpawn.bin") then
    powerOn(file.read("games/vexpawn.bin"), "")
    check("a cartridge of the list is in the slot after power-on", mem[1], file.read("games/vexpawn.bin")[1])
end

## A snapshot at any moment
## Where the console is, in one line: the processor, the clock, the VIA's timer, the beam, the RAM, the sound chip and the picture.
func fingerprint()
    var sum = hashOf(mem, RAM_BASE + 1, RAM_BASE + RAM_SIZE)
    return "{regPC} {regA} {regB} {regCC} {rg.join(",")} {totalCycles} {viaT1} {viaIfr} {beamX} {beamY} {sum} {psgRegs.join(",")} {psgCountA} {psgNoiseCount} {psgLfsr} {psgClock} {#beamLines}"
end

func runImages(n)
    for i = 1, n do
        runSession(25000)
    end
end

## A tone on channel A, so that the sound chip has something running in it that a snapshot must bring back.
func makeTone()
    psgPut(7, 0x38)
    psgPut(8, 15)
    psgPut(0, 100)
end

powerOn([], "")
makeTone()
check("nothing is kept yet", hasQuick(), false)
check("so there is nothing to go back to", quickLoad(), false)
runImages(60)
var toneBefore = psgRegs[1]
quickSave()
runImages(80)
var later = fingerprint()
psgRegs[1] = toneBefore + 1
var changedSince = "{regPC} {totalCycles}"
check("a snapshot can be gone back to", quickLoad(), true)
check("the sound chip is back as it was", psgRegs[1], toneBefore)
check("the console is where it was", "{regPC} {totalCycles}" <> changedSince, true)
runImages(80)
check("and goes on exactly as it did the first time", fingerprint(), later)
quickLoad()
runImages(80)
check("as many times as it is asked", fingerprint(), later)

## It is also kept in the store, under the name of the program, and a run that has nothing in memory takes it from there.
quickOpen("test snapshot")
quickForget()
powerOn([], "another game")
check("power-on opens the snapshots of the program", quickName, "another game")
powerOn([], "test snapshot")
makeTone()
runImages(60)
quickSave()
runImages(80)
later = fingerprint()
quick = nil
check("the snapshot of the store is trusted when it is valid", hasQuick(), true)
quickLoad()
runImages(80)
check("and brings the console back", fingerprint(), later)
quickOpen("test snapshot")
check("the same program again keeps the one in memory", quick <> nil, true)
quickOpen("another game")
check("a snapshot belongs to its program", hasQuick(), false)
quickOpen("test snapshot")
checkSpoiled("a snapshot of the store that is not valid is not trusted", func(s) s.cpu.pc = 0x10000 end)
checkSpoiled("neither is one whose RAM has the wrong size", func(s) s.ram = [1, 2, 3] end)
quickForget()
check("forgetting it empties the store", data.get(quickKey()), nil)
quickOpen("")

print("vectrex session: ALL GREEN")
