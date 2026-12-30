## The programs the console can start: the demo of programs/, which is ours (ollin.asm, assembled by tools/asm_sm83.py), the cartridges of library.ol (a choice of the No-Intro set, written
## by tools/fetch_gameboy.py), files of games/, and, last, the setting that turns the boot ROM on and off. A cartridge is read when it is chosen (the page fetches it then: the names are in the library, not written out in the code).
## games/README.md describes them; credits: docs/THIRD_PARTY.md.

import "library.ol"
import "../lib/choices.ol"
import "../lib/keep.ol"

const DEMO = ["Ollin", "programs/ollin.gb", "Demos"]
const BOOT_SETTING_KEY = "boot picture"

## Whether the console starts on its boot ROM: on unless the player turned it off.
func bootWanted()
    return data.get(BOOT_SETTING_KEY) <> false
end

func bootSettingLabel()
    return "Boot picture: " + (if bootWanted() then "on" else "off")
end

## The lines of the menu: [label, file, group], the group being the title it is listed under; the setting is the last, with no file.
func menuEntries()
    var list = [DEMO].concat(LIBRARY)
    list.push([bootSettingLabel(), "", SETTINGS_GROUP, toggleBootSetting])
    return list
end

## Turns the setting over, whatever the `step`, and returns the new label of its line.
func toggleBootSetting(step)
    data.set(BOOT_SETTING_KEY, not bootWanted())
    return bootSettingLabel()
end
