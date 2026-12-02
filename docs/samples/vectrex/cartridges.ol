## The cartridges the console can start: the built-in game first (with no cartridge in the slot the system ROM runs Mine Storm), then every
## file of the list below that exists. To add one, put its .bin file beside the program (in the browser, a resource of the project) and
## add a line to the list: a cartridge of up to 32 KB, no banking. The name of a file that is not there leaves the menu without that line.

import "bus.ol"

const CARTRIDGES = [
    ["Mine Storm", ""],
    ["Vexpawn", "game.bin"]
]

## The lines of the menu: the entries whose file is there, or that need none.
func cartridgeMenu()
    var list = []
    for c in CARTRIDGES do
        if c[2] == "" or file.exists(c[2]) then
            list.push(c)
        end
    end
    return list
end

## Puts `entry` in the slot; the next machineReset starts it. A refused file (too big) throws.
func insertCartridge(entry)
    var bytes = []
    if entry[2] <> "" then
        bytes = file.read(entry[2])
    end
    loadCartridge(bytes)
end
