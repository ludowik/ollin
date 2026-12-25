## A session of the machine, as the program runs it and without anything drawn: power-on with or without a tape, and what goes on from image to
## image. zx81.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "video.ol"
import "keys.ol"
import "tape.ol"
import "../lib/quicksave.ol"

const BOOT_CYCLES = 400000      ## while the machine boots, which takes 2 million T-states, it runs faster than it would

global booting = false
global autoRun = []             ## the lines still to type once the tape has been loaded, one at a time as the machine takes each

## The ZX81 as it is at power-on, with `tape` in the drive (nil for none), and `runLines` to type once the program is loaded (an array of lines, nil for none).
## The ROM is the 8 KB of `rom`.
func powerOn(rom, tape, runLines)
    loadRom(rom)
    machineReset()
    keysReset()
    tapeInsert(tape)
    booting = true
    autoRun = (runLines or []).copy()
end

func bottomLine()
    var rows = screenRows()
    if #rows < 24 then
        return ""
    end
    return rows[24].trim()
end

## The machine has booted: the bottom line of the screen holds the cursor of the line being typed (a K, since the keys give keywords) and nothing else.
func atPrompt()
    return frameCount > 5 and bottomLine() == "K"
end

## The LOAD has finished: the ROM reports 0/0, which it does when a program was loaded without being run.
func loadedQuietly()
    return bottomLine() == "0/0"
end

## One image of the host: the machine runs `budget` T-states (faster while it boots), the held keys follow the host, and what a tape needs typed is typed.
func runSession(budget)
    if booting then
        budget = BOOT_CYCLES
    end
    machineRun(budget)
    if booting and atPrompt() then
        booting = false
        if tapeBytes <> nil then
            enterLine(LOAD_TEXT)
        end
    elseif #autoRun > 0 and tapeCurrent <> nil and not keysBusy() and (loadedQuietly() or atPrompt()) then
        enterLine(autoRun.dequeue())
    end
    keysTick(totalCycles // FRAME_T)
end

## A snapshot at any moment
## `quickSave` keeps the machine as it is, with what the session does around it (the text that is still to be typed) and where the tape in the drive was; `quickLoad`
## puts it back. It is kept under the name of the program and of the RAM it runs with (lib/quicksave.ol); the tape in the drive is the one the program was started with
## (a program loaded by name from the saved ones is not looked for again). A snapshot read from the store is only trusted when `quickValid` accepts it.
func quickValid(t)
    return typeof(t) == "map" and machineStateValid(t.machine) and isShaped(t, ["booting", "fromDrive"], {tapePos: [1, 1 << 40]}, {})
        and isArrayOf(t.autoRun, 0, 100, func(l) return typeof(l) == "string" end)
end

func quickSave()
    quickKeep({machine: machineState(), booting: booting, autoRun: autoRun.copy(), tapePos: tapePos, fromDrive: fromDrive()})
end

func hasQuick()
    return quickHas(quickValid)
end

## Returns whether there was a snapshot to go back to.
func quickLoad()
    if not hasQuick() then
        return false
    end
    machineRestore(quick.machine)
    keysReset()
    booting = quick.booting
    autoRun = quick.autoRun.copy()
    tapePos = quick.tapePos
    tapeCurrent = nil
    if quick.fromDrive then
        tapeCurrent = tapeBytes
    end
    recBytes = []
    return true
end
