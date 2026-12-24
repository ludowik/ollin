## What the programs of the machine have saved, on tape or on disk.
##
## The programs saved from the BASIC (CSAVE), kept where the program keeps its data: the browser's storage, or a file beside the script. A program is a
## .tap file, as the tape routines of the ROM write it, kept as the hexadecimal text of its bytes under the key "tape." and its name, and the
## list of names, oldest first, under "tapes". A new save of a name replaces the old one, and the oldest are forgotten past MAX_SAVED.

import "tape.ol"
import "../lib/keep.ol"
import "../lib/quicksave.ol"

const INDEX_KEY = "tapes"
const TAPE_KEY = "tape."
const DISK_KEY = "disk."
const MAX_SAVED = 24
const HEX_DIGITS = "0123456789ABCDEF"

## The value of each hexadecimal digit, capital or small.
const HEX_VALUE = {}
for i = 0, 15 do
    HEX_VALUE[HEX_DIGITS.substr(i + 1, 1)] = i
    HEX_VALUE[HEX_DIGITS.substr(i + 1, 1).lower()] = i
end

## The two digits of each byte.
const HEX_PAIR = []
for b = 0, 255 do
    HEX_PAIR.push(HEX_DIGITS.substr((b >> 4) + 1, 1) + HEX_DIGITS.substr((b & 15) + 1, 1))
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
    var found = []
    if typeof(names) == "array" then
        for name in names do
            if typeof(name) == "string" then
                found.push(name)
            end
        end
    end
    return found
end

## The name of the line of the menu for the saved program `name`, which is also the name its snapshot is kept under.
func savedLabel(name)
    return "{name} (saved)"
end

## Throws away what is kept for the program saved under `name`: the program, and the snapshot of the machine that ran it (a program saved again under the
## name would otherwise start from the memory of the old one, and the store would fill with snapshots of programs that are gone).
func dropTape(name)
    data.delete(TAPE_KEY + name)
    data.delete(quickKeyOf(savedLabel(name)))
end

func forgetTape(name)
    dropTape(name)
    var kept = []
    for n in savedNames() do
        if n <> name then
            kept.push(n)
        end
    end
    if #kept == 0 then
        data.delete(INDEX_KEY)
    else
        data.set(INDEX_KEY, kept)
    end
end

## Keeps a program under its name, as the newest.
func saveTape(name, bytes)
    forgetTape(name)
    var names = savedNames()
    names.push(name)
    while #names > MAX_SAVED do
        dropTape(names.dequeue())
    end
    data.set(TAPE_KEY + name, bytesToHex(bytes))
    data.set(INDEX_KEY, names)
end

## The bytes of the program saved under that name, or nil when there is none or what was kept is not a tape.
func savedTape(name)
    var bytes = hexToBytes(data.get(TAPE_KEY + name))
    if bytes == nil or tapeInfo(bytes) == nil then
        return nil
    end
    return bytes
end

## ── What was written on a disk ───────────────────────────────────────────────────────────────────────────────────────────────

## Only the sectors that are not as in the file are kept, under "disk." and the name of the file: how many times they were (`count`), and [place, hexadecimal text] for each.
func saveDisk(name, written)
    var sectors = []
    for s in written.sectors do
        sectors.push([s[1], bytesToHex(s[2])])
    end
    data.set(DISK_KEY + name, {count: written.count, sectors: sectors})
end

## What was kept of the disk `name`, as `powerOn` takes it (session.ol), or nil when there is none or it is not to be trusted.
func savedDisk(name)
    var kept = data.get(DISK_KEY + name)
    if typeof(kept) <> "map" or not isWhole(kept.count, 1, 1 << 40) or typeof(kept.sectors) <> "array" then
        return nil
    end
    var sectors = []
    for s in kept.sectors do
        if typeof(s) <> "array" or not isWhole(s[1], 1, 1 << 40) then
            return nil
        end
        var bytes = hexToBytes(s[2])
        if bytes == nil then
            return nil
        end
        sectors.push([s[1], bytes])
    end
    return {count: kept.count, sectors: sectors}
end

func diskWritten(name)
    return data.has(DISK_KEY + name)
end

func forgetDisk(name)
    data.delete(DISK_KEY + name)
end
