## The joysticks and the buttons (docs/samples/vectrex/controls.ol), driven through the VIA's registers the way a program drives them.
## Expected values are worked out by hand from the model in controls.ol, which is the author's own.

import "controls.ol"

func check(name, got, want)
    assert(got == want, "{name}: got {got}, expected {want}")
end

func powerOn()
    viaReset()
    controlsReset()
    viaWriteHook = controlsPortWritten
    viaWrite(REG_DDRB, 0x9F)        ## PB5 and PB6 are inputs, as the system ROM sets them
    viaWrite(REG_DDRA, 0xFF)
    viaWrite(REG_ORB, 0x81)
end

## The sound chip through the VIA: the register number on port A, then PB4 (BDIR) and PB3 (BC1): both latch, BDIR alone writes, BC1 alone reads.
func psgWrite(reg, data)
    viaWrite(REG_DDRA, 0xFF)
    viaWrite(REG_ORA, reg)
    viaWrite(REG_ORB, 0x99)
    viaWrite(REG_ORB, 0x81)
    viaWrite(REG_ORA, data)
    viaWrite(REG_ORB, 0x91)
    viaWrite(REG_ORB, 0x81)
end

func psgReadReg(reg)
    viaWrite(REG_DDRA, 0xFF)
    viaWrite(REG_ORA, reg)
    viaWrite(REG_ORB, 0x99)
    viaWrite(REG_ORB, 0x81)
    viaWrite(REG_DDRA, 0x00)
    viaWrite(REG_ORB, 0x89)
    var v = viaRead(REG_ORA)
    viaWrite(REG_ORB, 0x81)
    return v
end

## Reads one axis the way the system ROM does: a DAC value on port A, a channel on the mux, and PB5 says whether the stick is higher.
func higher(channel, dac)
    viaWrite(REG_DDRA, 0xFF)
    viaWrite(REG_ORA, dac & 0xFF)
    viaWrite(REG_ORB, 0x81 | (channel << 1))
    return (viaRead(REG_ORB) & 0x20) <> 0
end

## ── The joystick axes ────────────────────────────────────────────────────────────────────────────────────────────────────────
powerOn()
joystick(1, 64, -30)
check("X of joystick 1 is above 10", higher(0, 10), true)
check("and not above 100", higher(0, 100), false)
check("not above 64 itself", higher(0, 64), false)
check("Y of joystick 1 (-30) is above -50", higher(1, -50), true)
check("and not above -10", higher(1, -10), false)
check("joystick 2 is still at the centre: X above -1", higher(2, -1), true)
check("and not above 0", higher(2, 0), false)
joystick(2, -100, 100)
check("X of joystick 2 (-100) is not above -50", higher(2, -50), false)
check("Y of joystick 2 (100) is above 50", higher(3, 50), true)
joystick(1, 127, 127)
check("the full right is above 126", higher(0, 126), true)
check("a change of the stick is seen without any write", higher(0, 126), true)

## the comparator follows the stick while the program does nothing else
powerOn()
viaWrite(REG_ORA, 20)
viaWrite(REG_ORB, 0x81)
check("centre, DAC 20: not above", (viaRead(REG_ORB) & 0x20) <> 0, false)
joystick(1, 50, 0)
check("the stick moves: now above", (viaRead(REG_ORB) & 0x20) <> 0, true)

## ── The buttons: register 14 of the sound chip, a 0 for pressed ─────────────────────────────────────────────────────────────
powerOn()
check("no button: all ones", psgReadReg(14), 0xFF)
button(1, 1, true)
check("joystick 1 button 1 is bit 0", psgReadReg(14), 0xFE)
button(1, 4, true)
check("button 4 is bit 3", psgReadReg(14), 0xF6)
button(1, 1, false)
check("released", psgReadReg(14), 0xF7)
button(2, 3, true)
check("joystick 2 button 3 is bit 6", psgReadReg(14), 0xB7)
button(1, 4, false)
button(2, 3, false)
check("all released", psgReadReg(14), 0xFF)

## ── The sound chip's registers ───────────────────────────────────────────────────────────────────────────────────────────────
powerOn()
psgWrite(3, 0x55)
psgWrite(7, 0x3F)
check("a register reads back what was written", psgReadReg(3), 0x55)
check("and the next one", psgReadReg(7), 0x3F)
check("a register not written reads 0", psgReadReg(4), 0)
psgWrite(3, 0xAA)
check("a register can be rewritten", psgReadReg(3), 0xAA)
check("without disturbing another", psgReadReg(7), 0x3F)

## the bus acts when its state CHANGES: writing the port again while latched does not write the data twice
powerOn()
psgWrite(2, 0x11)
viaWrite(REG_ORA, 9)
viaWrite(REG_ORB, 0x91)
viaWrite(REG_ORB, 0x91)
check("the data is taken at the strobe", psgRegs[3], 9)
viaWrite(REG_ORA, 77)
check("and not again while the strobe stays on", psgRegs[3], 9)

print("vectrex controls: ALL GREEN")
