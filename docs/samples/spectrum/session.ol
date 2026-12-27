## A session of the machine, as the program runs it and without anything drawn: power-on with or without a tape, and what goes on from image to image.
## spectrum.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "video.ol"
import "keys.ol"
import "tape.ol"
import "snapshot.ol"
import "../lib/quicksave.ol"

const BOOT_CYCLES = 500000      ## while the machine boots, which takes 3 million T-states, it runs faster than it would

global booting = false
global runAfter = false         ## the tape holds a program that does not start by itself: RUN is typed once it is loaded

## The Spectrum as it is at power-on, with `tape` in the drive (nil for none): it is loaded by itself once the machine is at its prompt. Or, with a `snapshot`
## (nil for none), as that file says, at once. The ROM is the 16 KB of `rom`.
func powerOn(rom, tape, snapshot)
    loadRom(rom)
    machineReset()
    keysReset()
    tapeInsert(tape)
    plainArrows = tape <> nil or snapshot <> nil
    booting = true
    runAfter = tape <> nil and not startsItself(tape)
    if snapshot <> nil then
        loadSna(snapshot)
        booting = false
    end
end

## The machine has booted: the bottom line of the screen shows the copyright message the ROM puts there.
func atPrompt()
    return onScreen("1982 Sinclair")
end

## One image of the host: the machine runs `budget` T-states (faster while it boots), the held keys follow the host, and what a tape needs typed is typed.
func runSession(budget)
    if booting then
        ## The boot is silent, and its sound would come in faster than it plays: it would wait in the stream and make all that follows late.
        machineRun(BOOT_CYCLES)
        beeperReset(totalCycles)
    else
        machineRun(budget)
    end
    if booting and atPrompt() then
        booting = false
        if tapeBytes <> nil then
            enterLine(LOAD_TEXT)
        end
    elseif runAfter and tapeFinished() and onScreen("0 OK") then
        runAfter = false
        enterLine("RUN")
    end
    keysTick(totalCycles // FRAME_T)
end

## A snapshot at any moment (lib/quicksave.ol)
## It is the machine, what is being typed, and where the tape was: a game that goes back to the tape finds it where it was, and one taken while the machine boots still loads it.
func sessionState()
    return {machine: machineState(), booting: booting, runAfter: runAfter, tapePos: drivePos(), typing: typingState()}
end

func sessionStateValid(state)
    return isShaped(state, ["booting", "runAfter"], {tapePos: [1, 1 << 40]}, {}) and machineStateValid(state.machine) and typingStateValid(state.typing)
end

func sessionRestore(state)
    machineRestore(state.machine)
    keysReset()
    typingRestore(state.typing, pressShifts)
    booting = state.booting
    runAfter = state.runAfter
    returnToDrive()
    tapePos = state.tapePos
    recHeader = nil
end
