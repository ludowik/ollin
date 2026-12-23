## A snapshot of a machine at any moment, kept in memory and in the store (`data`) under the name of the program, so that the next run of the same program can go
## back to it: what the emulators have in common. A machine writes what it is made of (the state) and puts it back; this file keeps it and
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

## A program is started: its snapshot is the one in the store under its own name (none yet is nothing). The same program again keeps the one in memory, which
## is what the store holds: reading and checking it takes longer than an image.
func quickOpen(name)
    if name <> quickName then
        quick = nil
    end
    quickName = name
end
