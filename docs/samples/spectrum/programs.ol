## The programs the machine can start: the BASIC prompt first, then every tape of the list below that exists. A tape is a .TAP file, put in a folder beside the
## program (in the browser, a resource of the project); to add one, add a line to the list. Starting a tape types LOAD "" once the machine is at its prompt, and the
## program runs by itself when it was saved to (with a LINE after its SAVE, or a BASIC loader that starts it).
##
## The program of programs/ was typed into the emulated BASIC and saved by its own SAVE (tools/spectrum_tapes.ol, which has its listing, and tools/gen_tapes.py). The tapes of
## games/ are described in games/README.md; credits: docs/THIRD_PARTY.md.

import "tape.ol"
import "../lib/choices.ol"
import "../lib/tapestore.ol"

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Ollin", "programs/ollin.tap", "Demos"],
    ["Manic Miner", "games/manicminer.tap", "Games"],
    ["Jet Set Willy", "games/jetsetwilly.tap", "Games"],
    ["Bruce Lee", "games/brucelee.tap", "Games"],
    ["Cauldron", "games/cauldron.tap", "Games"],
    ["The Lords of Midnight", "games/lordsofmidnight.tap", "Games"]
]

tapeValid = func(bytes) return #tapeInfo(bytes) > 0 end
tapeLibrary = savedTape

## The lines of the menu: BASIC and the tapes that are there, then the programs saved from the BASIC (lib/tapestore.ol; the arrays and the bytes that were saved have no line, a
## LOAD of their name finds them). An entry is [label, file, group]: the file of a tape ("" for none), and the title of the group
## it is listed under ("" for none).
func menuEntries()
    return availableEntries(PROGRAMS).concat(savedEntries(isProgramKey))
end

func isSnapshotFile(name)
    return name.lower().endsWith(".sna")
end

## What the delete key does on a line of the menu.
func forgetEntry(entry)
    forgetSaved(entry)
end

## What the file of an entry holds, as the tape and the snapshot `powerOn` takes: a .sna file is a snapshot, any other a tape; nil for what it is not.
func entryMedia(entry)
    var bytes = entryBytes(entry)
    if isSnapshotFile(entry[2]) then
        return nil, bytes
    end
    return bytes, nil
end
