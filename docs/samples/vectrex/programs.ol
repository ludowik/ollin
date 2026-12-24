## The cartridges the console can start: the built-in game first (with no cartridge in the slot the system ROM runs Mine Storm), then every
## file of the list below that exists. To add one, put its .bin file in games/ beside the program (in the browser, a resource of the project) and
## add a line to the list: a cartridge of up to 32 KB, no banking. The name of a file that is not there leaves the menu without that line.

import "bus.ol"

const CARTRIDGES = [
    ["Mine Storm", ""],
    ["Vexpawn", "games/vexpawn.bin"],
    ["Berzerk", "games/berzerk.bin"],
    ["Scramble", "games/scramble.bin"],
    ["Star Trek: The Motion Picture", "games/startrek.bin"],
    ["Web Wars", "games/webwars.bin"],
    ["Fortress of Narzod", "games/narzod.bin"]
]

## The lines of the menu: the built-in game and the cartridges that are there. An entry is [label, file].
func menuEntries()
    return availableEntries(CARTRIDGES)
end

## Puts `entry` in the slot; the next machineReset starts it. A refused file (too big) throws.
func insertCartridge(entry)
    var bytes = []
    if entry[2] <> "" then
        bytes = file.read(entry[2])
    end
    loadCartridge(bytes)
end
