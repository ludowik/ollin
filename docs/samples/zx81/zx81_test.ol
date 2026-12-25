## The ZX81 as a whole (docs/samples/zx81): the memory the Z80 sees, the ports, the line and the NMI, the ROM booting to its prompt, the picture the processor
## makes by running the display file, BASIC typed on the keys, and the tape (SAVE and LOAD done by the machine in place of the ROM's pulses). Nothing here needs a
## screen: the picture is read from the bytes the machine keeps of it.

import "session.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"
import "../lib/quicksave_testlib.ol"

var rom = file.read("roms/zx81.rom")

const FRAME = 65000

func frames(n)
    for i = 1, n do
        runSession(FRAME)
    end
end

## Runs a machine that was just powered on to its prompt.
func boot()
    var guard = 0
    while booting and guard < 100 do
        frames(1)
        guard += 1
    end
end

## Types a line as keys, and lets the machine take it: until every key has gone down and up, then a while longer (the ROM needs one).
func enter(line)
    enterLine(line)
    var guard = 0
    while keysBusy() and guard < 4000 do
        frames(1)
        guard += 1
    end
    frames(50)
end

## Runs until `text` is on the screen, looking every ten images, at most `limit` of them; returns whether it came.
func runUntil(text, limit)
    for i = 1, limit // 10 do
        frames(10)
        if onScreen(text) then
            return true
        end
    end
    return false
end

## The 8 bytes of the lines of row `row` of the picture, column `col`.
func glyphAt(row, col)
    var bytes = []
    for l = row * 8, row * 8 + 7 do
        bytes.push(shown[l * PIC_W + col + 1])
    end
    return bytes.join(",")
end

## The machine as a whole, but the lines its interrupts come in by, which are asked again before each instruction.
func fingerprint()
    var c = cpuState()
    var h = hashOf(pix, 1, #pix, hashOf(shown, 1, #shown, hashOf(mem, 1, 0x10000)))
    return "{totalCycles} {lineT} {frameCount} {lastPresent} {dispLine} {dispCol} {leadPasses} {syncEnd} {passEnded} {shownLines} {nmiOn} {vsyncOn} {h} | {c.rg.join(",")} {c.rg2.join(",")}"
        + " {c.xy.join(",")} {c.sp} {c.pc} {c.i} {c.r} {c.wz} {c.q} {c.iff1} {c.iff2} {c.im} {c.halted} {c.eiDelay} {c.nmi}"
end

## The same, and what is marked changed in the picture.
func everything()
    return "{fingerprint()} | {dirtyLines.join(",")} | {shownEnds.join(",")} | {curEnds.join(",")} | {changing.join(",")}"
end

const BUDGETS = [FRAME, FRAME, 1, 300, 12, 13, 500, 25, 7]

## The machine goes on from where it is for `images` images, then again from there with everything run instruction by instruction: the two are compared after each. The
## budgets are of all sizes, so that a run in one go is cut at any place.
func bothWays(name, images)
    var from = machineState()
    var picture = "{leadPasses} {syncEnd}"
    leadPasses = -1
    syncEnd = -1
    var seen = []
    for fast in [true, false] do
        fastPaths = fast
        machineRestore(from)
        check("{name}: the snapshot holds the picture in progress", "{leadPasses} {syncEnd}", picture)
        var marks = []
        for i = 1, images do
            for l = 1, PIC_H do
                dirtyLines[l] = false
            end
            machineRun(BUDGETS[(i - 1) % #BUDGETS + 1])
            marks.push(everything())
        end
        seen.push(marks)
    end
    fastPaths = true
    for i = 1, images do
        assert(seen[1][i] == seen[2][i], "{name}: the fast paths and the instruction-by-instruction run differ at image {i}:\n{seen[1][i]}\n{seen[2][i]}")
    end
end

func enterProgram(lines)
    powerOn(rom, nil)
    boot()
    for line in lines do
        enter(line)
    end
    enter("RUN")
end

## The memory and the ports

powerOn(rom, nil)
checkHex("the ROM is at 0000", read8(0), 0xD3)
checkHex("and again at 2000", read8(0x2000), 0xD3)
write8(0, 0x55)
checkHex("a write to the ROM changes nothing", read8(0), 0xD3)
write8(0x4100, 0x77)
checkHex("the RAM is at 4000", read8(0x4100), 0x77)
checkHex("and is seen again in the upper half, where the video looks", read8(0xC100), 0x77)
write8(0xC200, 0x66)
checkHex("a write there reaches the same RAM", read8(0x4200), 0x66)

pressKey("a", true)
checkHex("the keyboard: the half-row of A, with A down, reads a 0 at its place", ioInZx81(0xFDFE) & 0x1F, 0x1E)
checkHex("a half-row that was not asked for reads no key", ioInZx81(0xFEFE) & 0x1F, 0x1F)
checkHex("two half-rows asked at once give both", ioInZx81(0xFCFE) & 0x1F, 0x1E)
pressKey("a", false)
checkHex("nothing down reads all ones", ioInZx81(0x00FE) & 0x1F, 0x1F)
check("a port with bit 0 set is not the keyboard", ioInZx81(0x00FF), 0xFF)

ioOutZx81(0xFE, 0)
check("OUT to FE turns the NMI generator on", nmiOn, true)
ioOutZx81(0xFD, 0)
check("OUT to FD turns it off", nmiOn, false)

## The line and the interrupts

## A halted processor with the NMI generator on is woken at the end of the line by a non-maskable interrupt, which pushes where it was.
powerOn(rom, nil)
nmiOn = true
iff1 = 0
haltedFlag = true
regSP = 0x7FF0
regPC = 0x4001
machineRun(LINE_T - lineT + 20)
check("a line gives a non-maskable interrupt, which wakes a HALT", haltedFlag, false)
checkHex("and pushes the address after the HALT", read16(0x7FEE), 0x4001)
check("the line is 207 T-states", LINE_T, 207)

## With the interrupts allowed, R asks for the maskable one while its bit 6 is clear.
powerOn(rom, nil)
nmiOn = false
iff1 = 1
imMode = 1
haltedFlag = true
regSP = 0x7FF0
regPC = 0x4001
regR = 0x00
machineRun(40)
check("a halted processor is woken by the interrupt R asks for", haltedFlag, false)
checkHex("which pushed the address after the HALT", read16(0x7FEE), 0x4001)

powerOn(rom, nil)
nmiOn = false
iff1 = 1
haltedFlag = true
regSP = 0x7FF0
regPC = 0x4001
regR = 0x70
machineRun(40)
check("while bit 6 is set, it is not asked for", haltedFlag, true)
machineRun(40)
check("but R goes on counting through the HALT (a refresh a cycle) and reaches it", haltedFlag, false)

## The ROM boots

powerOn(rom, nil)
check("nothing is on the screen before the ROM has run", screenRows().len(), 0)
boot()
check("the ROM reaches its prompt", atPrompt(), true)
check("which is a K in the bottom line, the keyword cursor", screenRows()[24].trim(), "K")
check("and nothing above", screenRows()[23].trim(), "")
check("the screen is shown fifty times a second, as the ROM draws it", frameCount > 100, true)
var ink = 0
for l = 184, 191 do
    for c = 0, 3 do
        if shown[l * PIC_W + c + 1] <> 0 then
            ink += 1
        end
    end
end
check("the cursor is in the picture: pixels in the bottom-left corner", ink > 0, true)
var other = 0
for l = 0, 183 do
    for c = 0, PIC_W - 1 do
        if shown[l * PIC_W + c + 1] <> 0 then
            other += 1
        end
    end
end
check("and the rest is blank", other, 0)
var dirty = 0
for l = 1, PIC_H do
    if dirtyLines[l] then
        dirty += 1
    end
end
check("the lines drawn are marked for whoever draws them", dirty > 0, true)

## BASIC on the keys

enter("10 PRINT " + QUOTE + "HELLO" + QUOTE)
check("a line typed is in the program", runUntil("10", 10), true)
check("the picture is the 24 rows of the ROM", pictureLines(), PIC_NORMAL)
enter("RUN")
check("and runs", runUntil("HELLO", 300), true)
check("it ends with the report 0/10", onScreen("0/10"), true)

enter("PLOT 0,43")
check("a quarter of a character is the top of its cell, in one piece", glyphAt(0, 0), "240,240,240,240,0,0,0,0")

## The tape

var written = []
tapeWritten = func(name, bytes)
    written.push([name, bytes])
end
enter("SAVE " + QUOTE + "MINE" + QUOTE)
frames(40)
check("a SAVE hands its program over once, under its name", written.len(), 1)
check("with the name that was given", written[1][1], "MINE")
var saved = written[1][2]
check("it begins with the system variables: VERSN, 0", saved[1], 0)
var eLine = word16(saved, 12)
check("and holds what E_LINE says: from 4009 to the end of the program", #saved, eLine - 0x4009)

enter("NEW")
frames(150)
check("NEW starts the machine over, as at power-on: the prompt is back", atPrompt(), true)
check("NEW forgets the program", runUntil("10 PRINT", 5), false)
tapeLibrary = func(name)
    if name == "MINE" then
        return saved
    end
    return nil
end
enter("LOAD " + QUOTE + "MINE" + QUOTE)
frames(40)
enter("LIST")
check("a LOAD of that name brings it back", runUntil("10 PRINT", 20), true)

powerOn(rom, saved)
var waited = 0
while tapePos <= #saved and waited < 3000 do
    frames(10)
    waited += 10
end
check("a tape in the drive is read by the LOAD that is typed at the prompt, to its end", tapePos > #saved, true)
frames(40)
enter("LIST")
check("and the program it holds is there", runUntil("10 PRINT", 20), true)
powerOn(rom, saved)
for i = 1, 200 do
    runSession(CPU_HZ // 144)
end
check("the LOAD is typed whole on a host that shows 144 images a second too: the tape is read", tapePos > #saved, true)
tapeLibrary = nil

## A LOAD of a name nothing has waits, as the machine does without a tape: nothing is loaded.
powerOn(rom, nil)
boot()
enter("LOAD " + QUOTE + "NOPE" + QUOTE)
frames(100)
check("nothing was loaded: there is no program to list", screenRows()[1].trim(), "")
check("and the machine is still waiting in the LOAD", atPrompt(), false)

## The programs of the example

check("the menu lists BASIC, the programs that are there and the size of RAM", choiceLabels(menuEntries()).join(","), "BASIC,Hello,Squares,Plot,3D Monster Maze,ZX Chess,Mazogs,Flight Simulation,Memory: 16 KB")
check("they are in groups", choiceGroups(menuEntries()).join(","), ",Programs,Programs,Programs,Games,Games,Games,Games,Options")
var expected = {"programs/hello.p": "HELLO FROM THE ZX81", "programs/squares.p": "81", "programs/plot.p": "", "games/monstermaze.p": "ANYONE THERE?", "games/zxchess.p": "ZXCHESS-II", "games/mazogs.p": "A MAZE ADVENTURE GAME", "games/flight.p": "PSION  COMPUTERS"}
for entry in menuEntries() do
    var bytes = entryFile(entry)
    if bytes <> nil then
        var last = word16(bytes, 12)
        check("{entry[2]} is at least as long as its E_LINE says (a tape of someone else's may carry bytes after the end)", #bytes >= last - 0x4009, true)
        powerOn(rom, bytes, entry[4])
        if expected[entry[2]] == "" then
            frames(700)
            var inked = 0
            for b in shown do
                if b <> 0 then
                    inked += 1
                end
            end
            check("{entry[2]} is loaded and runs by itself: it draws", inked > 50, true)
        else
            check("{entry[2]} is loaded and runs", runUntil(expected[entry[2]], 2500), true)
            if entry[2] == "games/zxchess.p" then
                frames(20)
                check("ZX Chess has more than the 24 rows of the ROM's screen, and the picture keeps them (a board of 8 ranks of 3 rows)", shownLines > PIC_NORMAL, true)
                var comma = blockOf(mem, 0x1E00 + 0x1A * 8 + 1, 8).join(",")
                var commas = 0
                for row = 0, 31 do
                    for col = 0, PIC_W - 1 do
                        commas += glyphAt(row, col) == comma and 1 or 0
                    end
                end
                check("its display routine is its own, and the characters are whole too: the commas of its first question", commas, 3)
            end
        end
        bothWays(entry[2], 30)
    end
end

## The fast paths

## What `machineRun` runs in one go must be the same, to the T-state and the byte, as running every instruction.
enterProgram(["10 LET A=1", "20 PRINT A;A/3", "30 LET A=A+1", "40 IF A>9 THEN CLS", "50 GOTO 20"])
check("the program of the comparison runs", runUntil("0.33333333", 100), true)
bothWays("a BASIC program, SLOW", 60)
enterProgram(["FAST", "10 LET A=1", "20 LET A=A+1/A", "30 PAUSE 2", "40 GOTO 20"])
bothWays("a BASIC program, FAST", 60)

## The interrupt handlers of the ROM with a stack that is not in the RAM (what is pushed is lost), or that is seen in the upper half, and those of another ROM.
for sp in [0x3000, 0xF000, 0x4001] do
    powerOn(rom, nil)
    frames(150)
    regSP = sp
    bothWays("the stack at {sp:X}", 18)
end
powerOn(rom, nil)
boot()
var atWork = machineState()
var otherRom = rom.copy()
otherRom[0x67 + 1] = 0x00
powerOn(otherRom, nil)
machineRestore(atWork)
bothWays("a ROM whose NMI does not count the lines", 18)

## A line is copied from the last picture only when what it is made of is the same: not after a snapshot whose memory is another, nor when the glyphs are in the RAM.
powerOn(rom, nil)
machineRestore(atWork)
frames(5)
var screen = word16(atWork.ram, 0x0D)
atWork.ram[screen - RAM_START + 2] = 0x80
bothWays("a snapshot with another character on the screen", 6)
machineRestore(atWork)
frames(3)
check("the character of the snapshot is on the picture", glyphAt(0, 0), "255,255,255,255,255,255,255,255")
regI = 0x50
frames(5)
write8(0x5000, 0x3C)
frames(3)
check("a glyph in the RAM that changes is drawn as it is now", glyphAt(0, 5).split(",")[1], "60")

## Hand-made machine code at 4100, with 16 INC A at 4200, and the machine about to run it (its interrupts off, its NMI generator too).
func machineCode(bytes)
    powerOn(rom, nil)
    for i = 0, 15 do
        write8(0x4200 + i, 0x3C)
    end
    for i = 1, #bytes do
        write8(0x40FF + i, bytes[i])
    end
    regPC = 0x4100
    regSP = 0x7000
    rg[8] = 0
end

machineCode([0xC3, 0x00, 0xC2])
bothWays("a jump to the upper half, whose bytes are characters", 6)
machineCode([0xED, 0x45])
write16(0x7000, 0x4200)
iff2 = 1
regR = 0x7E
imMode = 1
bothWays("a RETN that allows the interrupts, which R asks for at once", 6)

## An LDIR that copies over itself, at the other addresses its bytes are seen at: the iteration that does it is the last of that LDIR.
func copyOverItself(de)
    machineCode([0xED, 0xB0])
    setHL(0x4200)
    setDE(de)
    setBC(8)
end
copyOverItself(0xC0FE)
bothWays("an LDIR over itself, seen in the upper half", 6)
copyOverItself(0xC0FE)
machineRun(3 * 21 + 40)
check("three bytes were copied, then the instruction copied was run", "{getBC()} {rg[8] > 0}", "5 true")

## The RAM that is plugged in

## A machine with `kb` KB of RAM, booted to its prompt.
func bootWith(kb)
    ramKb = kb
    powerOn(rom, nil)
    boot()
end

bootWith(16)
check("16 KB (the default): the ROM finds its RAMTOP at 8000", read16(0x4004), 0x8000)
write8(0x9000, 0x55)
check("16 KB: the upper half is the lower half again (a write at 9000 is seen at 1000: ROM, so not written; at 5000 it is)", read8(0x1000) <> 0x55, true)
write8(0xD000, 0x66)
check("16 KB: and D000 is 5000", read8(0x5000), 0x66)

bootWith(48)
check("48 KB: the ROM still looks for RAM only up to 8000", read16(0x4004), 0x8000)
check("48 KB: the machine boots to its prompt, the picture made from the lower half", atPrompt(), true)
write8(0x9000, 0x55)
write8(0xF000, 0x77)
check("48 KB: the upper half is RAM of its own", "{read8(0x9000)},{read8(0xF000)}", "85,119")
check("48 KB: and it is not the lower half", read8(0x1000) <> 0x55 and read8(0x5000) <> 0x66, true)
enter("POKE 40000,170")
check("48 KB: BASIC writes it by POKE (40000 is 9C40)", read8(40000), 170)
bothWays("48 KB", 30)

bootWith(32)
write8(0xB000, 0x11)
write8(0xC000, 0x22)
check("32 KB: RAM up to BFFF", read8(0xB000), 0x11)
check("32 KB: and nothing above it: a write is lost, a read gives the open bus", read8(0xC000), UNPOPULATED)
check("32 KB: the machine boots to its prompt", atPrompt(), true)

bootWith(1)
check("1 KB: the ROM finds the end of the 1 KB it has", read16(0x4004), 0x4400)
write8(0x4123, 0x99)
check("1 KB: the RAM repeats: a write at 4123 is seen at 4523 and at 7D23", "{read8(0x4523)},{read8(0x7D23)}", "153,153")
check("1 KB: the machine boots to its prompt", atPrompt(), true)
enter("PRINT 2+3")
check("1 KB: and runs BASIC", onScreen("5"), true)
bothWays("1 KB", 30)
copyOverItself(0x44FE)
bothWays("1 KB: an LDIR over itself, seen 1 KB above", 6)

ramKb = 16

## A snapshot at any moment
## A program that is running when the snapshot is taken goes on exactly as it did, and what happened after the snapshot is gone: the processor, the RAM, the video's
## counters and the two pictures are all as they were.
ramKb = 16
powerOn(rom, nil)
boot()
quickOpen("a program that was never snapshotted")
check("nothing is kept yet", hasQuick(), false)
check("so there is nothing to go back to", quickLoad(), false)
enter("10 LET A=A+1")
enter("20 GOTO 10")
enterLine("RUN")
frames(30)
quickOpen("")
quickSave()
frames(40)
var reference = fingerprint()
check("a snapshot can be gone back to", quickLoad(), true)
var stale = 0
for l = 1, PIC_H do
    if not changing[l] or not dirtyLines[l] then
        stale += 1
    end
end
check("every line of the picture is drawn again after it (the lines of the picture in progress included)", stale, 0)
frames(40)
check("the machine goes on exactly as it did the first time", fingerprint(), reference)
quickLoad()
frames(40)
check("as many times as it is asked", fingerprint(), reference)

powerOn(rom, nil)
boot()
enter("LET A=57")
quickOpen("test snapshot")
quickForget()
quickSave()
enter("LET A=9")
quick = nil
check("the snapshot of the store is trusted when it is valid", quickLoad(), true)
enter("PRINT A*2")
check("it brings back the variable of the BASIC", onScreen("114"), true)
quickOpen("test snapshot")
checkSpoiled("a snapshot of the store that is not valid is not trusted", func(s) s.machine.cpu.pc = 0x10000 end)
checkSpoiled("neither is one whose RAM has the wrong size", func(s) s.machine.ram = [1, 2, 3] end)
checkSpoiled("nor one made with another RAM", func(s) s.machine.ramKb = 48 end)
quickForget()
check("forgetting it empties the store", data.get(quickKey()), nil)
quickOpen("")

## The size of RAM the menu offers
check("the next size after 1 KB is 16", ramSizeAfter(1, 1), 16)
check("the next after 48 goes round to 1", ramSizeAfter(48, 1), 1)
check("the one before 16 is 1", ramSizeAfter(16, -1), 1)
check("the one before 1 goes round to 48", ramSizeAfter(1, -1), 48)

var entries = menuEntries()
check("the size of RAM is a setting, a program is not", "{isSetting(entries[#entries])},{isSetting(entries[1])}", "true,false")
check("and says what its keys do", entryHint(entries[#entries]) <> nil and entryHint(entries[1]) == nil, true)
check("BASIC puts nothing in the drive", entryFile(entries[1]), nil)
check("the snapshot of a program is kept under its name and its RAM", snapshotName(entries[2]), "Hello 16K")
changeMemory(1)
check("another size is on the line of the menu", menuEntries()[#entries][1], "Memory: 32 KB")
check("and the snapshot of a program is another one", snapshotName(entries[2]), "Hello 32K")
ramKb = 16
recallMemory()
check("the size is the one of the last time", ramKb, 32)
for bad in [nil, 17, "48"] do
    data.set(MEMORY_KEY, bad)
    ramKb = 16
    recallMemory()
    check("what the store holds is not a size of RAM ({bad}): the default stays", ramKb, 16)
end
data.delete(MEMORY_KEY)

print("zx81: ALL GREEN")
