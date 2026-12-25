## The cartridges the console can start: the built-in game first (with no cartridge in the slot the system ROM runs Mine Storm), then every
## file of the list below that exists. To add one, put its .bin file in games/ beside the program (in the browser, a resource of the project) and
## add a line to the list: a cartridge of up to 32 KB, no banking. The name of a file that is not there leaves the menu without that line.
## The cartridge of programs/ is ours: ollin.asm, assembled by tools/asm6809.py.

import "../lib/choices.ol"

const CARTRIDGES = [
    ["Mine Storm", "", ""],
    ["Ollin", "programs/ollin.bin", "Demos"],
    ["Vexpawn", "games/vexpawn.bin", "Games"],
    ["Berzerk", "games/berzerk.bin", "Games"],
    ["Scramble", "games/scramble.bin", "Games"],
    ["Star Trek: The Motion Picture", "games/startrek.bin", "Games"],
    ["Web Wars", "games/webwars.bin", "Games"],
    ["Fortress of Narzod", "games/narzod.bin", "Games"]
]

## The lines of the menu: the built-in game and the cartridges that are there. An entry is [label, file, group], the title it is listed under.
func menuEntries()
    return availableEntries(CARTRIDGES)
end

## The bytes of the cartridge of an entry; none for the built-in game.
func entryBytes(entry)
    return entryFile(entry) or []
end
