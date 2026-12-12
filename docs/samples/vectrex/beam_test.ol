## The beam (docs/samples/vectrex/beam.ol) driven through the VIA's registers, the way the system ROM drives it. Expected values are
## worked out by hand from the model described in beam.ol, which is the author's own: this checks the code against that model, not the
## model against a Vectrex.

import "beam.ol"
import "../lib/emu_testlib.ol"

## Moves the VIA forward and tells the beam about the cycles at once: the VIA keeps them back until something changes a pin.
func advance(n)
    viaAdvance(n)
    viaFlush()
end

## Port A is the DAC, all output; port B drives the mux and the ramp (PB0..PB2, PB7), with T1 driving PB7.
func powerOn()
    viaReset()
    beamReset()
    viaTickHook = beamRun
    viaWriteHook = func() beamMuxPins(viaPinsB(), viaPinsA()) end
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
var length = 0
for ln in beamLines do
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

## ── The ghosts: what the phosphor still shows ───────────────────────────────────────────────────────────────────────────────────
check("a ghost as old as nothing is as bright as its lines", ghostFactor(0), 1)
check("one half-life old, half", ghostFactor(GHOST_HALF_LIFE), 0.5)
check("two, a quarter", ghostFactor(2 * GHOST_HALF_LIFE), 0.25)

beamReset()
beamLines = [[0, 0, 1, 1, 100, 0, 1, 1]]
beamTime = 1000
ghostsKeep()
check("the first picture is kept", #beamGhosts, 1)
check("with the time it was kept at", beamGhosts[1][1], 1000)
check("and its lines", #beamGhosts[1][2], 1)
beamLines.push([0, 0, 2, 2, 100, 1500, 1, 1])
beamTime = 1000 + GHOST_SPACING - 1
ghostsKeep()
check("a picture too soon after the last is not kept", #beamGhosts, 1)
check("and the ghost is a copy: the line added since is not in it", #beamGhosts[1][2], 1)
beamTime = 1000 + GHOST_SPACING
ghostsKeep()
check("one that is far enough is", #beamGhosts, 2)
beamTime = 1000 + GHOST_SPAN + 1
ghostsKeep()
check("a ghost older than the span is dropped, the new picture kept", #beamGhosts, 2)
check("it is the oldest that goes", beamGhosts[1][1], 1000 + GHOST_SPACING)
beamTime = 1000 + 10 * GHOST_SPAN
ghostsKeep()
check("after a long time only the present picture is left", #beamGhosts, 1)
beamReset()
check("a reset forgets them", #beamGhosts, 0)

## ── A dot: the beam on and standing still (the ramp off), as the system ROM's Dot routines hold it ───────────────────────────────
func dotAfter(cycles)
    powerOn()
    hold(0, 0)
    hold(1, 0)
    hold(2, 100)
    viaWrite(REG_SR, 0xFF)                      ## CB2 unblanked
    advance(2)
    beamLines = []
    beamX = 500
    beamY = -300
    advance(cycles)
    return beamLines
end
var dot = dotAfter(34)
check("a beam held on for 34 cycles with the ramp off draws one dot", #dot, 1)
check("a dot has no length in X", dot[1][1] == dot[1][3], true)
check("nor in Y", dot[1][2] == dot[1][4], true)
check("it is where the beam stood in X", dot[1][1], 500)
check("and in Y", dot[1][2], -300)
check("and has the brightness", dot[1][5], 100)
check("the lead-in of a line (the beam on a few cycles before the ramp starts) is not a dot", #dotAfter(DOT_MIN_TICKS - 1), 0)
check("a beam that is blanked draws no dot", (func()
    powerOn()
    hold(2, 100)
    advance(2)
    beamLines = []
    advance(34)
    return #beamLines
end)(), 0)

print("vectrex beam: ALL GREEN")
