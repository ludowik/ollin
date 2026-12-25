## The machine as a whole (docs/samples/spectrum): the ROM boots to its copyright line and finds 48 KB, the interrupt of the frame counts the frames and the keyboard
## types into BASIC, a program is saved and loaded back by the ROM's own SAVE and LOAD, the loudspeaker plays the ROM's BEEP routine at the pitch it was asked, a
## snapshot starts a machine where the first one was, and the game of the menu loads and answers a key. Nothing here needs a screen: the picture is read from
## the memory.

import "session.ol"
import "programs.ol"
import "../lib/quicksave_testlib.ol"

var rom = file.read("roms/spectrum.rom")

func runImages(n)
    for i = 1, n do
        runSession(70000)
    end
end

## Runs until `text` is on the screen, at most `images` images; returns whether it came.
func runUntil(text, images)
    for i = 1, images do
        runSession(70000)
        if onScreen(text) then
            return true
        end
    end
    return false
end

## Runs until the tape in the drive has been read to its end, at most `images` images; returns whether it was.
func runUntilTapeRead(images)
    for i = 1, images do
        runSession(70000)
        if tapeFinished() then
            return true
        end
    end
    return false
end

func boot(tape, snapshot)
    powerOn(rom, tape, snapshot)
    var guard = 0
    while booting and guard < 400 do
        runSession(70000)
        check("the sound of the boot is not kept for the stream: it comes in faster than it plays", beepAt, totalCycles)
        guard += 1
    end
end

## Types a line and lets the machine run it.
func enter(text, images)
    enterLine(text)
    var guard = 0
    while keysBusy() and guard < 2000 do
        runSession(70000)
        guard += 1
    end
    runImages(images)
end

## Starts with `tape` in the drive and lets the machine load it; returns whether it was read to its end.
func loadsTape(tape)
    boot(tape, nil)
    var guard = 0
    while not tapeFinished() and guard < 3000 do
        runSession(70000)
        guard += 1
    end
    return tapeFinished()
end

## The ROM boots
boot(nil, nil)
check("the ROM has put its copyright line on the screen", onScreen("1982 Sinclair Research Ltd"), true)
check("the machine found 48 KB of RAM: the top of the memory the ROM keeps is the last byte of the RAM less the room it needs", read16(0x5CB2), 65367)
check("the border is white at power-on", border, 7)
check("the arrows of BASIC are those of its editor", plainArrows, false)

## A host that shows 144 images a second: two quotes typed faster than the ROM scans the keyboard would be taken for one.
boot([1, 0, 0], nil)
for i = 1, 200 do
    runSession(CPU_HZ // 144)
end
check("the LOAD of a tape is typed whole on a fast screen: the machine has begun it", tapeFinished(), true)
boot(nil, nil)

## The interrupt of the frame
var f0 = read8(0x5C78) | (read8(0x5C79) << 8)
var c0 = frameCount
runImages(50)
var f1 = read8(0x5C78) | (read8(0x5C79) << 8)
check("the ROM's own frame counter (FRAMES) goes up once for each frame the machine ran", f1 - f0, frameCount - c0)
assert(frameCount - c0 >= 49 and frameCount - c0 <= 51, "50 images of 70,000 cycles are about 50 frames: {frameCount - c0}")
check("a frame is 69,888 cycles", FRAME_T, 69888)

## Runs up to the next turn of the flash; returns the frame it came at.
func flashTurn()
    var phase = flashPhase()
    while flashPhase() == phase do
        machineRun(FRAME_T)
    end
    return frameCount
end
check("the flashing cells turn over every 16 frames", flashTurn() - flashTurn(), -16)

## BASIC
enter("PRINT 6*7", 5)
check("PRINT 6*7 prints 42", onScreen("42"), true)
check("and the ROM says it went well", onScreen("0 OK"), true)
enter("PRINT " + QUOTE + "Hello" + QUOTE, 5)
check("a string is printed as it was typed, capitals and all", onScreen("Hello"), true)

## A HALT is run in one go, and the machine cannot tell
func fingerprint()
    var h = hashOf(mem, 1, 0x10000)
    return "{totalCycles} {frameCount} {frameT} {regPC} {regSP} {rg.join(",")} {regI} {regR} {iff1} {border} {h} {screenRows().join("|")}"
end

func pauseSession(fast)
    fastPaths = fast
    boot(nil, nil)
    enter("PRINT 1", 3)
    enter("PAUSE 100", 0)
    runImages(250)
    enter("PRINT 2", 3)
    var f = fingerprint()
    fastPaths = true
    return f
end

var stepped = pauseSession(false)
var fast = pauseSession(true)
check("the same session with the HALT run one step at a time ends alike", fast, stepped)

## The wait for a key is run in one go, and the machine cannot tell
## At the prompt, stopped at any moment of a frame, with a key that goes down and up.
func promptSession(fast)
    fastPaths = fast
    boot(nil, nil)
    var seen = []
    for i = 1, 60 do
        if i == 20 or i == 24 then
            pressKey("p", i == 20)
        end
        machineRun(9000 + i * 777)
        seen.push("{totalCycles} {frameT} {regPC} {regSP} {regWZ} {regQ} {regR} {rg.join(",")} {rg2.join(",")} {hashOf(mem, 0x5C01, 0x5D00)} {hashOf(mem, regSP - 19, regSP)}")
    end
    fastPaths = true
    return seen
end

var waited = promptSession(true)
var passed = promptSession(false)
for i = 1, #passed do
    check("the wait for a key, run in one go or pass by pass, at stop {i}", waited[i], passed[i])
end
while regPC <> KEY_WAIT or frameT < 1000 or frameT > 60000 do
    machineRun(1)
end
var passAt = totalCycles
machineRun(1)
while regPC <> KEY_WAIT do
    machineRun(1)
end
check("a pass takes the time the machine takes it to", totalCycles - passAt, KEY_WAIT_T)
machineRun(50)
machineRun(5000)
check("and the machine stops at the next one by itself", totalCycles - keyWaitAt < 5000, true)
keyWaitAt = totalCycles - KEY_WAIT_T
check("the passes that end in the time given are run, and the one that crosses its end is not", keyWaitRun(5 * KEY_WAIT_T + 10), 5 * KEY_WAIT_T)
keyWaitAt = totalCycles - KEY_WAIT_T - 1
check("not after a pass that took another time: something happened in it", keyWaitRun(5000), 0)
check("which is the pass the next one is told from", keyWaitAt, totalCycles)
keyWaitAt = totalCycles - KEY_WAIT_T
write8(read16(CURCHL) + 2, 0)
check("nor when the channel has an input routine of its own, which may do anything", keyWaitRun(5000), 0)

## The loudspeaker
## The ROM's BEEPER routine at 03B5, asked for middle C (261.6 Hz) for a second: DE the number of periods, HL the pitch.
boot(nil, nil)
var code = [0x21, 0x6A, 0x06, 0x11, 0x06, 0x01, 0xCD, 0xB5, 0x03, 0x76]
mem.overwrite(0x8001, code)
regPC = 0x8000
regSP = 0xFF00
beeperReset(0)
beepAt = totalCycles
machineRun(3600000)
var samples = beeperTake(totalCycles)
var rising = risings(samples)
assert(rising >= 255 and rising <= 270, "BEEP at 261.6 Hz for a second makes about 262 periods: {rising}")

## The tape: a program saved is a program loaded
var saved = nil
var savedName = nil
tapeWritten = func(name, bytes)
    savedName = name
    saved = bytes
end
boot(nil, nil)
enter("10 PRINT " + QUOTE + "HI THERE" + QUOTE, 2)
enter("SAVE " + QUOTE + "TEST" + QUOTE, 5)
check("the ROM asks to start the tape", onScreen("Start tape"), true)
typeText(" ")
var guard = 0
while saved == nil and guard < 400 do
    runSession(70000)
    guard += 1
end
check("a program is saved by the ROM's own SAVE: its name", savedName, "TEST")
check("it is a header and a block of the program", #tapeParse(saved), 2)
check("the header says a program", tapeInfo(saved)[1][1], 0)

tapeWritten = nil
check("the machine loads the tape by itself", loadsTape(saved), true)
runImages(30)
check("the ROM says which program it found", onScreen("Program: TEST"), true)
enter("RUN", 5)
check("and the program runs: what it prints is on the screen", onScreen("HI THERE"), true)

## A snapshot
boot(nil, nil)
enter("PRINT 6*7", 5)
border = 2
func snaFile()
    var ram = blockOf(mem, ROM_SIZE + 1, RAM_SIZE)
    var sp = regSP - 2
    ram[sp - 0x4000 + 1] = regPC & 0xFF
    ram[sp - 0x4000 + 2] = regPC >> 8
    var header = [regI, rg2[6], rg2[5], rg2[4], rg2[3], rg2[2], rg2[1], rg2[7], rg2[8], rg[6], rg[5], rg[4], rg[3], rg[2], rg[1], xy[2] & 0xFF, xy[2] >> 8, xy[1] & 0xFF, xy[1] >> 8,
                  iff2 << 2, regR, rg[7], rg[8], sp & 0xFF, sp >> 8, imMode, border]
    return header.concat(ram)
end
var sna = snaFile()
var pc = regPC
boot(nil, sna)
check("loading it gives back the screen", onScreen("42"), true)
check("and the border", border, 2)
checkHex("and the program counter, taken from the stack", regPC, pc)
runImages(10)
enter("PRINT 100", 5)
check("and the machine goes on from there: it takes a line", onScreen("100"), true)
haltedFlag = true
eiDelay = 1
loadSna(sna)
check("a processor that was in a HALT is not any more", haltedFlag or eiDelay <> 0, false)
check("a file of the wrong size is refused", failure(func() loadSna([1, 2, 3]) end) <> nil, true)

## The game of the menu
var entries = menuEntries()
check("the menu has BASIC first", entries[1][1], "BASIC")
check("and then a game", entries[2][1], "Manic Miner")
var gameTape, noSnapshot = entryMedia(entries[2])
check("a .tap file is a tape and not a snapshot", noSnapshot, nil)
check("a .sna file is a snapshot", isSnapshotFile("games/x.SNA") and not isSnapshotFile("games/x.tap"), true)
check("kept under the name of its file, and BASIC under a name of its own", snapshotName(entries[2]) + "," + snapshotName(entries[1]), "games/manicminer.tap,basic")
check("the tape of the game is read to its end by the ROM's own loader", loadsTape(gameTape), true)
runImages(60)
var drawn = 0
for cell = 0, 767 do
    for line = 0, 7 do
        if mem[cellAddr(cell, line) + 1] <> 0 then
            drawn += 1
            break
        end
    end
end
assert(drawn > 100, "the title screen is drawn: {drawn} cells have something in them")
pressFrames = 40
typeText(NEWLINE)
check("a key at the title brings the first cavern", runUntil("Central Cavern", 400), true)
runImages(5)
check("with the score", onScreen("High Score 000000"), true)
check("and the air", onScreen("AIR"), true)
pressFrames = 4

## The arrows in a game
## The game keeps the miner's x position at 806C and a flag at 806B that is 1 while he is in the air. Held, the right arrow must walk him without a jump: with CAPS SHIFT
## it is a key of the bottom row, which the game takes for the jump key.
func walk(frames)
    var x0 = read8(0x806C)
    var airborne = 0
    pressSpectrum("right", true)
    for i = 1, frames do
        runSession(70000)
        airborne += read8(0x806B)
    end
    pressSpectrum("right", false)
    runImages(40)
    return [read8(0x806C) - x0, airborne]
end
runImages(100)
check("the program of a tape has the arrows of a game", plainArrows, true)
var walked = walk(40)
check("a game's arrow walks the miner", walked[1] > 0, true)
check("without a jump", walked[2], 0)
plainArrows = false
runImages(100)
check("with CAPS SHIFT it is the jump key: the miner is in the air", walk(40)[2] > 0, true)
plainArrows = true

## A snapshot at any moment
quickName = "test snapshot"
quickForget()
check("there is no snapshot to go back to before one is taken", quickLoad(), false)
runImages(100)
var xSaved = read8(0x806C)
quickSave()
check("a snapshot is kept", hasQuick(), true)
var moved = walk(60)
check("the game goes on after it (the miner walked)", read8(0x806C) <> xSaved, true)
check("going back to the snapshot", quickLoad(), true)
check("puts the miner where he was", read8(0x806C), xSaved)
check("and the loudspeaker goes on from the clock the machine is at: samples are not made for the whole run again", beepAt, totalCycles)
check("and the screen shows the game", onScreen("Central Cavern") and onScreen("AIR"), true)
var again = walk(60)
check("from there the game runs: the miner walks as before", again[1], moved[1])

## A new run of the same game: nothing in memory, and the store has the snapshot.
quick = nil
check("a snapshot is gone back to in a later run, from the store", quickLoad(), true)
check("which puts the miner where he was", read8(0x806C), xSaved)
quick = nil
quickName = "another game"
check("the snapshot of one game is not the other's", quickLoad(), false)
quickName = "test snapshot"
checkSpoiled("a store that holds something else than a snapshot is not trusted", func(s) s.machine = [1, 2, 3] end)
checkSpoiled("nor is a snapshot with a byte that is not one", func(s) s.machine.ram[100] = 300 end)
checkSpoiled("nor one whose processor is not whole", func(s) s.machine.cpu.halted = 1 end)
checkSpoiled("nor one whose border is not a colour", func(s) s.machine.border = 8 end)
checkSpoiled("nor one whose place on the tape is not a number", func(s) s.tapePos = "x" end)
runImages(3)
machineRun(1234)
border = 5
quickSave()
var atSave = fingerprint() + regWZ + regQ + regR
runImages(7)
machineRun(777)
var later = fingerprint()
border = 6
quickLoad()
check("the machine is back to the last T-state", fingerprint() + regWZ + regQ + regR, atSave)
runImages(7)
machineRun(777)
check("and does again what it did", fingerprint(), later)
powerOn(rom, [1, 0, 0], nil)
runImages(2)
quickSave()
runImages(5)
recHeader = [0]
booting = false
tapePos = 3
quickLoad()
check("one taken while the machine boots goes back to the boot", booting, true)
check("with the tape where it was", tapePos, 1)
check("and forgets the half of a SAVE", recHeader, nil)
runImages(100)
check("after which the tape is still loaded by itself", tapeFinished(), true)
quickForget()
quickName = ""

## The other games of games/
## Each tape is made of whole blocks, is read to its end by the ROM's own LOAD (the machine takes the loader's routine, whatever calls it, headerless blocks included) and
## leaves no tape error on the screen. What the game does after that is its own: they were looked at in the program, as far as their first screens, and not played.
for name in ["games/jetsetwilly.tap", "games/brucelee.tap", "games/cauldron.tap", "games/lordsofmidnight.tap"] do
    var bytes = file.read(name)
    var used = 0
    for b in tapeParse(bytes) do
        used += 2 + b[2]
    end
    check("{name} is made of whole blocks", used, #bytes)
    check("{name} is read to its end by the ROM's own LOAD", loadsTape(bytes), true)
    runImages(30)
    check("without a tape error", onScreen("Tape loading error"), false)
end

print("spectrum machine: ALL GREEN")
