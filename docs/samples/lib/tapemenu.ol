## What the programs of the machines that save (Oric, ZX81, Spectrum) do on the screen with a saved program: keep it, say so and list it, and forget it from the menu. The program gives
## `menuEntries()`, the lines of its menu (programs.ol), and sets `forgetOther` if the delete key does something on a line that is not a saved program. Imported with a path relative to the importing file, "../lib/tapemenu.ol".

import "emushell.ol"
import "tapestore.ol"

global forgetOther = nil        ## function(entry): what the delete key does on a line that is not a saved program

## A save of the machine is complete (`tapeWritten`): the program is kept, and the menu lists it from now on. A failure to keep it (a full storage) is told, not fatal.
## `title` is what the player calls it, when that is not the name it is kept under.
func programSaved(name, bytes, title = nil)
    var called = title or name
    try
        saveTape(name, bytes)
        listAgain()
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
    if forgetSaved(entries[choice]) then
        openMenu(menuEntries)
        choice = math.min(choice, #entries)
    else
        forgetOther?(entries[choice])
        listAgain()
    end
    return true
end
