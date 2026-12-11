## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists. A tape is a .TAP file, put in a folder beside the
## program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types LOAD "" once the machine is at its prompt, and the
## program runs by itself when it was saved to (with a LINE after its SAVE, or a BASIC loader that starts it).
##
## The tapes of games/ are other people's programs: games/README.md says where they come from.

import "../lib/choices.ol"

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Manic Miner", "games/manicminer.tap", "Games"],
    ["Jet Set Willy", "games/jetsetwilly.tap", "Games"],
    ["Bruce Lee", "games/brucelee.tap", "Games"],
    ["Cauldron", "games/cauldron.tap", "Games"],
    ["The Lords of Midnight", "games/lordsofmidnight.tap", "Games"]
]

## The lines of the menu: BASIC and the tapes that are there. An entry is [label, file, group]: the file of a tape ("" for none), and the title of the group
## it is listed under ("" for none).
func menuEntries()
    return availableEntries(PROGRAMS)
end
