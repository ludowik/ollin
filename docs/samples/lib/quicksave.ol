## A snapshot of a machine at any moment, kept in memory and in the store (`data`) under the name of the program, so that the next run of the same program can go
## back to it. Every emulator keeps one the same way, and says what it is made of in three functions of its session.ol:
##   sessionState()             the state: a map of numbers, booleans, texts and arrays of bytes, that nothing changes afterwards
##   sessionStateValid(state)   whether a state read from the store can be put back: a store is written by a program and can be edited by anyone
##   sessionRestore(state)      puts a valid one back
## Imported with a path relative to the importing file, "../lib/quicksave.ol".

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

## Keeps the machine as it is, in memory and in the store.
func quickSave()
    quick = sessionState()
    if quickName <> "" then
        data.set(quickKey(), quick)
    end
end

## Whether a snapshot can be gone back to: one in memory, or else a valid one in the store for this program.
func hasQuick()
    if quick == nil and quickName <> "" then
        quick = trusted(data.get(quickKey()), sessionStateValid)
    end
    return quick <> nil
end

## Goes back to the snapshot; returns whether there was one.
func quickLoad()
    if not hasQuick() then
        return false
    end
    sessionRestore(quick)
    return true
end

## Forgets the snapshot of the program called `name`, in memory and in the store.
func quickForgetOf(name)
    if name == quickName then
        quick = nil
    end
    if name <> "" then
        data.delete(quickKeyOf(name))
    end
end

func quickForget()
    quickForgetOf(quickName)
end

## A program is started: its snapshot is the one in the store under its own name (none yet is nothing). The same program again keeps the one in memory, which
## is what the store holds: reading and checking it takes longer than an image.
func quickOpen(name)
    if name <> quickName then
        quick = nil
    end
    quickName = name
end
