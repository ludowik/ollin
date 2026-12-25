## The programs the console can start: the demo of programs/, which is ours (ollin.asm, assembled by tools/asm_z80.py), and the cartridges of library.ol (the No-Intro set, written by
## tools/fetch_colecovision.py), files of games/. A cartridge is read when it is chosen (the page fetches it then: the names are in the library, not written out in the code). games/README.md describes them; credits: docs/THIRD_PARTY.md.

import "library.ol"
import "../lib/choices.ol"

const DEMO = ["Ollin", "programs/ollin.col", "Demos"]

## The lines of the menu: [label, file, group], the group being the title it is listed under.
func menuEntries()
    return [DEMO].concat(LIBRARY)
end
