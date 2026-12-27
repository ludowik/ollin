## The programs the machine can start: the BASIC prompt first, then the tapes (.tap) and the disks (.dsk) of the list below, files in a folder beside the
## program (in the browser, resources of the project); to add one, add a line to the list. Starting a tape types CLOAD"" and, if the tape holds
## a BASIC program that does not run by itself, RUN once it is loaded (session.ol). Whether a file exists is not looked at: in the browser that fetches it, and
## the disks are large.
##
## The program of programs/ was typed into the emulated BASIC and read back from its memory (tools/gen_tapes.py and tools/oric_tapes.ol, which has its listing). The
## files of games/ are described in games/README.md; credits: docs/THIRD_PARTY.md.

import "keys.ol"
import "saves.ol"
import "../lib/choices.ol"
import "../lib/keymatrix.ol"

const PROGRAMS = [
    ["BASIC", "", ""],
    ["Ollin", "programs/ollin.tap", "Demos"],
    ["L'Aigle d'Or", "games/aigle_dor.tap", "Games"],
    ["Manic Miner", "games/manic_miner.tap", "Games"],
    ["3D Fongus", "games/3d_fongus.tap", "Games"],
    ["Le Diamant de l'Ile Maudite", "games/diamant_ile_maudite.tap", "Games"],
    ["Attack of the PETSCII Robots", "games/petscii_robots.tap", "Games"],
    ["Boulder Dash", "games/boulder_dash.tap", "Games"],
    ["Impossible Mission", "games/impossible_mission.tap", "Games"],
    ["Oricium", "games/oricium.tap", "Games"],
    ["Rush Hour 4K", "games/rush_hour_4k.tap", "Games"],
    ["Stormlord", "games/stormlord.tap", "Games"],
    ["Space 1999", "games/space1999.dsk", "Games"],
    ["1337", "games/1337.dsk", "Games"],
    ["Athanor", "games/athanor.dsk", "Games"],
    ["Athanor 2", "games/athanor2.dsk", "Games"],
    ["Blake's 7", "games/blakes7.dsk", "Games"]
]

## The controls of the programs on a touch screen (../lib/keystick.ol), found in their own instructions or by trying every key in the emulator. The names are the game's words: L'Aigle d'Or and Space 1999 speak French.
const CONTROLS = {
    "BASIC": {typed: true, buttons: [["BREAK", ["ctrl", "c"]], ["ESC", "escape"], ["CAPS", toggleCaps]]},
    "L'Aigle d'Or": {stick: ["up", "right", "down", "left", "s", "d"], names: ["SAUT", "HAUT"], keypad: true,
        buttons: [["PRENDRE", "p"], ["OUVRIR", "o"], ["LIRE", "l"], ["BOIRE", "b"], ["GRIMPER", "g"], ["BAISSE", "a"], ["INVENT", "i"], ["STOP", "space"]]},
    "Manic Miner": {names: ["JUMP", "ENTER"]},
    "3D Fongus": {stick: ["up", "right", "down", "left", "space", ""]},
    "Le Diamant de l'Ile Maudite": {typed: true, stick: false, buttons: [["ESC", "escape"], ["ENTER", "return"]]},
    "Attack of the PETSCII Robots": {stick: ["up", "right", "down", "left", "space", "z"], names: ["SPACE", "SEARCH"],
        buttons: [["FIRE ^", "w"], ["FIRE v", "s"], ["FIRE <", "a"], ["FIRE >", "d"], ["MOVE", "m"], ["[", "["], ["]", "]"], ["ESC", "escape"]]},
    "Boulder Dash": {stick: ["up", "right", "down", "left", "space", ""], names: ["DIG", ""], buttons: [["GIVE UP", "shift"]]},
    "Impossible Mission": {stick: ["up", "right", "down", "left", "space", ""], names: ["JUMP", ""]},
    "Oricium": {stick: ["up", "right", "down", "left", "space", ""], names: ["FIRE", ""], buttons: [["PLAY", "p"], ["GO ON", "c"], ["BEGINNER", "b"], ["Q", "q"]]},
    "Rush Hour 4K": {stick: ["up", "right", "down", "left", "return", ""], keypad: true,
        buttons: [["BEGINNER", "b"], ["ADVANCED", "a"], ["EXPERT", "e"], ["HELP", "i"], ["CODE", "p"], ["ESC", "escape"]]},
    "Stormlord": {stick: ["up", "right", "down", "left", "space", ""], names: ["FIRE", ""], buttons: [["ESC", "escape"]]},
    "Space 1999": {stick: ["m", "x", "b", "z", "ctrl", "escape"], names: ["ACTION", "POSER"], buttons: [["OBJET <", "-"], ["OBJET >", "="], ["PERSO", "t"], ["ESC", "escape"]]},
    "1337": {stick: ["x", "m", "s", "n", "a", "space"], names: ["FIRE", "SPACE"], keypad: true, buttons: [["ENTER", "return"], ["ESC", "escape"], ["MISSILE", "t"], ["SEARCH", "r"]]},
    "Athanor": {typed: true, stick: false, buttons: [["SPACE", "space"], ["ENTER", "return"]]},
    "Athanor 2": {typed: true, stick: false, buttons: [["SPACE", "space"], ["ENTER", "return"]]},
    "Blake's 7": {names: ["CLICK", "SKIP"], stick: ["up", "right", "down", "left", "space", "escape"], keypad: true}
}

func controlsOf(entry)
    return CONTROLS[entry[1]] or {}
end

## The lines of the menu: the list above, then the programs saved from the BASIC (lib/tapestore.ol). An entry is [label, file, group]: the file of a tape ("" for none), and the
## title of the group it is listed under ("" for none).
func menuEntries()
    return PROGRAMS.concat(savedEntries())
end
