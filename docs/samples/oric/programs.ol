## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists. A tape is a .tap file, put in a folder beside the
## program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types CLOAD"" and, if the tape holds
## a BASIC program that does not run by itself, RUN once it is loaded (oric.ol).
##
## The tapes of programs/ were typed into the emulated BASIC and read back from its memory (tools/gen_oric_tapes.py); their listings are in README.md. The
## tapes of games/ are described in games/README.md; credits: docs/THIRD_PARTY.md.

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
    ["Stormlord", "games/stormlord.tap", "Games"]
]

## The disks are not looked for: in the browser that would fetch them all, and they are large; each is when it is started.
const DISKS = [
    ["Space 1999", "games/space1999.dsk", "Games on disk"],
    ["1337", "games/1337.dsk", "Games on disk"],
    ["Athanor", "games/athanor.dsk", "Games on disk"],
    ["Athanor 2", "games/athanor2.dsk", "Games on disk"],
    ["Blake's 7", "games/blakes7.dsk", "Games on disk"]
]

## The lines of the menu: BASIC and the tapes that are there, the disks, then the programs saved from the BASIC, the newest first. An entry is
## [label, file, group, name]: the file of a tape ("" for none), the title of the group it is listed under ("" for none), and for a saved program
## the name it is kept under.
func menuEntries()
    var list = availableEntries(PROGRAMS).concat(DISKS)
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
