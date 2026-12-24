## The machine as a whole (docs/samples/oric): the ROM boots to its prompt, the keyboard types into it through the VIA and the sound chip's register
## 14, the tapes load with the ROM's own CLOAD and run, and the tape traps put the two routines of the ROM back when the tape goes out. Nothing here
## needs a screen: the ULA is only read for the text it holds, and the sound chip for the registers a program wrote.

import "session.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"

var rom = file.read("roms/atmos.rom")

## Power-on, with the tape of that file in the drive (nil for none).
func boot(tapeFile)
    var bytes = nil
    if tapeFile <> nil then
        bytes = file.read(tapeFile)
    end
    powerOn(rom, bytes)
end

## `n` images of the machine, as the program runs them; the sound it makes is dropped.
func runFrames(n)
    for i = 1, n do
        runSession(FRAME_CYCLES)
        psgDiscard()
    end
end

## Types a line and lets the machine run it: until every character has gone down and up, then a while longer.
func enter(text, after)
    typeText(text + NEWLINE)
    var guard = 0
    while keysBusy() and guard < 2000 do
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

## Runs until the tape in the drive has been read to its end, at most `frames` images; returns whether it was.
func runUntilTapeRead(frames)
    for i = 1, frames do
        runFrames(1)
        if tapeFinished() then
            return true
        end
    end
    return false
end

## Boots with a tape, which the session loads by itself, and waits for it to be read and for what it runs to settle.
func loadTape(tapeFile)
    boot(tapeFile)
    check("the tape {tapeFile} is read to its end", runUntilTapeRead(3000), true)
    runFrames(100)
end

## ── The tape file ────────────────────────────────────────────────────────────────────────────────────────────────────────────
var header = [0x16, 0x16, 0x16, 0x24, 0xFF, 0xFF, 0x00, 0x00, 0x05, 0x00, 0x04, 0x00, 0x00, 0x41, 0x42, 0x00, 1, 2, 3]
var info = tapeInfo(header)
check("a tape's type", info[1], TYPE_BASIC)
check("its auto-run flag", info[2], AUTO_NONE)
check("its name", info[3], "AB")
check("bytes that are no tape", tapeInfo([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]), nil)
check("a tape cut after its sync", tapeInfo([0x16, 0x16, 0x24]), nil)

## A tape of several files is wound to the one a program asks for.
func fileOnTape(letter, data)
    return [0x16, 0x16, 0x16, 0x24, 0xFF, 0xFF, 0x80, 0x00, 0x05, #data, 0x05, 0x00, 0x00, letter.code(), 0x00].concat(data)
end
var fileA = fileOnTape("A", [1, 2, 3])
var fileB = fileOnTape("B", fileOnTape("C", [9]))       ## data that looks like a file is not one
var reel = fileA.concat(fileB).concat(fileA)
var secondA = #fileA + #fileB + 1
check("a file further on the tape is found", tapeFind(reel, "B", 1), #fileA + 1)
check("one behind is found too: the tape is rewound", tapeFind(reel, "B", secondA), #fileA + 1)
check("of two with the same name, the next one", tapeFind(reel, "A", 2), secondA)
check("the one the tape is at counts", tapeFind(reel, "A", 1), 1)
check("a file inside the data of another is not a file", tapeFind(reel, "C", 1), nil)
check("nor is a name the tape does not have", tapeFind(reel, "D", 1), nil)
## The games whose tape begins with a file of machine code, not a BASIC program.
const CODE_FIRST = ["games/diamant_ile_maudite.tap", "games/petscii_robots.tap", "games/boulder_dash.tap", "games/impossible_mission.tap", "games/stormlord.tap"]
for p in PROGRAMS do
    if p[2] <> "" then
        var i = tapeInfo(file.read(p[2]))
        check("{p[2]} is a tape", i <> nil, true)
        if CODE_FIRST.has(p[2]) then
            check("{p[2]} begins with a file of machine code", i[1], 0x80)
        else
            check("{p[2]} is a BASIC program", i[1], TYPE_BASIC)
            check("that starts by itself once loaded", i[2] <> AUTO_NONE, true)
        end
    end
end

check("the menu lists BASIC and the tapes that are there", choiceLabels(availableEntries(PROGRAMS)).join(","), "BASIC,Colours,Circles,Music,L'Aigle d'Or,Manic Miner,3D Fongus,Le Diamant de l'Ile Maudite,Attack of the PETSCII Robots,Boulder Dash,Impossible Mission,Oricium,Rush Hour 4K,Stormlord")

## ── The ROM boots ────────────────────────────────────────────────────────────────────────────────────────────────────────────
boot(nil)
check("the machine starts at the reset vector of the ROM", regPC, read16(0xFFFC))
check("the video is not asked for lines before anything is written", ulaDirty(), true)
check("the machine reaches its prompt", runUntil("Ready", 200), true)
check("and says how much memory it has", onScreen("37631 BYTES FREE"), true)
check("which is the BASIC 1.1 of the Atmos", onScreen("ORIC EXTENDED BASIC V1.1"), true)

## ── The keyboard ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
enter("PRINT 6*7", 60)
check("a typed line is run by the BASIC", onScreen(" 42"), true)

enter("PRINT " + QUOTE + "HI, THERE" + QUOTE, 80)
check("the characters that need SHIFT come out right (quote, comma)", onScreen("HI, THERE"), true)

enter("A=1:B=A+1:PRINT B*100", 100)
check("a line with a colon, an equal sign and a plus", onScreen(" 200"), true)

enter("PRINT 1;2", 60)
check("a semicolon", onScreen(" 1  2"), true)

check("the CAPS lock is on at power-on", capsOn(), true)
toggleCaps()
runFrames(60)
check("toggleCaps switches it off", capsOn(), false)
enter("PRINT " + QUOTE + "aA" + QUOTE, 80)
check("with it off, small and capital letters come out as typed", onScreen("  aA"), true)
toggleCaps()
runFrames(60)
check("and it switches back on", capsOn(), true)
enter("PRINT " + QUOTE + "bB" + QUOTE, 80)
check("with it on, letters are capitals", onScreen("  BB"), true)

check("no key stays down", keyRows.join(","), "0,0,0,0,0,0,0,0")

## ── The tapes ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
boot("programs/colours.tap")
check("the traps are planted in the ROM", mem[GETSYNC + 1], HALT)
check("the tape is read to its end", runUntilTapeRead(3000), true)
runFrames(100)
check("the program of the tape runs by itself, its header asking for it", runUntil("COLOUR  7", 600), true)
var seenInks = []
for r = 0, 26 do
    for c = 2, 30 do
        var at = TEXT_SCREEN + r * 40 + c + 1
        if mem[at] < 8 and mem[at + 1] == 0x43 and mem[at + 2] == 0x4F then
            seenInks.push(mem[at])
        end
    end
end
check("each line of it is in its own ink: an attribute cell before the text", seenInks.join(","), "1,2,3,4,5,6,7")

## A BASIC program that does not run by itself is run once it is loaded, after a pause.
var plain = file.read("programs/colours.tap")
plain[8] = AUTO_NONE
powerOn(rom, plain)
check("a tape without the auto-run flag is read to its end", runUntilTapeRead(3000), true)
check("and its program is not running yet", onScreen("COLOUR"), false)
check("until a RUN is typed for it", runUntil("COLOUR  7", 800), true)

loadTape("programs/music.tap")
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

loadTape("programs/circles.tap")
var inked = 0
for i = 1, 3000 do
    runFrames(1)
    inked = 0
    for a = HIRES_SCREEN + 40 * 100, HIRES_SCREEN + 40 * 101 - 1 do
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
var tape = file.read("programs/circles.tap")
check("the end of the program is where the tape's header put it", mem[0x9C + 1] + mem[0x9D + 1] * 256, tape[9] * 256 + tape[10])

## A tape that is not ours: the adventure game L'Aigle d'Or (Loriciels, 1984), two BASIC files, the first of which loads the second and runs.
boot("games/aigle_dor.tap")
check("the game's title screen comes up from its own two files", runUntil("APPUYEZ SUR UNE TOUCHE", 3000), true)
check("without an error", onScreen("ERROR"), false)
typeText(" ")
check("a key goes through to the game, which shows its commands", runUntil("COMMANDES", 800), true)

## The other games of games/ come up from their tapes too, each as far as its first screen (no game was played).
boot("games/manic_miner.tap")
check("Manic Miner (the conversion for the Oric) waits for a key at its title", runUntil("PLEASE PRESS ANY KEY", 3000), true)
check("without an error", onScreen("ERROR"), false)
boot("games/3d_fongus.tap")
check("3D Fongus shows its rules from its three files", runUntil("difficulte", 3000), true)
check("without an error", onScreen("ERROR"), false)
boot("games/diamant_ile_maudite.tap")
check("Le Diamant de l'Ile Maudite, three tapes in one, asks for ESC from its first part", runUntil("Press.ESC pour jouer", 3000), true)
check("without an error", onScreen("ERROR"), false)

## The games that draw their own letters show no text to look for: what they put in the hires screen is.
func inkedCells()
    var n = 0
    for a = HIRES_SCREEN, HIRES_SCREEN + 7999 do
        if (mem[a + 1] & 0x60) <> 0 and (mem[a + 1] & 0x3F) <> 0 then
            n += 1
        end
    end
    return n
end
func hiresSum()
    var sum = 0
    for a = HIRES_SCREEN, HIRES_SCREEN + 7999 do
        sum = (sum * 31 + mem[a + 1]) & 0xFFFFFF
    end
    return sum
end
func holdKey(name, n)
    pressKey(name, true)
    runFrames(n)
    pressKey(name, false)
    runFrames(5)
end
for name in ["impossible_mission", "oricium", "stormlord"] do
    boot("games/{name}.tap")
    check("{name} is read to its end", runUntilTapeRead(3000), true)
    runFrames(100)
    check("and draws its title", inkedCells() > 1000, true)
    var title = hiresSum()
    holdKey("space", 10)
    runFrames(100)
    check("which the space bar leaves", hiresSum() <> title, true)
end
boot("games/rush_hour_4k.tap")
check("Rush Hour 4K shows its title", runUntil("GAME PROGRAMMING", 3000), true)
typeText("b")
check("and its first puzzle", runUntil("LEVEL 1", 600), true)

## The two games in several files: each is asked for by its name, and not in the order of the tape. Returns whether the last one read is the one of that name.
func lastRead(name)
    var start = tapeFind(tapeBytes, name, 1)
    return tapePos > start and tapePos <= tapeInfo(tapeBytes, start)[4] + 1
end
boot("games/petscii_robots.tap")
runFrames(700)
check("Attack of the PETSCII Robots loads its tune last, and shows its menu", lastRead("MUSIC1"), true)
typeText(" ")
runFrames(300)
check("a game begins with the first level", lastRead("LEVELA"), true)
boot("games/boulder_dash.tap")
runFrames(500)
check("Boulder Dash loads its engine and its splash", lastRead("BSPLASH"), true)
holdKey("up", 10)
holdKey("space", 10)
runFrames(200)
holdKey("space", 10)
runFrames(300)
check("then the caves of the version that was chosen, the last of the tape here", lastRead("BBCAVES"), true)

## ── The tape goes out ────────────────────────────────────────────────────────────────────────────────────────────────────────
tapeEject()
check("the machine has no tape", tapeBytes, nil)
check("the read routines stay trapped: a CLOAD with nothing to read waits, as it does without a tape", mem[GETSYNC + 1], HALT)
tapeEject()
check("ejecting twice does nothing", tapeBytes, nil)

## ── Saving ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
var library = {}
var written = []
tapeLibrary = func(name) return library[name] end
tapeWritten = func(name, bytes)
    library[name] = bytes
    written.push(name)
end

boot(nil)
runUntil("Ready", 200)
enter("10 PRINT " + QUOTE + "SAVED" + QUOTE, 40)
enter("CSAVE" + QUOTE + "PROG" + QUOTE, 200)
check("a CSAVE hands its file over once, under its name", written.join(","), "PROG")
var saved = library["PROG"]
var savedInfo = tapeInfo(saved)
check("the file is a tape: BASIC", savedInfo[1], TYPE_BASIC)
check("with the name that was given", savedInfo[3], "PROG")
check("and a sync before the header", saved[1] == 0x16 and saved[2] == 0x16 and saved[3] == 0x16 and saved[4] == 0x24, true)
var endAt = saved[4 + 5] * 256 + saved[4 + 6]
var startAt = saved[4 + 7] * 256 + saved[4 + 8]
check("it holds what the header says: from the start address to the end", #saved, 4 + 9 + 5 + (endAt - startAt))
var program = []
for k = startAt, endAt - 1 do
    program.push(mem[k + 1])
end
var dataFrom = #saved - (endAt - startAt) + 1
var same = true
for k = 1, #program do
    if program[k] <> saved[dataFrom + k - 1] then
        same = false
    end
end
check("and the bytes are the program as the BASIC keeps it", same, true)

enter("NEW", 40)
enter("CLS", 40)
enter("LIST", 40)
check("NEW forgets the program", onScreen("10 PRINT"), false)
enter("CLS", 40)
enter("CLOAD" + QUOTE + "PROG" + QUOTE, 200)
enter("CLS", 40)
enter("LIST", 80)
check("a CLOAD of that name brings it back", onScreen("10 PRINT " + QUOTE + "SAVED"), true)
enter("RUN", 80)
check("and it runs", onScreen("SAVED"), true)

## A second save under the same name is a second file; a name nothing knows reads what is in the drive.
enter("20 PRINT 1", 40)
enter("CSAVE" + QUOTE + "PROG" + QUOTE, 200)
check("a CSAVE of the same name hands over a new file", written.join(","), "PROG,PROG")
check("which is longer: it holds the new line", #library["PROG"] > #saved, true)

## A CSAVE that was broken off does not leave a half file behind that the next one would finish.
tapeTraps()
recordByte(0x16)
recordByte(0x24)
check("the two bytes are kept", #recBytes, 2)
totalCycles += WRITE_GAP + 1
recordByte(0x77)
check("a byte after a long silence starts a new file", recBytes.join(","), "119")

## A key that goes down after the last write to the VIA is seen by the next read of port B: the keyboard line is worked out at the read.
boot(nil)
write8(0x302, 7)
write8(0x300, 4)
psgRegs[PSG_REG_MIXER + 1] = 0x7F
psgRegs[PSG_REG_PORT_A + 1] = 0xFE
keyRows[5] = 1
check("a key pressed after the row was selected shows on PB3 at the next read", (read8(0x300) >> 3) & 1, 1)
keyRows[5] = 0
check("and goes away when it is released", (read8(0x300) >> 3) & 1, 0)

## A halting opcode of the program, not the tape's, is still refused while a tape is in the drive.
boot("programs/colours.tap")
regPC = 0x0200
mem[0x0201] = 0x02
check("a halting opcode that is not a tape routine is refused with a tape in", failure(step), "illegal opcode 02 at 0200")

## ── The fast paths ───────────────────────────────────────────────────────────────────────────────────────────────────────────
## The machine skips the ROM's key-wait loop in bulk. It must be exact: the same session run with and without the skip ends in the same cycle, the
## same registers, the same memory and the same screen, even though keys are typed while the loop waits.

## Everything that could tell two runs of the same session apart.
func fingerprint()
    var h = 0
    for i = 1, 0xC000 do
        h = (h * 31 + mem[i]) & 0xFFFFFFF
    end
    return "{totalCycles} {regA} {regX} {regY} {regS} {regPC} {fN}{fV}{fD}{fI}{fZ}{fC} {h} {vidFrames} {screenRows().join("|")}"
end

func fastSession(fast)
    fastPaths = fast
    boot(nil)
    runFrames(60)
    enter("PRINT 7*6", 5)
    runFrames(37)
    enter("10 FOR I=1 TO 300:A=A+I:NEXT", 3)
    enter("RUN", 30)
    var f = fingerprint()
    fastPaths = true
    return f
end

var slow = fastSession(false)
var skipping = fastSession(true)
check("the key-wait skip changes nothing the machine can tell", skipping, slow)
check("the session printed the product", onScreen("42"), true)

## ── A snapshot at any moment ─────────────────────────────────────────────────────────────────────────────────────────────────────
## A program that is running when the snapshot is taken goes on exactly as it did, and what happened after the snapshot is gone: the VIA, the sound chip, the processor,
## the RAM and the video are all as they were.
func snapshotRun()
    boot(nil)
    runFrames(60)
    enter("10 FOR I=1 TO 1000:A=A+I:NEXT:PRINT A", 3)
    enter("RUN", 4)
    quickOpen("")
    quickSave()
    runFrames(40)
    return fingerprint()
end

quickOpen("a program that was never snapshotted")
check("nothing is kept yet", hasQuick(), false)
check("so there is nothing to go back to", quickLoad(), false)
var reference = snapshotRun()
runFrames(300)
check("the program went on and printed its sum", onScreen("500500"), true)
recBytes = [1, 2, 3]
check("a snapshot can be gone back to", quickLoad(), true)
check("a CSAVE in progress is forgotten", #recBytes, 0)
check("and the sum is not on the screen yet", onScreen("500500"), false)
runFrames(40)
check("the machine goes on exactly as it did the first time", fingerprint(), reference)
quickLoad()
runFrames(40)
check("as many times as it is asked", fingerprint(), reference)

boot(nil)
runFrames(60)
enter("A=57", 5)
quickOpen("test snapshot")
quickForget()
quickSave()
enter("A=9", 5)
quick = nil
check("the snapshot of the store is trusted when it is valid", quickLoad(), true)
enter("PRINT A*2", 5)
check("it brings back the variable of the BASIC", onScreen("114"), true)
quickOpen("test snapshot")
var stored = data.get(quickKey())
stored.machine.cpu.pc = 0x10000
data.set(quickKey(), stored)
quick = nil
check("a snapshot of the store that is not valid is not trusted", hasQuick(), false)
stored.machine.cpu.pc = 100
stored.machine.via.t1 = "x"
data.set(quickKey(), stored)
quick = nil
check("neither is one with a timer that is not a number", hasQuick(), false)
stored.machine.via.t1 = 5
stored.machine.via.total += 5000000
data.set(quickKey(), stored)
quick = nil
check("nor one whose console clock is far ahead of the VIA's", hasQuick(), false)
stored.machine.via.total -= 5000000
stored.frameClock = 1 << 30
data.set(quickKey(), stored)
quick = nil
check("nor one with more cycles waiting for a frame than a frame holds", hasQuick(), false)
quickForget()
check("forgetting it empties the store", data.get(quickKey()), nil)
quickOpen("")

## ── Port A with nothing on it ─────────────────────────────────────────────────────────────────────────────────────────────────
write8(0x030C, 0xDD)
write8(0x0303, 0xC0)
check("port A reads 1 where nothing drives it: there is no joystick", read8(0x0301) & 0x3F, 0x3F)
write8(0x0303, 0xFF)
write8(0x0301, 0x00)
write8(0x030C, 0xFF)
write8(0x030C, 0xDD)
write8(0x0303, 0x00)
write8(0x030C, 0xDF)
check("and what the sound chip puts there while it is read", read8(0x0301), psgRegs[1])
write8(0x030C, 0xDD)
check("which it lets go afterwards", read8(0x0301), 0xFF)

## ── The page of the chips: the VIA is at 0300-030F and the rest is the open bus ──────────────────────────────────────────────────
boot(nil)
runFrames(60)
viaWrite(REG_IER, 0xC0)
var ierBefore = viaIer
ioWrite(0x33E, 0x7F)
check("a write to the rest of the page does not reach the VIA's registers", viaIer, ierBefore)
check("a read there gives the open bus", ioRead(0x314), OPEN_BUS)

## ── A write to the video RAM that changes nothing does not tell the video ───────────────────────────────────────────────────────
var told = 0
videoWrite = func(a) told += 1 end
write8(0xA010, 7)
write8(0xA010, 7)
check("the first write of a byte tells the video, the second (the same byte) does not", told, 1)
write8(0xA010, 8)
check("a different byte does", told, 2)
videoWrite = ulaWrite

## ── The ROM's byte routine leaves the flags it leaves: N follows bit 7 of the byte ──────────────────────────────────────────────
tapeBytes = [0x80, 0x01]
tapePos = 1
fN = 0
regPC = READBYTE
check("the trap for the byte routine is the machine's own", trapHook(READBYTE) <> nil, true)
check("a byte with bit 7 sets N", fN, 1)
trapHook(READBYTE)
check("and one without clears it", fN, 0)
tapeBytes = nil

## The menu lists what was saved, the newest first, after the programs that come with the example.
for name in savedNames() do
    forgetTape(name)
end
check("with nothing saved, the menu is the fixed programs", choiceLabels(menuEntries()).join(","), "BASIC,Colours,Circles,Music,L'Aigle d'Or,Manic Miner,3D Fongus,Le Diamant de l'Ile Maudite,Attack of the PETSCII Robots,Boulder Dash,Impossible Mission,Oricium,Rush Hour 4K,Stormlord,Space 1999,1337,Athanor,Athanor 2,Blake's 7")
saveTape("OLD", file.read("programs/colours.tap"))
saveTape("NEW", file.read("programs/circles.tap"))
var listed = menuEntries()
check("a saved program is a line of the menu, the newest first", choiceLabels(listed).join(","), "BASIC,Colours,Circles,Music,L'Aigle d'Or,Manic Miner,3D Fongus,Le Diamant de l'Ile Maudite,Attack of the PETSCII Robots,Boulder Dash,Impossible Mission,Oricium,Rush Hour 4K,Stormlord,Space 1999,1337,Athanor,Athanor 2,Blake's 7,NEW (saved),OLD (saved)")
check("the lines are listed in groups: the demos, the games, then the saved programs", choiceGroups(listed).join(","), ",Demos,Demos,Demos," + ["Games"].repeat(10).join(",") + "," + ["Games on disk"].repeat(5).join(",") + ",Saved,Saved")
var fixed = #availableEntries(PROGRAMS) + #DISKS
check("and the line says which program it is", listed[fixed + 1][4], "NEW")
for i = 1, fixed do
    check("a program that comes with the example has no saved name", listed[i][4], nil)
end
for i = 1, MAX_SAVED_IN_MENU + 3 do
    saveTape("EXTRA{i}", file.read("programs/music.tap"))
end
check("the menu shows only the newest few", menuEntries().len(), fixed + MAX_SAVED_IN_MENU)

## A saved program, started from the menu as the program does it, loads by itself.
powerOn(rom, savedTape("EXTRA1"))
check("a saved program is read from the drive", runUntilTapeRead(3000), true)
check("and it is the one that was kept: it runs", runUntil("MUSIC", 1500), true)
for name in savedNames() do
    forgetTape(name)
end
check("the test leaves nothing saved", data.keys().len(), 0)

print("oric machine: ALL GREEN")
