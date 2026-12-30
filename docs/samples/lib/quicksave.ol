## Two snapshots of a machine, kept in memory and in the store (`data`) under the name of the program, so that the next run of the same program can go back to them: the one the
## player asked for (`quick`), and the one taken without being asked (`quickLeft`), which is where the program was left. Every emulator keeps them the same way, and says what they
## are made of in three functions of its session.ol:
##   sessionState()             the state: a map of numbers, booleans, texts and arrays of bytes, that nothing changes afterwards
##   sessionStateValid(state)   whether a state read from the store can be put back: a store is written by a program and can be edited by anyone
##   sessionRestore(state)      puts a valid one back
## Imported with a path relative to the importing file, "../lib/quicksave.ol".

import "keep.ol"

global quick = nil              ## the state the player kept, in memory, or nil
global quickLeft = nil          ## the one of where the program was left. When there is one it is always the later: a snapshot the player takes removes it
global quickName = ""           ## the program the snapshots belong to; none, and nothing is stored

## The key of the store that keeps the snapshot of the program called `name`.
func quickKeyOf(name)
    return "snapshot " + name
end

func quickKey()
    return quickKeyOf(quickName)
end

func leftKeyOf(name)
    return "left " + name
end

const DATES_KEY = "snapshot dates"

func quickStore(key, state)
    if quickName <> "" then
        data.set(key, state)
        var dates = quickDates()
        dates[quickName] = time()
        data.set(DATES_KEY, dates)
    end
end

## When a snapshot of each program was last stored (time()), by the name of the program: the states themselves are too long to read for that.
func quickDates()
    var dates = data.get(DATES_KEY)
    return if typeof(dates) == "map" then dates else {}
end

global snapshotNames = func(key) return [key] end       ## the names that the snapshots of an entry of the menu are kept under, from its `entryKey`: several for a machine that comes in several sizes

## When a snapshot of the entry was last stored, 0 for never.
func lastSnapshot(dates, key)
    var known = snapshotNames(key).filter(func(name) return isNumber(dates[name], 0, 1 << 60) end)
    return known.reduce(func(last, name) return math.max(last, dates[name]) end, 0)
end

## A state of the store, nil when there is none or when it cannot be put back.
func quickRead(key)
    if quickName == "" then
        return nil
    end
    return trusted(data.get(key), sessionStateValid)
end

## Keeps the machine as it is, in memory and in the store.
func quickSave()
    quick = sessionState()
    quickStore(quickKey(), quick)
    leftForget()
end

## Keeps where the program is, beside the snapshot of the player.
func leftSave()
    quickLeft = sessionState()
    quickStore(leftKeyOf(quickName), quickLeft)
end

func leftForget()
    quickLeft = nil
    if quickName <> "" then
        data.delete(leftKeyOf(quickName))
    end
end

## Whether the player's snapshot can be gone back to: one in memory, or else a valid one in the store for this program.
func hasQuick()
    if quick == nil then
        quick = quickRead(quickKey())
    end
    return quick <> nil
end

## The same for where the program was left.
func hasLeft()
    if quickLeft == nil then
        quickLeft = quickRead(leftKeyOf(quickName))
    end
    return quickLeft <> nil
end

## The later of the two, nil for none.
func latestState()
    if hasLeft() then
        return quickLeft
    end
    return if hasQuick() then quick else nil
end

## Goes back to the player's snapshot; returns whether there was one.
func quickLoad()
    if not hasQuick() then
        return false
    end
    sessionRestore(quick)
    return true
end

## Forgets the snapshots of the program called `name`, in memory and in the store.
func quickForgetOf(name)
    if name == quickName then
        quick = nil
        quickLeft = nil
    end
    if name <> "" then
        data.delete(quickKeyOf(name))
        data.delete(leftKeyOf(name))
        var dates = quickDates()
        if dates.has(name) then
            dates[name] = nil
            if #dates == 0 then
                data.delete(DATES_KEY)
            else
                data.set(DATES_KEY, dates)
            end
        end
    end
end

func quickForget()
    quickForgetOf(quickName)
end

## A program is started: its snapshots are the ones in the store under its own name (none yet is nothing). The same program again keeps the ones in memory, which
## are what the store holds: reading and checking one takes longer than an image.
func quickOpen(name)
    if name <> quickName then
        quick = nil
        quickLeft = nil
    end
    quickName = name
end
