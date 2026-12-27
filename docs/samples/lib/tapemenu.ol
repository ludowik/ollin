## What the programs of the machines that save (Oric, ZX81, Spectrum) do on the screen with a saved program: keep it, say so and list it, and forget it from the menu. Imported with a path relative to
## the importing file, "../lib/tapemenu.ol".

import "emushell.ol"
import "tapestore.ol"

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

menuHints.push(savedHint)
menuForgets.push(forgetSaved)
