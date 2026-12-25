## What the programs of the machine have saved, on tape or on disk.

import "tape.ol"
import "../lib/keep.ol"
import "../lib/quicksave.ol"
import "../lib/tapestore.ol"

const DISK_KEY = "disk."

tapeValid = func(bytes) return tapeInfo(bytes) <> nil end
tapeLibrary = savedTape

## What was written on a disk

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

## The snapshot goes too: it would bring back a game that had its saves, and hide the next ones (`savedSinceQuick`, session.ol).
func forgetDisk(name)
    data.delete(DISK_KEY + name)
    quickForgetOf(name)
end
