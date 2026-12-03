## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists. A tape is a .tap file, put beside the
## program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types CLOAD"" and, if the tape holds
## a BASIC program that does not run by itself, RUN once it is loaded (oric.ol).
##
## The tapes of this folder were typed into the emulated BASIC and read back from its memory (tools/gen_oric_tapes.py); their listings are in README.md.

import "saves.ol"
import "../lib/choices.ol"

const MAX_SAVED_IN_MENU = 5         ## the menu has room for a few: the others are still there for a CLOAD of their name

const PROGRAMS = [
    ["BASIC", ""],
    ["Colours", "colours.tap"],
    ["Circles", "circles.tap"],
    ["Music", "music.tap"],
    ["L'Aigle d'Or", "aigle_dor.tap"]
]

## The lines of the menu: BASIC and the tapes that are there, then the programs saved from the BASIC, the newest first. An entry is
## [label, file, name]: the file of a tape ("" for none), or the name a saved program is kept under.
func menuEntries()
    var list = availableEntries(PROGRAMS)
    var names = savedNames()
    var shown = 0
    for i = #names, 1, -1 do
        if shown < MAX_SAVED_IN_MENU then
            list.push(["{names[i]} (saved)", "", names[i]])
            shown += 1
        end
    end
    return list
end
