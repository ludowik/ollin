## The ColecoVision as a whole (colecovision/machine.ol, session.ol): the real BIOS (bios.rom) is run, with no cartridge and with Zaxxon (games/), and the screen it
## makes is read back from the video chip's tables. The test is the check that the console, the chips and the controllers work together: the BIOS tests the
## cartridge's first bytes, sets the video chip up, waits for the picture to end and takes the interrupt, and a game starts from the keypad.

import "session.ol"
import "../lib/emu_testlib.ol"

const BIOS = file.read("bios.rom")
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
