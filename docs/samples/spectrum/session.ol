## A session of the machine, as the program runs it and without anything drawn: power-on with or without a tape, and what goes on from image to image.
## spectrum.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "video.ol"
import "keys.ol"
import "tape.ol"
import "snapshot.ol"
import "../lib/quicksave.ol"

const LOAD_TEXT = "LOAD " + QUOTE + QUOTE      ## the command that loads the tape in the drive, whatever its name

global booting = false
global autoText = nil           ## what is typed once the machine is at its prompt

## The Spectrum as it is at power-on, with `tape` in the drive (nil for none): it is loaded by itself once the machine is at its prompt. Or, with a `snapshot`
## (nil for none), as that file says, at once. The ROM is the 16 KB of `rom`.
func powerOn(rom, tape, snapshot)
    tapeEject()
    loadRom(rom)
    machineReset()
    tapeTraps()
    keysReset()
    booting = true
    autoText = nil
    if snapshot <> nil then
        loadSna(snapshot)
        booting = false
    elseif tape <> nil then
        tapeInsert(tape)
        autoText = LOAD_TEXT
    end
end

## The machine has booted: the bottom line of the screen shows the copyright message the ROM puts there.
func atPrompt()
    return onScreen("1982 Sinclair")
end

## One image of the host: the machine runs `budget` T-states, the held keys follow the host, and what a tape needs typed is typed.
func runSession(budget)
    machineRun(budget)
    if booting and atPrompt() then
        booting = false
        if autoText <> nil then
            typeLine(autoText)
            typeText(NEWLINE)
            autoText = nil
        end
    end
    keysTick()
end

## ── A snapshot at any moment ─────────────────────────────────────────────────────────────────────────────────────────────────
## `quickSave` keeps the machine as it is, `quickLoad` puts it back and it goes on from there. It is a .SNA snapshot (`makeSna`) with what that format does not
## say: whether the processor was in a HALT, both interrupt flip-flops, and where the tape was, so that a game that goes back to the tape finds it where it was.
## The snapshot is also put in the store (lib/quicksave.ol) under the name of the program, so that the next run of the same game can go back to it: `quickLoad`
## takes the one in memory, or else the one of the store, which is only trusted when it has the shape `quickValid` asks of it.
func quickValid(t)
    return typeof(t) == "map" and isBool(t.halted) and isWhole(t.iff1, 0, 1) and isWhole(t.eiDelay, 0, 1) and isWhole(t.tape, 1, 65535) and isBytes(t.sna, SNA_SIZE)
        and (t.frameT == nil or isWhole(t.frameT, 0, FRAME_T))
end

func quickSave()
    quickKeep({sna: makeSna(), halted: haltedFlag, iff1: iff1, eiDelay: eiDelay, tape: tapePos, frameT: frameT})
end

## Whether a snapshot can be gone back to.
func hasQuick()
    return quickHas(quickValid)
end

## Returns whether there was a snapshot to go back to.
func quickLoad()
    if not hasQuick() then
        return false
    end
    loadSna(quick.sna)
    haltedFlag = quick.halted
    iff1 = quick.iff1
    eiDelay = quick.eiDelay
    tapePos = quick.tape
    if quick.frameT <> nil then
        frameT = quick.frameT
    end
    keysReset()
    beeperReset(totalCycles)
    booting = false
    autoText = nil
    return true
end
