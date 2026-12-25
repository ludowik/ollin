## Whether a finger has touched the screen: the programs of the emulators show their touch controls from then on. Its own file so that the shell and the files of the
## controls (which a test imports alone) all name the same global. Imported with a path relative to the importing file, "../lib/touchscreen.ol".

global touchSeen = false

global actedAt = {}             ## name -> when it last acted (elapsedTime)

## Whether the key or button `name` has not yet acted in this frame, and from now on it has. A touch on a single finger comes as a touch and as a click both,
## in the same frame: a key that toggles (SHIFT, CAPS, SYM, the button that puts the keys away) would be undone by the second, so it acts only for the first.
func firstThisFrame(name)
    if actedAt[name] == elapsedTime then
        return false
    end
    actedAt[name] = elapsedTime
    return true
end
