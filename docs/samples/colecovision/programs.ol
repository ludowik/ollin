## The programs the console can start: the cartridges of library.ol (the No-Intro set, written by tools/fetch_colecovision.py), Zaxxon first. A cartridge is a file of
## games/, read when it is chosen (the page fetches it then: the names are in the library, not written out in the code). games/README.md describes them; credits: docs/THIRD_PARTY.md.

import "library.ol"
import "../lib/choices.ol"

## The lines of the menu: [label, file, group], the group being the title it is listed under.
func menuEntries()
    return LIBRARY
end
