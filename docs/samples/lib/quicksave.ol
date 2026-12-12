## A snapshot of a machine at any moment, kept in memory and in the store (`data`) under the name of the program, so that the next run of the same program can go
## back to it: what the emulators (Spectrum, Oric, ZX81, Vectrex) have in common. A machine writes what it is made of (the state) and puts it back; this file keeps it and
## decides whether what a read of the store gives back can be trusted (a store is written by a program and can be edited by anyone). Imported with a path relative
## to the importing file, "../lib/quicksave.ol".

import "keep.ol"

global quick = nil              ## the state in memory, or nil
global quickName = ""           ## the program the snapshot belongs to; none, and nothing is stored

## The key of the store that keeps the snapshot of the program called `name`.
func quickKeyOf(name)
    return "snapshot " + name
end

func quickKey()
    return quickKeyOf(quickName)
end

## Whether a snapshot can be gone back to: one in memory, or else a valid one in the store for this program (`valid` is the function that says what is valid).
func quickHas(valid)
    if quick == nil and quickName <> "" then
        quick = trusted(data.get(quickKey()), valid)
    end
    return quick <> nil
end

## Keeps `state`, in memory and in the store.
func quickKeep(state)
    quick = state
    if quickName <> "" then
        data.set(quickKey(), state)
    end
end

## Forgets the snapshot, in memory and in the store.
func quickForget()
    quick = nil
    if quickName <> "" then
        data.delete(quickKey())
    end
end

## A program is started: its snapshot is the one in the store under its own name (none yet is nothing).
func quickOpen(name)
    quick = nil
    quickName = name
end

## ── What a valid state looks like ────────────────────────────────────────────────────────────────────────────────────────────────

## A list of `size` bytes.
func isBytes(list, size)
    return isArrayOf(list, size, size, func(b) return isWhole(b, 0, 255) end)
end

## A list of `size` whole numbers in `low` to `high`.
func isWholes(list, size, low, high)
    return isArrayOf(list, size, size, func(v) return isWhole(v, low, high) end)
end

## A list of `size` booleans.
func isBools(list, size)
    return isArrayOf(list, size, size, isBool)
end

## Whether `t` is a map whose fields named by `bools` are booleans, `wholes` (name to [low, high]) whole numbers in their range and `numbers` numbers in theirs.
func isShaped(t, bools, wholes, numbers)
    if typeof(t) <> "map" then
        return false
    end
    for name in bools do
        if not isBool(t[name]) then
            return false
        end
    end
    return inRanges(t, wholes, numbers)
end
