## What the programs of the machines with a disk drive (Oric, CPC) do on the screen with what was saved on the disk: say so, offer to go on from it, and forget it from the menu.
## Imported with a path relative to the importing file, "../lib/diskmenu.ol".

import "diskstore.ol"
import "emushell.ol"

## Called once by setup(). The disk of a line of the menu is kept under its `entryKey`, as its snapshot is.
func followDisk()
    gameSaved = hasGameSave
    snapshotOutdated = savedSinceQuick
    diskKept = func(ok) showNotice(if ok then "saved on the disk" else "could not keep what was saved on the disk") end
    menuHints.push(func(entry) return diskHint(entryKey(entry)) end)
    menuForgets.push(func(entry)
        if diskWritten(entryKey(entry)) then
            forgetDisk(entryKey(entry))
        end
    end)
end

## Each image: a machine that an error stops just after it wrote (one that is left for the menu has kept its disk with its place, `sessionState`).
func keepDiskLeft()
    if not playing() then
        keepDisk()
    end
end
