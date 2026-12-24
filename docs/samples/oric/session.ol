## A session of the machine, as the program runs it and without anything drawn: power-on with or without a tape, and what goes on from image to
## image — the processor, the video's frame count, the first minutes of a machine that boots faster than it would, and what a tape needs typed for
## it. oric.ol puts a screen and a sound on top of this; the tests run it as it is.

import "machine.ol"
import "ula.ol"
import "keys.ol"
import "saves.ol"
import "../lib/quicksave.ol"

const TURBO_CYCLES = 300000         ## while the machine boots, which takes 2.5 million cycles, it runs faster than it would
const BOOT_LIMIT = 4000000
const DISK_QUIET = 500000           ## cycles without a write after which the program is done with what it was writing
const LOAD_DELAY = 40               ## images between the end of a tape and the RUN typed for it

global frameClock = 0               ## emulated cycles since the last image
global booting = false
global keptRam = nil
global diskCount = 0                ## how many times what the disk holds was kept: a snapshot tells by it whether the program has saved since
global diskName = ""                ## the name what the disk holds is kept under
global diskKept = nil               ## function(name, {count, sectors}), called a moment after the program has written on the disk
global bootEnd = 0                  ## when a boot that never comes to its prompt is given up
global autoText = nil               ## what is typed once the machine is at its prompt
global runAfter = false             ## a BASIC program that does not start by itself: RUN when the tape is loaded
global runDelay = 0

func romTrap(pc)
    if bankSeen[2] == BANK_DRIVE then
        if pc <> DRIVE_ENTRY then
            throw "this disk needs the ROM of the drive (at {pc}), which is not here"
        end
        restartOnDisk()
        return 2
    end
    if not basicShown() then
        return nil
    end
    return tapeTrap(pc)
end

const KEPT_FROM = 0x0600             ## the RAM of a program, between the start of a BASIC program and the characters of the screen
const KEPT_TO = 0xB3FF

## BASIC runs first, to get the machine ready for the disk. It tests the memory, and so writes over it, which the drive's ROM does not do: a program can leave a word there for its next
## start. What was there is kept, and `startDisk` puts it back.
func keepRam()
    keptRam = memCopy(KEPT_FROM, KEPT_TO - KEPT_FROM + 1)
end

func restartOnDisk()
    keepRam()
    diskReset()
    showBanks(true, false)
    fI = 1
    regPC = read16(0xFFFC)
    for a = 0xBB80, 0xBFDF do
        write8(a, 0x20)
    end
    bootEnd = totalCycles + BOOT_LIMIT
    booting = true
end

func startDisk()
    if keptRam <> nil then
        mem.overwrite(KEPT_FROM + 1, keptRam)
        keptRam = nil
    end
    ulaRedrawAll()
    diskBoot()
end

## The machine as it is at power-on, with `tape` (nil for none), which can also be the image of a disk, in the drive. The ROM is the 16 KB of `rom`. What was
## kept of a disk under `name` is put back in it.
func powerOn(rom, tape, name = "")
    keepDisk()
    tapeEject()
    diskEject()
    loadRom(rom)
    if tape <> nil and isDisk(tape) then
        diskInsert(tape)
        diskCount = 0
        diskName = name
        var written = savedDisk(name)
        if written <> nil then
            applySectors(written.sectors)
            diskCount = written.count
        end
        tape = nil
    end
    tapeTraps()
    trapHook = romTrap
    machineReset()
    if diskBytes <> nil then
        keepRam()
    end
    videoWrite = ulaWrite
    ulaReset()
    keysReset()
    frameClock = 0
    autoText = nil
    runAfter = false
    runDelay = 0
    bootEnd = BOOT_LIMIT
    booting = true
    if tape <> nil then
        var info = tapeInfo(tape)
        tapeInsert(tape)
        autoText = CLOAD_TEXT
        runAfter = info <> nil and info[1] == TYPE_BASIC and info[2] == AUTO_NONE
    end
end

## Hands over what the disk holds that is not in its file, if something was written since the last time.
func keepDisk()
    if diskBytes == nil or diskChanged == nil then
        return
    end
    diskChanged = nil
    diskCount += 1
    if diskKept <> nil then
        diskKept(diskName, {count: diskCount, sectors: changedSectors()})
    end
end

## The machine has booted: "Ready" is on the screen.
func atPrompt()
    return onScreen("Ready")
end

## One image of the host: the machine runs `budget` cycles (faster while it boots), the video counts the frames it has been given, the held keys follow
## the host, and what a tape needs typed is typed.
func runSession(budget)
    if booting then
        budget = TURBO_CYCLES
    end
    frameClock += machineRun(budget)
    while frameClock >= FRAME_CYCLES do
        frameClock -= FRAME_CYCLES
        ulaFrame()
    end
    if booting and (atPrompt() or totalCycles > bootEnd) then
        booting = false
        if diskBytes <> nil then
            startDisk()
        end
        if autoText <> nil then
            typeText(autoText)
            autoText = nil
        end
    end
    if runAfter and tapeFinished() then
        runAfter = false
        runDelay = LOAD_DELAY
    end
    if runDelay > 0 then
        runDelay -= 1
        if runDelay == 0 then
            typeText("RUN" + NEWLINE)
        end
    end
    if diskChanged <> nil and totalCycles - diskChanged > DISK_QUIET then
        keepDisk()
    end
    keysTick()
end

## ── A snapshot at any moment ─────────────────────────────────────────────────────────────────────────────────────────────────────
## `quickSave` keeps the machine as it is, with what the session does around it (the images, the text that is still to be typed) and where the tape in the drive was;
## `quickLoad` puts it back. It is kept under the name of the program (lib/quicksave.ol), and the tape in the drive is the one the program was started with. A snapshot
## read from the store is only trusted when `quickValid` accepts it.
func quickValid(t)
    return typeof(t) == "map" and machineStateValid(t.machine) and isShaped(t, ["booting", "runAfter"], {frameClock: [0, FRAME_CYCLES], runDelay: [0, 1000], frames: [0, 1 << 40],
        flashPhase: [0, 0x10], tapePos: [1, 1 << 40], tapeLen: [0, 1 << 40]}, {}) and (t.diskCount == nil or isWhole(t.diskCount, 0, 1 << 40)) and (t.autoText == nil or typeof(t.autoText) == "string")
end

func quickSave()
    quickKeep({machine: machineState(), booting: booting, runAfter: runAfter, frameClock: frameClock, runDelay: runDelay, frames: vidFrames, flashPhase: vidFlashPhase,
               tapePos: tapePos, tapeLen: tapeBytes == nil and 0 or #tapeBytes, autoText: autoText,
               diskCount: diskCount})
end

func hasQuick()
    return quickHas(quickValid)
end

## Whether the program has saved on its disk since the snapshot.
func savedSinceQuick()
    return diskBytes <> nil and hasQuick() and (quick.diskCount or 0) < diskCount
end

## Returns whether there was a snapshot to go back to.
func quickLoad()
    if not hasQuick() then
        return false
    end
    keepDisk()
    machineRestore(quick.machine)
    vidFrames = quick.frames
    vidFlashPhase = quick.flashPhase
    ulaRedrawAll()
    keysReset()
    booting = quick.booting
    bootEnd = totalCycles + BOOT_LIMIT
    keptRam = nil
    runAfter = quick.runAfter
    frameClock = quick.frameClock
    runDelay = quick.runDelay
    autoText = quick.autoText
    if tapeBytes <> nil and #tapeBytes == quick.tapeLen then
        tapePos = quick.tapePos
    end
    recBytes = []
    recMark = nil
    recTotal = nil
    recLast = 0
    return true
end
