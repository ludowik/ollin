## The programs the machine can start: the BASIC prompt first, then the tapes (.tap) and the disks (.dsk) of the list below, files in a folder beside the
## program (in the browser, resources of the project); to add one, add a line to the list. Starting a tape types CLOAD"" and, if the tape holds
## a BASIC program that does not run by itself, RUN once it is loaded (session.ol). Whether a file exists is not looked at: in the browser that fetches it, and
## the disks are large.
##
## The tapes of programs/ were typed into the emulated BASIC and read back from its memory (tools/gen_oric_tapes.py); their listings are there (tools/oric_tapes.ol). The
## files of games/ are described in games/README.md; credits: docs/THIRD_PARTY.md.

import "saves.ol"
import "../lib/choices.ol"

const MAX_SAVED_IN_MENU = 5         ## the menu has room for a few: the others are still there for a CLOAD of their name

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Colours", "programs/colours.tap", "Demos"],
    ["Circles", "programs/circles.tap", "Demos"],
    ["Music", "programs/music.tap", "Demos"],
    ["L'Aigle d'Or", "games/aigle_dor.tap", "Games"],
    ["Manic Miner", "games/manic_miner.tap", "Games"],
    ["3D Fongus", "games/3d_fongus.tap", "Games"],
    ["Le Diamant de l'Ile Maudite", "games/diamant_ile_maudite.tap", "Games"],
    ["Attack of the PETSCII Robots", "games/petscii_robots.tap", "Games"],
    ["Boulder Dash", "games/boulder_dash.tap", "Games"],
    ["Impossible Mission", "games/impossible_mission.tap", "Games"],
    ["Oricium", "games/oricium.tap", "Games"],
    ["Rush Hour 4K", "games/rush_hour_4k.tap", "Games"],
    ["Stormlord", "games/stormlord.tap", "Games"],
    ["Space 1999", "games/space1999.dsk", "Games"],
    ["1337", "games/1337.dsk", "Games"],
    ["Athanor", "games/athanor.dsk", "Games"],
    ["Athanor 2", "games/athanor2.dsk", "Games"],
    ["Blake's 7", "games/blakes7.dsk", "Games"]
]

## The lines of the menu: the list above, then the programs saved from the BASIC, the newest first. An entry is
## [label, file, group, name]: the file of a tape ("" for none), the title of the group it is listed under ("" for none), and for a saved program
## the name it is kept under.
func menuEntries()
    var list = PROGRAMS.copy()
    var names = savedNames()
    var shown = 0
    for i = #names, 1, -1 do
        if shown < MAX_SAVED_IN_MENU then
            list.push([savedLabel(names[i]), "", "Saved", names[i]])
            shown += 1
        end
    end
    return list
end

## The bytes the entry of the menu puts in the drive, nil for none.
func entryBytes(entry)
    if entry[4] <> nil then
        var tape = savedTape(entry[4])
        if tape == nil then
            throw "the program {entry[4]} cannot be read"
        end
        return tape
    end
    return entry[2] <> "" and file.read(entry[2]) or nil
end

## What the delete key does on that line of the menu, nil for nothing.
func entryHint(entry)
    if entry[4] <> nil then
        return "delete forgets the saved program"
    end
    return diskWritten(entry[2]) and "delete forgets what the game has saved" or nil
end

func forgetEntry(entry)
    if entry[4] <> nil then
        forgetTape(entry[4])
    else
        forgetDisk(entry[2])
    end
end
