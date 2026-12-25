## The programs that were saved from the BASIC of a machine (the Oric's CSAVE, the SAVE of the ZX81 and of the Spectrum), kept where the program keeps its data: the browser's storage, or
## a file beside the script. A program is a file of the machine's own format, kept as the hexadecimal text of its bytes under the key "tape." and its name, and the
## list of names, oldest first, under "tapes". A new save of a name replaces the old one, and the oldest are forgotten past MAX_SAVED. The machine says what one of its files is
## (`tapeValid`), and its programs.ol puts `savedEntries()` in the menu; tapemenu.ol is the part of the screen. Imported with a path relative to the importing file, "../lib/tapestore.ol".

import "choices.ol"
import "quicksave.ol"

const INDEX_KEY = "tapes"
const TAPE_KEY = "tape."
const MAX_SAVED = 24
const MAX_SAVED_IN_MENU = 5         ## the menu has room for a few: the others are still there for a LOAD of their name

global tapeValid = nil          ## function(bytes) -> bool: whether they are a file of the machine
global tapeSnapshots = func(label) return [label] end       ## the names the snapshots of the program are kept under

## The value of each hexadecimal digit, capital or small, and the two digits of each byte.
const HEX_VALUE = {}
for i = 0, 15 do
    HEX_VALUE["{i:X}"] = i
    HEX_VALUE["{i:x}"] = i
end
const HEX_PAIR = []
for b = 0, 255 do
    HEX_PAIR.push("{b:02X}")
end

func bytesToHex(bytes)
    var parts = []
    for b in bytes do
        parts.push(HEX_PAIR[b + 1])
    end
    return parts.join("")
end

## The bytes a text of hexadecimal digits holds, or nil when it is not one.
func hexToBytes(text)
    if typeof(text) <> "string" or text.len() % 2 <> 0 then
        return nil
    end
    var bytes = []
    var high = nil
    for c in text do
        var v = HEX_VALUE[c]
        if v == nil then
            return nil
        end
        if high == nil then
            high = v
        else
            bytes.push(high * 16 + v)
            high = nil
        end
    end
    return bytes
end

## The names of the programs that were saved, oldest first.
func savedNames()
    var names = data.get(INDEX_KEY)
    if typeof(names) <> "array" then
        return []
    end
    return names.filter(func(name) return typeof(name) == "string" end)
end

## The name of the line of the menu for the saved program `name`, which is also the name its snapshot is kept under.
func savedLabel(name)
    return "{name} (saved)"
end

## Forgets the snapshots of the machine that ran the program `name`: a program saved again under the name would otherwise start from the memory of the old one, and the store would
## fill with snapshots of programs that are gone.
func dropTapeSnapshots(name)
    for snapshot in tapeSnapshots(savedLabel(name)) do
        quickForgetOf(snapshot)
    end
end

func dropTape(name)
    data.delete(TAPE_KEY + name)
    dropTapeSnapshots(name)
end

func otherNames(name)
    return savedNames().filter(func(n) return n <> name end)
end

func forgetTape(name)
    dropTape(name)
    var kept = otherNames(name)
    if #kept == 0 then
        data.delete(INDEX_KEY)
    else
        data.set(INDEX_KEY, kept)
    end
end

## Keeps a program under its name, as the newest. What the name held is replaced and not deleted first: each change writes the whole store again.
func saveTape(name, bytes)
    var names = otherNames(name)
    names.push(name)
    while #names > MAX_SAVED do
        dropTape(names.dequeue())
    end
    data.set(TAPE_KEY + name, bytesToHex(bytes))
    dropTapeSnapshots(name)
    data.set(INDEX_KEY, names)
end

## The bytes of the program saved under that name, or nil when there is none or what was kept is not a file of the machine.
func savedTape(name)
    var bytes = hexToBytes(data.get(TAPE_KEY + name))
    if bytes == nil or not tapeValid(bytes) then
        return nil
    end
    return bytes
end

## ── In the menu ────────────────────────────────────────────────────────────────────────────────

const SAVED_NAME = 5            ## where an entry of the menu holds the name its program was saved under

## The lines of the saved programs, the newest first: [label, "", group, nil, name]. `shown`, if there is one, says which names have a line.
func savedEntries(shown = nil)
    var names = savedNames()
    if shown <> nil then
        names = names.filter(shown)
    end
    var list = []
    for i = #names, math.max(1, #names - MAX_SAVED_IN_MENU + 1), -1 do
        list.push([savedLabel(names[i]), "", "Saved", nil, names[i]])
    end
    return list
end

## The bytes that the entry of the menu puts in the drive, nil for none.
func entryBytes(entry)
    var name = entry[SAVED_NAME]
    if name == nil then
        return entryFile(entry)
    end
    var tape = savedTape(name)
    if tape == nil then
        throw "the program {name} cannot be read"
    end
    return tape
end

## What the delete key does on that line of the menu, nil for nothing.
func savedHint(entry)
    return entry[SAVED_NAME] <> nil and "delete forgets the saved program" or nil
end

## Forgets the saved program of that line; whether it was one.
func forgetSaved(entry)
    if entry[SAVED_NAME] == nil then
        return false
    end
    forgetTape(entry[SAVED_NAME])
    return true
end
