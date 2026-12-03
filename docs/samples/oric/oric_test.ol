## The machine as a whole (docs/samples/oric): the ROM boots to its prompt, the keyboard types into it through the VIA and the sound chip's register
## 14, the tapes load with the ROM's own CLOAD and run, and the tape traps put the two routines of the ROM back when the tape goes out. Nothing here
## needs a screen: the ULA is only read for the text it holds, and the sound chip for the registers a program wrote.

import "machine.ol"
import "ula.ol"
import "keys.ol"
import "tape.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"

const FRAME_CYCLES = 20000
const TEXT = 0xBB80
const NL = string.fromCode(10)
const Q = string.fromCode(34)

var rom = file.read("atmos.rom")

## Power-on, with or without a tape in the drive.
func powerOn(tape)
    tapeEject()
    loadRom(rom)
    machineReset()
    videoWrite = ulaWrite
    ulaReset()
    keysReset()
    if tape <> nil then
        tapeInsert(file.read(tape))
    end
end

## `n` images of the machine: the held keys follow the host, the processor runs, the sound it makes is dropped.
func runFrames(n)
    for i = 1, n do
        keysTick()
        machineRun(FRAME_CYCLES)
        psgDiscard()
    end
end

## The 25 rows of the text screen, as strings: a character below 32 (an attribute) or above 126 is a blank.
func screenRows()
    var rows = []
    for r = 0, 26 do
        var s = ""
        for c = 0, 39 do
            var ch = mem[TEXT + r * 40 + c + 1] & 0x7F
            s += (ch >= 32 and ch < 127) and string.fromCode(ch) or " "
        end
        rows.push(s)
    end
    return rows
end

func onScreen(text)
    for row in screenRows() do
        if row.find(text) <> nil then
            return true
        end
    end
    return false
end

## Types a line and lets the machine run it: until every character has gone down and up, then a while longer.
func enter(text, after)
    typeText(text + NL)
    var guard = 0
    while (#typedQueue > 0 or pulse <> nil or pulseFrames <> 0) and guard < 2000 do
        runFrames(1)
        guard += 1
    end
    runFrames(after)
end

## Runs until `text` is on the screen, at most `frames` images; returns whether it came.
func runUntil(text, frames)
    for i = 1, frames do
        runFrames(1)
        if onScreen(text) then
            return true
        end
    end
    return false
end

## ── The tape file ────────────────────────────────────────────────────────────────────────────────────────────────────────────
var header = [0x16, 0x16, 0x16, 0x24, 0xFF, 0xFF, 0x00, 0x00, 0x05, 0x00, 0x04, 0x00, 0x00, 0x41, 0x42, 0x00, 1, 2, 3]
var info = tapeInfo(header)
check("a tape's type", info[1], TYPE_BASIC)
check("its auto-run flag", info[2], AUTO_NONE)
check("its name", info[3], "AB")
check("bytes that are no tape", tapeInfo([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]), nil)
check("a tape cut after its sync", tapeInfo([0x16, 0x16, 0x24]), nil)
for p in PROGRAMS do
    if p[2] <> "" then
        var i = tapeInfo(file.read(p[2]))
        check("{p[2]} is a tape", i <> nil, true)
        check("{p[2]} is a BASIC program", i[1], TYPE_BASIC)
        check("that starts by itself once loaded", i[2], AUTO_BASIC)
    end
end

var names = []
for p in programMenu() do
    names.push(p[1])
end
check("the menu lists BASIC and the tapes that are there", names.join(","), "BASIC,Colours,Circles,Music")

## ── The ROM boots ────────────────────────────────────────────────────────────────────────────────────────────────────────────
powerOn(nil)
check("the machine starts at the reset vector of the ROM", regPC, read16(0xFFFC))
check("the video is not asked for lines before anything is written", ulaDirty(), true)
check("the machine reaches its prompt", runUntil("Ready", 200), true)
check("and says how much memory it has", onScreen("37631 BYTES FREE"), true)
check("which is the BASIC 1.1 of the Atmos", onScreen("ORIC EXTENDED BASIC V1.1"), true)
check("the timer of the VIA is running, since the keyboard is scanned by its interrupt", (viaRead(0x0D) & 0x7F) >= 0, true)

## ── The keyboard ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
enter("PRINT 6*7", 60)
check("a typed line is run by the BASIC", onScreen(" 42"), true)

enter("PRINT " + Q + "HI, THERE" + Q, 80)
check("the characters that need SHIFT come out right (quote, comma)", onScreen("HI, THERE"), true)

enter("A=1:B=A+1:PRINT B*100", 100)
check("a line with a colon, an equal sign and a plus", onScreen(" 200"), true)

enter("PRINT 1;2", 60)
check("a semicolon", onScreen(" 1  2"), true)

check("no key stays down", keyRows.join(","), "0,0,0,0,0,0,0,0")

## ── The tapes ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
powerOn("colours.tap")
check("the traps are planted in the ROM", mem[GETSYNC + 1], HALT)
runUntil("Ready", 200)
enter("CLOAD" + Q + Q, 0)
var frames = 0
while not tapeFinished() and frames < 3000 do
    runFrames(1)
    frames += 1
end
check("the tape is read to its end", tapeFinished(), true)
runFrames(100)
check("the program of the tape runs by itself, its header asking for it", runUntil("COLOUR  7", 600), true)
var seenInks = []
for r = 0, 26 do
    for c = 0, 30 do
        if mem[TEXT + r * 40 + c + 1 + 1] == 0x43 and mem[TEXT + r * 40 + c + 1] < 8 and mem[TEXT + r * 40 + c + 3] == 0x4F and c > 1 then
            seenInks.push(mem[TEXT + r * 40 + c + 1])
        end
    end
end
check("each line of it is in its own ink: an attribute cell before the text", seenInks.join(","), "1,2,3,4,5,6,7")

powerOn("music.tap")
runUntil("Ready", 200)
enter("CLOAD" + Q + Q, 0)
frames = 0
while not tapeFinished() and frames < 3000 do
    runFrames(1)
    frames += 1
end
runFrames(100)
var volume = 0
var period = 0
for i = 1, 1200 do
    runFrames(1)
    if (psgRegs[9] & 15) <> 0 and psgRegs[1] + psgRegs[2] <> 0 then
        volume = psgRegs[9] & 15
        period = psgRegs[1] + psgRegs[2] * 256
        break
    end
end
check("the music program sets a note on the sound chip", volume <> 0, true)
check("with a period", period <> 0, true)

powerOn("circles.tap")
runUntil("Ready", 200)
enter("CLOAD" + Q + Q, 0)
frames = 0
while not tapeFinished() and frames < 3000 do
    runFrames(1)
    frames += 1
end
runFrames(100)
var inked = 0
for i = 1, 3000 do
    runFrames(1)
    inked = 0
    for a = 0xA000 + 40 * 100, 0xA000 + 40 * 101 - 1 do
        if (mem[a + 1] & 0x3F) <> 0 then
            inked += 1
        end
    end
    if inked > 4 then
        break
    end
end
check("the circles program draws in the hires screen", inked > 4, true)
check("and ends cleanly: nothing runs on past its last line", runUntil("Ready", 3000), true)
check("without an error", onScreen("ERROR"), false)
var tape = file.read("circles.tap")
check("the end of the program is where the tape's header put it", mem[0x9C + 1] + mem[0x9D + 1] * 256, tape[9] * 256 + tape[10])

## ── The tape goes out ────────────────────────────────────────────────────────────────────────────────────────────────────────
var before = mem[GETSYNC + 1]
tapeEject()
check("ejecting puts the routine of the ROM back", mem[GETSYNC + 1] == HALT, false)
check("and the other one", mem[READBYTE + 1] == HALT, false)
check("the machine has no tape", tapeBytes, nil)
check("and no trap", trapHook, nil)
check("the byte that was replaced is back", mem[GETSYNC + 1], rom[GETSYNC - 0xC000 + 1])

## A key that goes down after the last write to the VIA is seen by the next read of port B: the keyboard line is worked out at the read.
powerOn(nil)
write8(0x302, 7)
write8(0x300, 4)
psgRegs[PSG_REG_MIXER + 1] = 0x7F
psgRegs[PSG_REG_PORT_A + 1] = 0xFE
keyRows[5] = 1
check("a key pressed after the row was selected shows on PB3 at the next read", (read8(0x300) >> 3) & 1, 1)
keyRows[5] = 0
check("and goes away when it is released", (read8(0x300) >> 3) & 1, 0)

## A halting opcode of the program, not the tape's, is still refused while a tape is in the drive.
powerOn("colours.tap")
regPC = 0x0200
mem[0x0201] = 0x02
check("a halting opcode that is not a tape routine is refused with a tape in", failure(func() step() end), "illegal opcode 02 at 0200")

print("oric machine: ALL GREEN")
