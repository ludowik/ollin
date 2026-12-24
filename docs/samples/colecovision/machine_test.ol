## The ColecoVision as a whole (colecovision/machine.ol, session.ol): the real BIOS (bios.rom) is run, with no cartridge and with Zaxxon (games/), and the screen it
## makes is read back from the video chip's tables. The test is the check that the console, the chips and the controllers work together: the BIOS tests the
## cartridge's first bytes, sets the video chip up, waits for the picture to end and takes the interrupt, and a game starts from the keypad.

import "session.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"

const BIOS = file.read("roms/bios.rom")
const ZAXXON = file.read("games/zaxxon-usa-europe.col")

check("the BIOS is 8 KB", #BIOS, 8192)
check("it begins with LD SP", BIOS[1], 0x31)
checkHex("with the stack the coding guide gives", BIOS[2] + BIOS[3] * 256, 0x73B9)

## ── The timing ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
powerOn(BIOS, nil)
check("a frame is 262 lines of 228 T-states", FRAME_T, 262 * 228)
var ran = machineRun(FRAME_T)
check("a frame of budget runs about a frame", ran >= FRAME_T and ran < FRAME_T + 30, true)
check("and counts it", frameCount, 1)
for f = 1, 9 do
    machineRun(FRAME_T)
end
check("ten frames", frameCount, 10)

## The picture ends 192 lines in, the frame after 262; the interrupt is an edge of the video chip's line.
powerOn(BIOS, nil)
var steps = 0
while not vblanked and steps < 100000 do
    machineRun(20)
    steps += 1
end
check("the end of the picture is reached after 192 lines of 228 T-states", frameT >= 192 * 228 and frameT < 192 * 228 + 40, true)
check("the video chip's flag is up", vdpStatus & 0x80, 0x80)
while frameCount < 1 and steps < 200000 do
    machineRun(20)
    steps += 1
end
check("the frame ends after 262 lines", totalCycles >= 262 * 228 and totalCycles < 262 * 228 + 40, true)
check("and the picture is not over any more", vblanked, false)

vdpReset()
nmiPending = false
nmiLine = false
vdpStatus = 0x80
vdpSetReg(1, 0x40)
updateNmi()
check("the flag up and the interrupt not allowed: no interrupt", nmiPending, false)
vdpSetReg(1, 0x60)
updateNmi()
check("allowed with the flag up: the line falls and the processor is interrupted", nmiPending, true)
nmiPending = false
updateNmi()
check("it is an edge: the line staying down interrupts no more", nmiPending, false)
ioInColeco(0xBF)
updateNmi()
vdpStatus = 0x80
updateNmi()
check("reading the status lets the line go up, and the next flag interrupts again", nmiPending, true)

## ── No cartridge ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
powerOn(BIOS, nil)
for f = 1, 90 do
    runSession(FRAME_T)
end
check("with no cartridge the BIOS asks for the power to be turned off", onScreen("TURN GAME OFF"), true)
check("and shows its copyright", onScreen("1982 COLECO"), true)
check("the video chip was set to Graphics I", vdpMode, VDP_MODE_G1)
check("the display is on", vdpDisplayOn(), true)

## ── A cartridge ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
powerOn(BIOS, ZAXXON)
for f = 1, 60 do
    runSession(FRAME_T)
end
check("with a cartridge the BIOS shows its title lines first", onScreen("PRESENTS SEGA'S"), true)
check("the name of the game", onScreen("ZAXXON"), true)
for f = 1, 900 do
    runSession(FRAME_T)
end
check("after its twelve seconds it offers the options of the game", onScreen("PRESS BUTTON ON KEYPAD"), true)
check("which are read from the keypad", onScreen("1 = SKILL 1/ONE PLAYER"), true)
padKey[1] = "1"
for f = 1, 12 do
    runSession(FRAME_T)
end
padKey[1] = nil
for f = 1, 500 do
    runSession(FRAME_T)
end
check("pressing 1 starts the game: the video chip is in Graphics II", vdpMode, VDP_MODE_G2)
check("with the display on", vdpDisplayOn(), true)
check("and the interrupt allowed (the game draws from it)", (vdpReg[2] & 0x20) <> 0, true)
check("the game has sprites to draw", #vdpSpriteRows > 0, true)
var tiles = {}
for i = 0, 767 do
    tiles[vdpRam[vdpNameBase + i + 1]] = true
end
check("and a screen that is not one tile", tiles.len() > 5, true)

## ── The two ways of running agree ────────────────────────────────────────────────────────────────────────────────────────────
## Plain instructions in bursts and a halt gone through at once, against one instruction at a time: the video RAM, the registers and the clock must be the same.
func fingerprint()
    var h = 0
    for i = 1, VDP_RAM_SIZE do
        h = (h * 31 + vdpRam[i]) & 0xFFFFFFF
    end
    return "{totalCycles}:{regPC}:{frameCount}:{vdpReg.join(",")}:{h}:{rg.join(",")}"
end

fastPaths = true
powerOn(BIOS, ZAXXON)
for f = 1, 25 do
    machineRun(FRAME_T)
end
var fast = fingerprint()
fastPaths = false
powerOn(BIOS, ZAXXON)
for f = 1, 25 do
    machineRun(FRAME_T)
end
var slow = fingerprint()
fastPaths = true
check("25 frames, bursts or one instruction at a time: the same registers of the chip", fast.split(":")[4], slow.split(":")[4])
check("and the same video RAM", fast.split(":")[5], slow.split(":")[5])
check("and the same number of frames", fast.split(":")[3], slow.split(":")[3])

## ── An interrupt a write allows is taken at once, on the fast path as on the slow ────────────────────────────────────────────────
## The flag is up and the interrupt not allowed; the program allows it with two writes to the video chip's control port (register 1, bit 5), then goes on with NOPs.
## The handler (at 0x66, in the ROM: put there directly) leaves a mark. The burst must stop after the write that raises the line, not at the end of its budget.
func interruptTest(fast)
    fastPaths = fast
    powerOn(BIOS, nil)
    var code = [0x3E, 0x60, 0xD3, 0xBF, 0x3E, 0x81, 0xD3, 0xBF]
    for i = 1, 60 do
        code.push(0x00)
    end
    for i = 1, #code do
        write8(0x7200 + i - 1, code[i])
    end
    var handler = [0x3E, 0x55, 0x32, 0x00, 0x71, 0xED, 0x45]
    for i = 1, #handler do
        mem[0x66 + i] = handler[i]
    end
    vdpReset()
    vdpSetReg(1, 0x40)
    vdpStatus = 0x80
    nmiLine = false
    nmiPending = false
    regPC = 0x7200
    regSP = 0x73B9
    machineRun(160)
    return mem[0x7100 + 1]
end
check("the handler has run within 160 T-states of the write, slow path", interruptTest(false), 0x55)
check("and the fast path", interruptTest(true), 0x55)
fastPaths = true

## ── The sound chip is caught up with the console at the end of each run ──────────────────────────────────────────────────────────
## A note held with no new write still makes its samples: 30 frames of a tone make about 30 frames of samples.
powerOn(BIOS, nil)
snPut(0x8E)
snPut(0x0F)
snPut(0x90)
snOut = []
for f = 1, 30 do
    machineRun(FRAME_T)
end
check("the chip made the samples of the frames run", math.abs(#snOut - totalCycles // 64) <= 1, true)
check("and is within a sample of the console", totalCycles - snClock < 64, true)
var held = machineState()
check("a snapshot of it is valid", machineStateValid(held), true)
held.total = held.sn.clock + (1 << 40)
check("one whose chip is far behind the console is not", machineStateValid(held), false)

## Two lines of the menu with the same label are two cartridges, and each has its own snapshot.
var snapshotNames = {}
var labels = {}
var sameLabel = 0
for e in menuEntries() do
    snapshotNames[snapshotName(e)] = true
    if labels[e[1]] then
        sameLabel += 1
    end
    labels[e[1]] = true
end
check("the library has lines that share a label", sameLabel > 0, true)
check("and no two share the name their snapshot is kept under", snapshotNames.len(), #menuEntries())

## Whether the BIOS's title is over is what a snapshot remembers: a game calls the BIOS too, so the address the processor is at says nothing.
powerOn(BIOS, ZAXXON)
check("at power-on the cartridge has not started", cartEntered, false)
regPC = 0x8100
machineRun(8)
check("seen in the cartridge, it has", cartEntered, true)
var inGame = machineState()
regPC = 0x0100
machineRun(8)
check("and a call into the BIOS does not undo it", cartEntered, true)
powerOn(BIOS, ZAXXON)
check("the snapshot taken in the game is valid", machineStateValid(inGame), true)
machineRestore(inGame)
check("and puts it back", cartEntered, true)

## ── A snapshot at any moment ─────────────────────────────────────────────────────────────────────────────────────────────────────
## The game is going (the title, then the options): the console is kept, run on, put back, and run on again: the second time must be the first.
func runImages(n)
    for f = 1, n do
        runSession(FRAME_T)
    end
end

powerOn(BIOS, ZAXXON)
quickOpen("")
check("nothing is kept yet", hasQuick(), false)
check("so there is nothing to go back to", quickLoad(), false)
runImages(40)
quickSave()
runImages(60)
var later = fingerprint()
var movedOn = "{regPC} {totalCycles}"
check("a snapshot can be gone back to", quickLoad(), true)
check("the console is where it was", "{regPC} {totalCycles}" <> movedOn, true)
runImages(60)
check("and goes on exactly as it did the first time", fingerprint(), later)
quickLoad()
runImages(60)
check("as many times as it is asked", fingerprint(), later)

## It is also kept in the store, under the name of the game, and a run that has nothing in memory takes it from there.
quickOpen("test snapshot")
quickForget()
powerOn(BIOS, ZAXXON)
runImages(40)
quickSave()
runImages(60)
later = fingerprint()
quick = nil
check("the snapshot of the store is trusted when it is valid", hasQuick(), true)
quickLoad()
runImages(60)
check("and brings the console back", fingerprint(), later)
quickOpen("another game")
check("a snapshot belongs to its game", hasQuick(), false)
quickOpen("test snapshot")
var stored = data.get(quickKey())
stored.cpu.pc = 0x10000
data.set(quickKey(), stored)
quick = nil
check("a snapshot of the store that is not valid is not trusted", hasQuick(), false)
stored.cpu.pc = 100
stored.ram = [1, 2, 3]
data.set(quickKey(), stored)
quick = nil
check("neither is one whose RAM has the wrong size", hasQuick(), false)
stored.ram = [0].repeat(0x400)
stored.vdp.reg = [0, 0, 0]
data.set(quickKey(), stored)
quick = nil
check("nor one whose video chip is not whole", hasQuick(), false)
quickForget()
check("forgetting it empties the store", data.get(quickKey()), nil)
quickOpen("")

print("colecovision machine: ALL GREEN")
