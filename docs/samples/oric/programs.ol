## The programs the machine can start: the BASIC prompt first, then the tapes (.tap) and the disks (.dsk) of the list below, files in a folder beside the
## program (in the browser, resources of the project); to add one, add a line to the list. Starting a tape types CLOAD"" and, if the tape holds
## a BASIC program that does not run by itself, RUN once it is loaded (session.ol). Whether a file exists is not looked at: in the browser that fetches it, and
## the disks are large.
##
## The program of programs/ was typed into the emulated BASIC and read back from its memory (tools/gen_tapes.py and tools/oric_tapes.ol, which has its listing). The
## files of games/ are described in games/README.md; credits: docs/THIRD_PARTY.md.

import "saves.ol"
import "../lib/choices.ol"
import "../lib/keymatrix.ol"

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Ollin", "programs/ollin.tap", "Demos"],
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

## The keys that the stick of the touch screen holds, for the games that are not played with the arrows, space and return (games/README.md). Manic Miner takes up for left and down for right.
const STICKS = {
    "L'Aigle d'Or": ["up", "right", "down", "left", "space", "s"],
    "Manic Miner": ["", "right", "", "left", "space", "return"],
    "Attack of the PETSCII Robots": ["up", "right", "down", "left", "space", "z"],
    "Space 1999": ["q", "x", "a", "", "space", "escape"],
    "1337": ["up", "right", "down", "left", "a", "space"],
    "Blake's 7": ["up", "right", "down", "left", "space", "escape"]
}

func stickOf(entry)
    return STICKS[entry[1]] or ARROW_STICK
end

## The lines of the menu: the list above, then the programs saved from the BASIC (lib/tapestore.ol). An entry is [label, file, group]: the file of a tape ("" for none), and the
## title of the group it is listed under ("" for none).
func menuEntries()
    return PROGRAMS.concat(savedEntries())
end

## What the delete key does on that line of the menu, nil for nothing.
func entryHint(entry)
    return savedHint(entry) or diskHint(entry[2])
end
