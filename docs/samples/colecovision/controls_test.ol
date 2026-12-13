## The controllers of the ColecoVision (colecovision/controls.ol), as the console's two ports read them.

import "machine.ol"
import "../lib/emu_testlib.ol"

controlsReset()
check("nothing held: every bit reads 1 on the joystick half", controllerRead(0), 0xFF)
padDirs[1] = 1
check("up is bit 0 and reads 0", controllerRead(0), 0xFE)
padDirs[1] = 2
check("right is bit 1", controllerRead(0), 0xFD)
padDirs[1] = 4
check("down is bit 2", controllerRead(0), 0xFB)
padDirs[1] = 8
check("left is bit 3", controllerRead(0), 0xF7)
padDirs[1] = 3
check("up and right together (north-east)", controllerRead(0), 0xFC)
padFire[1] = true
check("the left fire button is bit 6", controllerRead(0), 0xBC)
check("the other controller is not touched", controllerRead(1), 0xFF)
padFire[1] = false
padDirs[1] = 0

## The keypad half: the code of a key is the complement of its index in the BIOS's decoding table.
controlsStrobe(0x80)
check("the keypad half with no key: all ones in the code, the arm button up", controllerRead(0), 0xFF)
padKey[1] = "1"
check("1 is code 0x0D (index 2)", controllerRead(0) & 15, 0x0D)
padKey[1] = "6"
check("6 is index 1: code 0x0E", controllerRead(0) & 15, 0x0E)
padKey[1] = "0"
check("0 is index 5: code 0x0A", controllerRead(0) & 15, 0x0A)
padKey[1] = "#"
check("# is index 9: code 0x06", controllerRead(0) & 15, 0x06)
padKey[1] = "*"
check("* is index 6: code 0x09", controllerRead(0) & 15, 0x09)
padKey[1] = nil
padArm[1] = true
check("the right fire button is bit 6 of this half", controllerRead(0), 0xBF)
check("and the unused bits read 1", controllerRead(0) & 0xB0, 0xB0)
controlsStrobe(0xC0)
check("a write to 0xC0 goes back to the joystick half", controllerRead(0), 0xFF)

## Every key of the keypad decodes, through the BIOS's own table, to itself.
const DEC_KBD_TBL = [nil, "6", "1", "3", "9", "0", "*", nil, "2", "#", "7", nil, "5", "4", "8", nil]
controlsStrobe(0x80)
for key, index in KEYPAD_INDEX do
    padKey[2] = key
    padArm[2] = false
    var raw = controllerRead(1)
    check("key {key}: the BIOS finds it again in its table", DEC_KBD_TBL[((~raw) & 15) + 1], key)
end

## The ports, through the machine's decoding.
controlsReset()
padDirs[1] = 1
padDirs[2] = 4
check("controller 1 is read at 0xFC", ioInColeco(0xFC), 0xFE)
check("controller 2 at 0xFF", ioInColeco(0xFF), 0xFB)
check("any port of the top three bits E0 is a controller: bit 1 picks it", ioInColeco(0xE0), 0xFE)
ioOutColeco(0x80, 0)
padKey[1] = "5"
check("a write to 0x80 selects the keypad half", ioInColeco(0xFC) & 15, (~12) & 15)
ioOutColeco(0xC0, 0)
check("a write to 0xC0 the joystick", ioInColeco(0xFC), 0xFE)
check("a port that nothing answers reads 0xFF", ioInColeco(0x10), 0xFF)

print("colecovision controls: ALL GREEN")
