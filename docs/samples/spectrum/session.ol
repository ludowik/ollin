## A session of the machine, as the program runs it and without anything drawn: power-on with or without a tape, and what goes on from image to image.
## spectrum.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "video.ol"
import "keys.ol"
import "tape.ol"
import "snapshot.ol"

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
global quick = nil

func quickSave()
    quick = {sna: makeSna(), halted: haltedFlag, iff1: iff1, eiDelay: eiDelay, tape: tapePos}
end

func hasQuick()
    return quick <> nil
end

## Returns whether there was a snapshot to go back to.
func quickLoad()
    if quick == nil then
        return false
    end
    loadSna(quick.sna)
    haltedFlag = quick.halted
    iff1 = quick.iff1
    eiDelay = quick.eiDelay
    tapePos = quick.tape
    keysReset()
    beeperReset()
    booting = false
    autoText = nil
    return true
end
