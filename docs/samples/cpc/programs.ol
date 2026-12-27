## The programs the machine can start: the BASIC, with an empty disk to save on, then disks (.dsk). To add one, add a line to the list: [label, file, group, the file to run (nil: the
## one the disk seems to want, `startCommand` of disk.ol)]. games/README.md describes the files of games/; the disk of programs/ is ours (ollin.asm, made into a disk by tools/cpc_disk.py); credits: docs/THIRD_PARTY.md.

import "../lib/choices.ol"
import "keys.ol"

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Ollin", "programs/ollin.dsk", "Demos"],
    ["Batman Forever", "games/batman_forever.dsk", "Demos"],
    ["Pinball Dreams", "games/pinball_dreams.dsk", "Games"],
    ["Cheman", "games/cheman.dsk", "Games"],
    ["Cheril of the Bosque", "games/cheril_of_the_bosque.dsk", "Games"],
    ["Cuauhtemoc", "games/cuauhtemoc.dsk", "Games"],
    ["Dawn of Kernel", "games/dawn_of_kernel.dsk", "Games"],
    ["Golden Tail", "games/golden_tail.dsk", "Games"],
    ["Magica", "games/magica.dsk", "Games"],
    ["Operation Alexandra", "games/operation_alexandra.dsk", "Games"],
    ["Phantomas 2.0", "games/phantomas.dsk", "Games", "PH20EN"],
    ["Profanation 2", "games/profanation2.dsk", "Games"],
    ["Return of Traxtor", "games/return_of_traxtor.dsk", "Games"],
    ["Sir Ababol 2", "games/sir_ababol2.dsk", "Games"],
    ["Space Pest Control", "games/space_pest_control.dsk", "Games"],
    ["Teodoro No Sabe Volar", "games/teodoro.dsk", "Games"],
    ["Uwol 2", "games/uwol2.dsk", "Games"]
]

## The controls of the programs on a touch screen (../lib/keystick.ol), found by trying every key in the emulator. The games that ask for the joystick or the keyboard before they start take 1, the joystick.
const FIRE_STICK = ["joyup", "joyright", "joydown", "joyleft", "fire", ""]
const FIRE = ["FIRE", ""]
const ESC_KEY = ["ESC", "escape"]
const SPACE_KEY = ["SPACE", "space"]
const JOYSTICK_GAME = {stick: FIRE_STICK, names: FIRE, buttons: [SPACE_KEY, ESC_KEY], keypad: true}
const CONTROLS = {
    "BASIC": {typed: true, buttons: [ESC_KEY]},
    "Pinball Dreams": {stick: ["z", "m", "space", "z", "m", "z"], names: ["RIGHT", "LEFT"], buttons: [SPACE_KEY], keypad: true},
    "Cheman": {stick: ["w", "d", "s", "a", "n", "return"], names: ["JUMP", "ENTER"], buttons: [ESC_KEY]},
    "Cheril of the Bosque": {stick: ["up", "right", "down", "left", "space", ""], names: FIRE},
    "Cuauhtemoc": {stick: FIRE_STICK, names: FIRE, buttons: [["ENTER", "return"], ESC_KEY]},
    "Dawn of Kernel": {stick: JOYSTICK, names: ["FIRE", "FIRE 2"], buttons: [SPACE_KEY, ESC_KEY], keypad: true},
    "Return of Traxtor": {stick: JOYSTICK, names: ["FIRE", "FIRE 2"], buttons: [SPACE_KEY, ESC_KEY], keypad: true},
    "Sir Ababol 2": {stick: ["w", "d", "s", "a", "m", "n"], names: ["JUMP", "SWORD"], buttons: [["ENTER", "return"], ESC_KEY], keypad: true}
}

func controlsOf(entry)
    return CONTROLS[entry[1]] or JOYSTICK_GAME
end

func menuEntries()
    return PROGRAMS
end
