## A session of the machine, as the program runs it and without anything drawn: power-on with or without a tape, and what goes on from image to
## image — the processor, the video's frame count, the first minutes of a machine that boots faster than it would, and what a tape needs typed for
## it. oric.ol puts a screen and a sound on top of this; the tests run it as it is.

import "machine.ol"
import "ula.ol"
import "keys.ol"
import "tape.ol"

const TURBO_CYCLES = 300000         ## while the machine boots, which takes 2.5 million cycles, it runs faster than it would
const BOOT_LIMIT = 4000000
const LOAD_DELAY = 40               ## images between the end of a tape and the RUN typed for it

global frameClock = 0               ## emulated cycles since the last image
global booting = false
global autoText = nil               ## what is typed once the machine is at its prompt
global runAfter = false             ## a BASIC program that does not start by itself: RUN when the tape is loaded
global runDelay = 0

## The machine as it is at power-on, with `tapeBytes` in the drive (nil for none). The ROM is the 16 KB of `rom`.
func powerOn(rom, tapeBytes)
    tapeEject()
    loadRom(rom)
    tapeTraps()
    machineReset()
    videoWrite = ulaWrite
    ulaReset()
    keysReset()
    frameClock = 0
    autoText = nil
    runAfter = false
    runDelay = 0
    booting = true
    if tapeBytes <> nil then
        var info = tapeInfo(tapeBytes)
        tapeInsert(tapeBytes)
        autoText = CLOAD_TEXT
        runAfter = info <> nil and info[1] == TYPE_BASIC and info[2] == AUTO_NONE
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
    if booting and (atPrompt() or totalCycles > BOOT_LIMIT) then
        booting = false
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
    keysTick()
end
