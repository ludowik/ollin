## The programs the console can start: the cartridges of library.ol (a choice of the No-Intro set, written by tools/fetch_gameboy.py), and, last, the setting that turns the
## boot picture on and off. A cartridge is a file of games/, read when it is chosen (the page fetches it then: the names are in the library, not written out in the code).
## games/README.md describes them; credits: docs/THIRD_PARTY.md.

import "library.ol"
import "../lib/choices.ol"
import "../lib/keep.ol"

const BOOT_SETTING_KEY = "boot picture"
const SETTINGS_GROUP = "Settings"

## Whether the boot picture is shown at power-on: on unless the player turned it off.
func bootWanted()
    return data.get(BOOT_SETTING_KEY) <> false
end

func bootSettingLabel()
    return "Boot picture: " + (bootWanted() and "on" or "off")
end

## The lines of the menu: [label, file, group], the group being the title it is listed under; the setting is the last, with no file.
func menuEntries()
    var list = LIBRARY.copy()
    list.push([bootSettingLabel(), "", SETTINGS_GROUP])
    return list
end

## Whether the entry is the setting and not a cartridge.
func isSetting(entry)
    return entry[3] == SETTINGS_GROUP
end

## Turns the setting over and returns the new label of its line.
func toggleBootSetting()
    data.set(BOOT_SETTING_KEY, not bootWanted())
    return bootSettingLabel()
end

## What a cartridge's snapshot and RAM are kept under: its file. Two lines can carry the same label, never the same file.
func snapshotName(entry)
    return entry[2]
end
