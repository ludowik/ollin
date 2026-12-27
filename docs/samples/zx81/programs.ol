## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists, and, last, the setting of the RAM that is plugged in. A tape is a .P file, put in a folder beside
## the program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types LOAD "" once the machine is at its
## prompt, and the program runs by itself when it was saved to (with a GOTO after its SAVE).
##
## The program of programs/ was typed into the emulated BASIC and saved by its own SAVE (tools/zx81_tapes.ol, which has its listing). The tapes of
## games/ are described in games/README.md; credits: docs/THIRD_PARTY.md.

import "bus.ol"
import "tape.ol"
import "../lib/choices.ol"
import "../lib/tapestore.ol"

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Ollin", "programs/ollin.p", "Demos"],
    ["3D Monster Maze", "games/monstermaze.p", "Games"],
    ["ZX Chess", "games/zxchess.p", "Games", ["3", "FAST", "RUN"]],
    ["Mazogs", "games/mazogs.p", "Games"],
    ["Flight Simulation", "games/flight.p", "Games"]
]

## The controls of the programs on a touch screen (../lib/keystick.ol): the arrows of a game are the digits alone, those of BASIC have SHIFT. The names of the keys of Flight Simulation were found by trying them.
const DIGIT_STICK = ["7", "8", "6", "5", "0", "return"]
const CONTROLS = {
    "BASIC": {typed: true, stick: ["up", "right", "down", "left", "0", "return"]},
    "3D Monster Maze": {stick: ["7", "8", "6", "5", "", ""], buttons: [["START", "c"], ["HELP", "k"], ["STOP", "a"]]},
    "ZX Chess": {typed: true, stick: DIGIT_STICK},
    "Mazogs": {stick: ["w", "d", "x", "a", "v", ""], names: ["VIEW", ""], keypad: true, buttons: [["LEFT", "l"], ["RIGHT", "r"], ["GIVE UP", "y"]]},
    "Flight Simulation": {stick: ["7", "8", "6", "5", "p", "o"], names: ["POWER+", "POWER-"],
        buttons: [["YES", "y"], ["NO", "n"], ["FLAPS", "f"], ["GEAR", "g"], ["BEACON", "b"], ["CHART", "m"], ["ILS", "v"]]}
}

func controlsOf(entry)
    return CONTROLS[entry[1]] or {stick: DIGIT_STICK}
end

const MEMORY_KEY = "memory"

tapeValid = isProgramFile
tapeLibrary = savedTape
snapshotNames = func(key) return RAM_SIZES.map(func(kb) return "{key} {kb}K" end) end

## The lines of the menu: BASIC and the tapes that are there, the programs saved from the BASIC (lib/tapestore.ol), then the setting. An entry is [label, file, group, run]: the file of a tape ("" for none), the title
## of the group it is listed under ("" for none), and the lines typed once the tape is loaded when RUN alone would not do.
func menuEntries()
    var list = availableEntries(PROGRAMS).concat(savedEntries())
    list.push([memoryLabel(), "", SETTINGS_GROUP, changeMemory])
    return list
end

func memoryLabel()
    return "Memory: {ramKb} KB"
end

func memoryHint(entry)
    return isSetting(entry) and "return or a touch: the next size; left and right: either way" or nil
end

## The lines to type once the program `bytes` of the entry is loaded: its own, or RUN when it does not start by itself.
func entryLines(entry, bytes)
    if entry[4] == nil and bytes <> nil and not startsItself(bytes) then
        return ["RUN"]
    end
    return entry[4]
end

## What the snapshot of a program is kept under: a machine cannot go back to one made with another RAM.
func snapshotName(entry)
    return "{entryKey(entry)} {ramKb}K"
end

## The next size of RAM (or the one before, for `step` -1), kept for the next time: the new label of its line.
func changeMemory(step)
    ramKb = ramSizeAfter(ramKb, step)
    data.set(MEMORY_KEY, ramKb)
    return memoryLabel()
end

## The size of RAM that was chosen the last time, if there is one.
func recallMemory()
    var kept = data.get(MEMORY_KEY)
    if RAM_SIZES.has(kept) then
        ramKb = kept
    end
end
