## What the player touches: two controllers, each with an eight-way joystick, two fire buttons and a keypad of twelve keys, read through two ports.
##
## What the model assumes (the BIOS listing of the coding guide, whose CONT_SCAN and DECODER routines read them, and the ColecoVision FAQ):
##  - a controller gives its data in two halves, which the console chooses by a write to a port: a write to 0xC0 puts the controllers on the joystick half, a
##    write to 0x80 on the keypad half. The first half has the joystick in bits 0-3 (up, right, down, left) and the left fire button in bit 6; the second the
##    keypad in bits 0-3 and the right fire button in bit 6. A bit reads 0 when it is pressed; the others (7, 5, 4: the spinner and the unused line) read 1.
##  - controller 1 is read at ports 0xE0-0xFF with bit 1 of the address clear (the BIOS reads 0xFC), controller 2 with it set (0xFF).
##  - the keypad gives a 4-bit code for each key, the complement of the index of the BIOS's decoding table (DEC_KBD_TBL) at which the key stands: KEYPAD_INDEX says
##    it. With no key down the code is all ones.

const KEYPAD_INDEX = {"6": 1, "1": 2, "3": 3, "9": 4, "0": 5, "*": 6, "2": 8, "#": 9, "7": 10, "5": 12, "4": 13, "8": 14}

global padDirs = [0, 0]             ## the joystick of each controller, bits 0-3: up, right, down, left (1 = held)
global padFire = [false, false]     ## the left fire button
global padArm = [false, false]      ## the right fire button
global padKey = [nil, nil]          ## the keypad key held, "0" to "9", "*" or "#"; nil for none
global padMode = 0                  ## 0: the joystick half is read, 1: the keypad half

func controlsReset()
    padDirs = [0, 0]
    padFire = [false, false]
    padArm = [false, false]
    padKey = [nil, nil]
    padMode = 0
end

## What the console writes to its strobe ports: 0xC0 and 0x80.
func controlsStrobe(port)
    if (port & 0x40) <> 0 then
        padMode = 0
    else
        padMode = 1
    end
end

## The byte of controller `n` (0 or 1) as the console reads it: a pressed key reads 0.
func controllerRead(n)
    if padMode == 0 then
        var pressed = padDirs[n + 1]
        if padFire[n + 1] then
            pressed = pressed | 0x40
        end
        return (~pressed) & 0xFF
    end
    var code = 15
    var key = padKey[n + 1]
    if key <> nil then
        code = (~KEYPAD_INDEX[key]) & 15
    end
    var arm = 0x40
    if padArm[n + 1] then
        arm = 0
    end
    return 0xB0 | arm | code
end
