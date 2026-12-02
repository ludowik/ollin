## The beam (docs/samples/vectrex/beam.ol) driven through the VIA's registers, the way the system ROM drives it. Expected values are
## worked out by hand from the model described in beam.ol, which is the author's own: this checks the code against that model, not the
## model against a Vectrex.

import "beam.ol"

## Moves the VIA forward and tells the beam about the cycles at once: the VIA keeps them back until something changes a pin.
func advance(n)
    viaAdvance(n)
    viaFlush()
end

func check(name, got, want)
    assert(got == want, "{name}: got {got}, expected {want}")
end

## Port A is the DAC, all output; port B drives the mux and the ramp (PB0..PB2, PB7), with T1 driving PB7.
func powerOn()
    viaReset()
    beamReset()
    viaTickHook = beamRun
    viaWriteHook = beamMux
    viaWrite(REG_DDRA, 0xFF)
    viaWrite(REG_DDRB, 0xFF)
    viaWrite(REG_ACR, 0x98)     ## PB7 from T1, shift register out under the system clock
    viaWrite(REG_PCR, 0xCE)     ## CA2 high (not zeroing), CB2 low (blanked)
    viaWrite(REG_ORB, 0x81)     ## mux off, ramp off
    viaWrite(REG_SR, 0x00)      ## the shift register puts a 0 on CB2: blanked
    advance(16)
    beamLines = []
end

## Puts `value` through the mux into the hold `select` names (0 Y, 1 zero offset, 2 brightness).
func hold(select, value)
    viaWrite(REG_ORA, value & 0xFF)
    viaWrite(REG_ORB, 0x80 | (select << 1))     ## PB0 low: enabled
    viaWrite(REG_ORB, 0x81)                     ## and disabled again: the hold keeps the value
end

## ── The mux ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
powerOn()
hold(0, 30)
hold(1, 0xFB)                                   ## -5
hold(2, 0x40)
check("Y hold", beamYHold, 30)
check("zero offset is signed", beamZero, -5)
check("brightness", beamBright, 0x40)
viaWrite(REG_ORA, 99)
check("a disabled mux does not follow the DAC", beamYHold, 30)

viaWrite(REG_ORB, 0x80)                         ## enabled, selecting Y: it follows the DAC as it changes
viaWrite(REG_ORA, 7)
check("an enabled mux follows the DAC", beamYHold, 7)

## ── A line: X velocity 3, Y velocity 4, for 11 cycles (T1 = 10: it underflows on the eleventh) ────────────────────────────────
powerOn()
hold(0, 4)
hold(1, 0)
hold(2, 100)
viaWrite(REG_ORA, 3)                            ## X velocity: the DAC itself
viaWrite(REG_SR, 0xFF)                          ## CB2 unblanked
advance(2)
check("CB2 high after the first bit", viaCb2(), 1)
viaWrite(REG_T1CL, 10)
viaWrite(REG_T1CH, 0)                           ## the ramp starts
check("the ramp is on", viaPinsB() >> 7, 0)
beamLines = []
beamX = 0
beamY = 0
advance(11)
check("the ramp is off at the timeout", viaPinsB() >> 7, 1)
check("the beam moved 11 cycles in X", beamX, 33)
check("and in Y", beamY, 44)
var drew = 0
var length = 0
for ln in beamLines do
    drew += 1
    length += ln[3] - ln[1]
end
check("the lines drawn add up to the beam's path", length, 33)
check("at brightness 100", beamLines[1][5], 100)

## ── Blanked or dark: the beam moves, and leaves nothing ──────────────────────────────────────────────────────────────────────
powerOn()
hold(0, 4)
hold(2, 100)
viaWrite(REG_ORA, 3)
viaWrite(REG_T1CL, 10)
viaWrite(REG_T1CH, 0)
advance(11)
check("blanked: the beam moved", beamX, 33)
check("blanked: and drew nothing", #beamLines, 0)

powerOn()
hold(0, 4)
hold(2, 0)
viaWrite(REG_ORA, 3)
viaWrite(REG_SR, 0xFF)
advance(2)
viaWrite(REG_T1CL, 10)
viaWrite(REG_T1CH, 0)
advance(11)
check("brightness 0: the beam moved", beamX, 33)
check("brightness 0: and drew nothing", #beamLines, 0)

## ── The zero offset is subtracted, and CA2 centres the beam ─────────────────────────────────────────────────────────────────
powerOn()
hold(1, 2)
hold(0, 6)
viaWrite(REG_ORA, 5)
viaWrite(REG_T1CL, 3)
viaWrite(REG_T1CH, 0)
advance(4)
check("X velocity 5 - offset 2, for 4 cycles", beamX, 12)
check("Y velocity 6 - offset 2, for 4 cycles", beamY, 16)
viaWrite(REG_PCR, 0xCC)                         ## CA2 low: zero
advance(1)
check("CA2 low centres X", beamX, 0)
check("CA2 low centres Y", beamY, 0)

## ── The shift register draws a dashed line: the beam is unblanked only while its bits are 1 ──────────────────────────────────
powerOn()
hold(0, 0)
hold(2, 100)
viaWrite(REG_ORA, 1)
viaWrite(REG_SR, 0xAA)                          ## 1 0 1 0 1 0 1 0, two cycles a bit
viaWrite(REG_T1CL, 14)
viaWrite(REG_T1CH, 0)                           ## the ramp runs 15 cycles
advance(15)
check("the beam ran the 15 cycles", beamX, 15)
var drawn = 0
for ln in beamLines do
    drawn += ln[3] - ln[1]
end
check("CB2 is high on cycles 3-4, 7-8, 11-12 and 15 of the ramp (bit 7 goes out at the end of cycle 2)", drawn, 7)

## ── What is forgotten ────────────────────────────────────────────────────────────────────────────────────────────────────────
beamLines = [[0, 0, 1, 1, 50, 10], [0, 0, 2, 2, 50, 90]]
beamTime = 100
beamForget(50)
check("a line that ended before the window goes", #beamLines, 1)
check("and the recent one stays", beamLines[1][3], 2)

print("vectrex beam: ALL GREEN")
