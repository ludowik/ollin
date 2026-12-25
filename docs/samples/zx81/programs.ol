## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists, and, last, the setting of the RAM that is plugged in. A tape is a .P file, put in a folder beside
## the program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types LOAD "" once the machine is at its
## prompt, and the program runs by itself when it was saved to (with a GOTO after its SAVE).
##
## The programs of programs/ were typed into the emulated BASIC and saved by its own SAVE (tools/zx81_tapes.ol); their listings are in README.md. The tapes of
## games/ are described in games/README.md; credits: docs/THIRD_PARTY.md.

import "bus.ol"
import "tape.ol"
import "../lib/choices.ol"
import "../lib/tapestore.ol"

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Hello", "programs/hello.p", "Programs"],
    ["Squares", "programs/squares.p", "Programs"],
    ["Plot", "programs/plot.p", "Programs"],
    ["3D Monster Maze", "games/monstermaze.p", "Games", ["RUN"]],
    ["ZX Chess", "games/zxchess.p", "Games", ["3", "FAST", "RUN"]],
    ["Mazogs", "games/mazogs.p", "Games"],
    ["Flight Simulation", "games/flight.p", "Games", ["RUN"]]
]

const MEMORY_KEY = "memory"

tapeValid = isProgramFile
tapeLibrary = savedTape
tapeSnapshots = func(label) return RAM_SIZES.map(func(kb) return "{label} {kb}K" end) end

## The lines of the menu: BASIC and the tapes that are there, the programs saved from the BASIC (lib/tapestore.ol), then the setting. An entry is [label, file, group, run]: the file of a tape ("" for none), the title
## of the group it is listed under ("" for none), and the lines typed once the tape is loaded (none for a program saved to run by itself).
func menuEntries()
    var list = availableEntries(PROGRAMS).concat(savedEntries())
    list.push(["Memory: {ramKb} KB", "", SETTINGS_GROUP])
    return list
end

func entryHint(entry)
    return isSetting(entry) and "return or a touch: the next size; left and right: either way" or savedHint(entry)
end

## What the delete key does on a line of the menu.
func forgetEntry(entry)
    forgetSaved(entry)
end

## The lines to type once the program `bytes` of the entry is loaded: a saved one that does not start by itself is run.
func entryLines(entry, bytes)
    if entry[SAVED_NAME] <> nil and not startsItself(bytes) then
        return ["RUN"]
    end
    return entry[4]
end

## What the snapshot of a program is kept under: a machine cannot go back to one made with another RAM.
func snapshotName(entry)
    return "{entryKey(entry)} {ramKb}K"
end

## The next size of RAM (or the one before, for `step` -1), kept for the next time.
func changeMemory(step)
    ramKb = ramSizeAfter(ramKb, step)
    data.set(MEMORY_KEY, ramKb)
end

## The size of RAM that was chosen the last time, if there is one.
func recallMemory()
    var kept = data.get(MEMORY_KEY)
    if RAM_SIZES.has(kept) then
        ramKb = kept
    end
end
