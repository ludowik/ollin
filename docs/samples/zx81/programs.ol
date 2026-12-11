## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists. A tape is a .P file, put in a folder beside
## the program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types LOAD "" once the machine is at its
## prompt, and the program runs by itself when it was saved to (with a GOTO after its SAVE).
##
## The programs of programs/ were typed into the emulated BASIC and saved by its own SAVE (tools/zx81_tapes.ol); their listings are in README.md. The tapes of
## games/ are other people's programs: games/README.md says where they come from.

import "../lib/choices.ol"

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

## The lines of the menu: BASIC and the tapes that are there. An entry is [label, file, group, run]: the file of a tape ("" for none), the title of the
## group it is listed under ("" for none), and the lines typed once the tape is loaded (none for a program saved to run by itself).
func menuEntries()
    return availableEntries(PROGRAMS)
end
