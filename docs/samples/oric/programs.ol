## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists. A tape is a .tap file, put beside the
## program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types CLOAD"" and, if the tape holds
## a BASIC program that does not run by itself, RUN once it is loaded (oric.ol).
##
## The tapes of this folder were typed into the emulated BASIC and read back from its memory (tools/gen_oric_tapes.py); their listings are in README.md.

const PROGRAMS = [
    ["BASIC", ""],
    ["Colours", "colours.tap"],
    ["Circles", "circles.tap"],
    ["Music", "music.tap"]
]

## The lines of the menu: the entries whose file is there, or that need none.
func programMenu()
    var list = []
    for p in PROGRAMS do
        if p[2] == "" or file.exists(p[2]) then
            list.push(p)
        end
    end
    return list
end
