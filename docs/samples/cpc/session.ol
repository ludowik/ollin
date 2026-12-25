## A session of the machine, as the program runs it and without anything drawn: power-on, and what goes on from image to image. cpc.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "video.ol"
import "keys.ol"
import "../lib/quicksave.ol"

const BOOT_FRAMES = 42          ## after which BASIC says that it is ready
const BOOT_STEP = 6             ## how many of them go by in an image

global booting = false

global startText = nil          ## what is typed once BASIC is ready, nil once it is done

## The CPC as it is at power-on, with the image `disk` in its drive, whose file `start` is run once BASIC is ready (nil: the one the disk seems to want). Without a disk (nil) it is the BASIC, with an empty disk to
## save on. What the programs write is kept under `name`.
func powerOn(rom, disk, name, start = nil)
    keepDisk()
    loadRoms(rom)
    machineReset()
    diskInsert(disk or blankDisk(), name)
    videoReset()
    keysReset()
    inGame = disk <> nil
    startText = nil
    if inGame then
        startText = start <> nil and RUN_TEXT + start or startCommand()
    end
    if inGame and startText == nil then
        throw "nothing starts this disk"
    end
    booting = true
end

## One image of the host: the machine runs `budget` T-states (faster while it boots, and without sound), and the held keys follow the host.
func runSession(budget)
    if booting then
        machineRun(BOOT_STEP * FRAME_T)
        psgDiscard()
        booting = totalCycles < BOOT_FRAMES * FRAME_T
        if not booting and startText <> nil then
            typeText(startText + NEWLINE)
        end
    else
        machineRun(budget)
        if not keysBusy() then
            startText = nil
        end
    end
    keepDiskSoon(CPU_HZ // 2)
    keysTick(frameCount)
end

## A snapshot at any moment (lib/quicksave.ol)
func sessionState()
    keepDisk()
    return {machine: machineState(), booting: booting, startText: startText, diskCount: diskCount}
end

func sessionStateValid(state)
    return isShaped(state, ["booting"], {diskCount: [0, 1 << 40]}, {}) and machineStateValid(state.machine) and (state.startText == nil or typeof(state.startText) == "string")
end

func sessionRestore(state)
    keepDisk()
    machineRestore(state.machine)
    videoResume()
    keysReset()
    booting = state.booting
    startText = state.startText
    if startText <> nil and not booting then
        typeText(NEWLINE + startText + NEWLINE)         ## the snapshot was taken while it was being typed: what is there of the line is thrown away
    end
end
