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

## The Spectrum as it is at power-on, with `tape` in the drive (nil for none): it is loaded by itself once the machine is at its prompt. Or, with a `snapshot`
## (nil for none), as that file says, at once. The ROM is the 16 KB of `rom`.
func powerOn(rom, tape, snapshot)
    loadRom(rom)
    machineReset()
    keysReset()
    tapeInsert(tape)
    plainArrows = tape <> nil or snapshot <> nil
    booting = true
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
    end
    keysTick(totalCycles // FRAME_T)
end

## A snapshot at any moment
## `quickSave` keeps the machine as it is, `quickLoad` puts it back and it goes on from there. It is a .SNA snapshot (`makeSna`) with what that format does not
## say: whether the processor was in a HALT, both interrupt flip-flops, where the tape was, so that a game that goes back to the tape finds it where it was, whether the machine was
## still booting, and the program counter with the two bytes that .SNA puts it over, under the stack pointer: a program that reads its data with POP has some there, and a stack
## pointer at the bottom of the RAM has no room for it. The last three are not in the snapshots kept before them.
## The snapshot is also put in the store (lib/quicksave.ol) under the name of the program, so that the next run of the same game can go back to it: `quickLoad`
## takes the one in memory, or else the one of the store, which is only trusted when it has the shape `quickValid` asks of it.
func quickValid(t)
    return isShaped(t, ["halted"], {iff1: [0, 1], eiDelay: [0, 1], tape: [1, 65535]}, {}) and isBytes(t.sna, SNA_SIZE)
        and (t.frameT == nil or isWhole(t.frameT, 0, FRAME_T)) and (t.booting == nil or isBool(t.booting))
        and (t.pc == nil or (isWhole(t.pc, 0, 0xFFFF) and isWhole(t.under, 0, 0xFFFF)))
end

func quickSave()
    quickKeep({sna: makeSna(), halted: haltedFlag, iff1: iff1, eiDelay: eiDelay, tape: tapePos, frameT: frameT,
               booting: booting, pc: regPC, under: read16(regSP - 2)})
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
    if quick.pc <> nil then
        regPC = quick.pc
        write16(regSP - 2, quick.under)
    end
    keysReset()
    beeperReset(totalCycles)
    booting = quick.booting == true
    recHeader = nil
    return true
end
