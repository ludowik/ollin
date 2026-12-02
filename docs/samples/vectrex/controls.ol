## What the player touches: the joysticks, read through an analog comparator, and the buttons, read through the sound chip's I/O port.
##
## Written from the author's knowledge of the machine, NOT checked against a schematic or another emulator; README.md says what is
## verified. What the model assumes:
##  - a joystick axis is a potentiometer. The mux (PB1-PB2) picks one of four (0 joystick 1 X, 1 joystick 1 Y, 2 joystick 2 X, 3 joystick
##    2 Y) and a comparator tells PB5 whether that axis is higher than the DAC (port A, a signed byte): the program finds the position
##    by trying DAC values. Right and up are high; 0 is the centre.
##  - the buttons are bits of register 14 of the AY-3-8912 sound chip, a 0 meaning pressed: joystick 1 buttons 1-4 are bits 0-3,
##    joystick 2 buttons 1-4 are bits 4-7. The chip hangs on port A, which carries the register number or the data, and on PB3 (BC1)
##    and PB4 (BDIR), which say what the bus is doing: 3 latch a register number, 2 write data, 1 read data, 0 nothing (the system ROM
##    reads the buttons with PB3 alone, so PB3 is the one that reads).
##  - the rest of the chip is only a register file for now: it makes no sound.

import "via.ol"

const PSG_IO_REG = 14

global joyPot = [0, 0, 0, 0]
global buttons = 0xFF
global psgRegs = [0].repeat(16)
global psgLatch = 0
global psgBus = 0

func controlsReset()
    joyPot = [0, 0, 0, 0]
    buttons = 0xFF
    psgRegs = [0].repeat(16)
    psgLatch = 0
    psgBus = 0
    viaInA = 0
    viaInB = 0
    comparator()
end

## PB5 as the comparator sets it: 1 when the axis the mux has picked is higher than the DAC. comparatorPins is given the pins of both ports.
func comparator()
    comparatorPins(viaPinsB(), viaPinsA())
end

func comparatorPins(b, a)
    var pot = joyPot[((b >> 1) & 3) + 1]
    if pot > signed8(a) then
        viaInB = viaInB | 0x20
    else
        viaInB = viaInB & ~0x20 & 0xFF
    end
end

## What the sound chip answers to a read of register `reg`.
func psgRead(reg)
    if reg == PSG_IO_REG then
        return buttons
    end
    return psgRegs[reg + 1]
end

## The bus state PB4 (BDIR) and PB3 (BC1) ask for. It acts when it CHANGES: that is when the strobe happens on the chip.
func psgStep(b, a)
    var state = (b >> 3) & 3
    if state == psgBus then
        return a
    end
    psgBus = state
    switch state
    case 3
        psgLatch = a & 0xF
    case 2
        psgRegs[psgLatch + 1] = a
    case 1
        viaInA = psgRead(psgLatch)
        return viaPinsA()
    end
    return a
end

## What a write to a port means to the controls, given the pins of port B (b) and port A (a). The sound chip may drive port A, so it hands
## back the pins A the comparator is to see.
func controlsPins(b, a)
    comparatorPins(b, psgStep(b, a))
end

## The VIA's write hook, for a caller that has not read the pins already (the tests).
func controlsPortWritten()
    controlsPins(viaPinsB(), viaPinsA())
end

## Joystick `player` (1 or 2) moved to (x, y), each from -128 to 127, right and up being positive.
func joystick(player, x, y)
    var i = (player - 1) * 2
    joyPot[i + 1] = x
    joyPot[i + 2] = y
    comparator()
end

## Button `n` (1 to 4) of joystick `player` goes down or up.
func button(player, n, down)
    var bit = 1 << ((player - 1) * 4 + n - 1)
    if down then
        buttons = buttons & ~bit & 0xFF
    else
        buttons = buttons | bit
    end
end
