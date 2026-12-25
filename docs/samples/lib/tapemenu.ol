## What the programs of the machines that save (Oric, ZX81, Spectrum) do on the screen with a saved program: keep it, say so and list it, and forget it from the menu. The program gives
## `menuEntries()`, the lines of its menu (programs.ol), and `forgetEntry(entry)`, what the delete key does on one. Imported with a path relative to the importing file, "../lib/tapemenu.ol".

import "emushell.ol"
import "tapestore.ol"

## A save of the machine is complete (`tapeWritten`): the program is kept, and the menu lists it from now on. A failure to keep it (a full storage) is told, not fatal.
func programSaved(name, bytes)
    var called = name.split(NEWLINE)[1]
    try
        saveTape(name, bytes)
        replaceEntries(menuEntries())
        showNotice("saved {called}")
    catch e
        showNotice("could not save {called}")
    end
end

## The delete key on the menu forgets what the line has kept; whether `key` was that.
func forgetKey(key)
    if not choosing() or (key <> "delete" and key <> "backspace") then
        return false
    end
    forgetEntry(entries[choice])
    entries = menuEntries()
    choice = math.min(choice, #entries)
    return true
end
