## The disk of a machine and what its programs write on it (Oric, CPC): the image in the drive, the sectors that are not as in its file any more, and their keeping where the program keeps its data. The
## controller changes `diskBytes` and tells `sectorWritten`; the session puts a disk in with `insertDisk` and calls `keepDiskSoon` once an image. Imported with a path relative to the importing file,
## "../lib/diskstore.ol".

import "bytes.ol"
import "keep.ol"
import "quicksave.ol"

const DISK_KEY = "disk."

global diskBytes = nil          ## the image in the drive, nil for none
global diskFrom = 1             ## where its first sector may be: nothing kept goes back before it
global diskChanges = {}         ## place of a sector in the image -> its size, for every sector that is not as in the file
global diskChanged = nil        ## when the last one was written (totalCycles), nil once it is kept
global diskCount = 0            ## how many times what the disk holds was kept: a snapshot tells by it whether the program has saved since
global diskName = ""            ## the name it is kept under, "" for a disk that is not kept
global diskKept = nil           ## function(ok), called when what the program wrote has been kept, or could not be

## ── In the store ──────────────────────────────────────────────────────────────────────────────

## Only the sectors that are not as in the file are kept, under "disk." and the name of the file: how many times they were (`count`), and [place, hexadecimal text] for each.
func saveDisk(name, written)
    var sectors = []
    for s in written.sectors do
        sectors.push([s[1], bytesToHex(s[2])])
    end
    data.set(DISK_KEY + name, {count: written.count, sectors: sectors})
end

## What was kept of the disk `name`, {count, sectors: [[place, bytes]]}, or nil when there is none or it is not to be trusted.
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

## What the delete key does on the line of the menu whose disk is kept under `name`, nil for nothing.
func diskHint(name)
    return if diskWritten(name) then "delete forgets what was saved on this disk" else nil
end

## The snapshot goes too: it would bring back a game that had its saves, and hide the next ones (`savedSinceQuick`).
func forgetDisk(name)
    data.delete(DISK_KEY + name)
    quickForgetOf(name)
end

## ── In the drive ──────────────────────────────────────────────────────────────────────────────

## Puts the disk `bytes` in, whose sectors begin at `from`, with what was kept of it under `name`.
func insertDisk(bytes, from, name)
    diskBytes = bytes
    diskFrom = from
    diskChanges = {}
    diskChanged = nil
    diskCount = 0
    diskName = name
    var written = savedDisk(name)
    if written <> nil then
        applySectors(written.sectors)
        diskCount = written.count
    end
end

func ejectDisk()
    diskBytes = nil
    diskChanged = nil
end

func sectorWritten(at, size)
    diskChanges[at] = size
    diskChanged = totalCycles
end

## The sectors that are not as in the file: [place, bytes] each.
func changedSectors()
    var list = []
    for at, size in diskChanges do
        list.push([at, blockOf(diskBytes, at, size)])
    end
    return list
end

## Puts back in the image what `changedSectors` gave.
func applySectors(list)
    for s in list do
        if s[1] >= diskFrom and s[1] + #s[2] - 1 <= #diskBytes then
            diskBytes.overwrite(s[1], s[2])
            diskChanges[s[1]] = #s[2]
        end
    end
end

## Keeps what the disk holds that is not in its file, if something was written since the last time.
func keepDisk()
    if diskBytes == nil or diskChanged == nil then
        return
    end
    diskChanged = nil
    diskCount += 1
    if diskName == "" then
        return
    end
    var ok = true
    try
        saveDisk(diskName, {count: diskCount, sectors: changedSectors()})
    catch e
        ok = false
    end
    diskKept?(ok)
end

## The same once the program is done with what it was writing: `quiet` cycles without a write.
func keepDiskSoon(quiet)
    if diskChanged <> nil and totalCycles - diskChanged > quiet then
        keepDisk()
    end
end

## Whether the program that is on now has ever saved on its disk.
func hasGameSave()
    return diskBytes <> nil and diskCount > 0
end

## Whether the program has saved on its disk since its last snapshot, whose state has the `diskCount` of its time.
func savedSinceQuick()
    var last = latestState()
    return diskBytes <> nil and last <> nil and last.diskCount < diskCount
end
