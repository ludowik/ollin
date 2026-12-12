## The 6522 VIA (docs/samples/lib/via6522.ol), by its registers and with time moved forward by hand. Every expected value was worked
## out by hand from the author's knowledge of the chip, NOT from the datasheet or another emulator: README.md says what is verified.

import "via6522.ol"
import "emu_testlib.ol"

func flagSet(bit)
    return (viaRead(REG_IFR) & bit) <> 0
end

## ── T1, one-shot: the flag rises on the cycle after the counter reaches 0 ────────────────────────────────────────────────────
viaReset()
viaWrite(REG_T1CL, 10)
viaWrite(REG_T1CH, 0)
check("T1 counter after the load", viaRead(REG_T1CH) * 256 + (viaT1 & 0xFF), 10)
viaAdvance(10)
check("T1 counter at 0", viaT1, 0)
check("T1 flag not yet", flagSet(IRQ_T1), false)
viaAdvance(1)
check("T1 flag on underflow", flagSet(IRQ_T1), true)
check("T1 goes on counting from FFFF", viaT1, 0xFFFF)
viaAdvance(5)
check("T1 after five more cycles", viaT1, 0xFFFA)
viaRead(REG_T1CL)
check("reading T1 low clears its flag", flagSet(IRQ_T1), false)
viaAdvance(100000)
check("a one-shot T1 does not fire again", flagSet(IRQ_T1), false)

## writing the counter high byte again restarts it, whatever the counter was
viaWrite(REG_T1CL, 3)
viaWrite(REG_T1CH, 0)
viaAdvance(4)
check("T1 restarted", flagSet(IRQ_T1), true)
viaWrite(REG_T1CH, 0)
check("loading T1 clears the flag", flagSet(IRQ_T1), false)
viaWrite(REG_T1CL, 3)
check("writing the low byte only sets the latch, not the counter", viaT1, 3)

## the latch is read back through registers 6 and 7
viaWrite(REG_T1LL, 0x34)
viaWrite(REG_T1LH, 0x12)
check("T1 latch low", viaRead(REG_T1LL), 0x34)
check("T1 latch high", viaRead(REG_T1LH), 0x12)

## ── The chip follows the console's clock, and is brought up to it only when something is due or touched ─────────────────────────
viaReset()
viaWrite(REG_T1CL, 10)
viaWrite(REG_T1CH, 0)
check("the next event is the underflow, 11 cycles on", viaDue, 11)
totalCycles = 10
viaSync()
check("at 10 cycles T1 has not underflowed", flagSet(IRQ_T1), false)
totalCycles = 11
viaSync()
check("at 11 it has", flagSet(IRQ_T1), true)
check("the one-shot has nothing more to wait for", viaDue >= NEVER, true)

viaReset()
viaWrite(REG_T1CL, 10)
viaWrite(REG_T1CH, 0)
totalCycles = 4
viaRead(REG_IFR)
check("reading a flag register before anything is due does not move the chip", viaClock, 0)
check("reading the counter does, and gives the value at that time", viaRead(REG_T1CL), 6)
check("the chip is now at the clock", viaClock, 4)
totalCycles = 20
check("a read after the due time brings the flag up", viaRead(REG_IFR) & IRQ_T1, IRQ_T1)
totalCycles = 0

## ── T1, free-running: a period of the latch + 2 ──────────────────────────────────────────────────────────────────────────────
viaReset()
viaWrite(REG_ACR, 0x40)
viaWrite(REG_T1CL, 10)
viaWrite(REG_T1CH, 0)
viaAdvance(11)
check("free-running T1 first flag", flagSet(IRQ_T1), true)
viaRead(REG_T1CL)
viaAdvance(1)
check("T1 reloads the cycle after the underflow", viaT1, 10)
viaAdvance(10)
check("not yet the second flag", flagSet(IRQ_T1), false)
viaAdvance(1)
check("second flag 12 cycles after the first (1 to reload, 11 to underflow)", flagSet(IRQ_T1), true)
viaRead(REG_T1CL)
viaAdvance(24)
check("two periods in one go", flagSet(IRQ_T1), true)

## ── PB7 follows T1 when ACR bit 7 asks for it ────────────────────────────────────────────────────────────────────────────────
viaReset()
viaWrite(REG_ACR, 0x80)
viaWrite(REG_T1CL, 4)
viaWrite(REG_T1CH, 0)
check("PB7 low while T1 runs", viaPinsB() >> 7, 0)
viaAdvance(5)
check("PB7 high again at the timeout", viaPinsB() >> 7, 1)
viaReset()
viaWrite(REG_ACR, 0xC0)
viaWrite(REG_T1CL, 4)
viaWrite(REG_T1CH, 0)
check("PB7 low after the load (free-running)", viaPinsB() >> 7, 0)
viaAdvance(5)
check("PB7 toggles at the first underflow", viaPinsB() >> 7, 1)
viaAdvance(6)
check("and at the second", viaPinsB() >> 7, 0)
viaReset()
viaWrite(REG_DDRB, 0x80)
viaWrite(REG_ORB, 0x80)
check("without ACR bit 7 PB7 is a plain port pin", viaPinsB() >> 7, 1)

## ── T2, one-shot ─────────────────────────────────────────────────────────────────────────────────────────────────────────────
viaReset()
viaWrite(REG_T2CL, 5)
viaWrite(REG_T2CH, 0)
viaAdvance(5)
check("T2 at 0", viaT2, 0)
check("T2 flag not yet", flagSet(IRQ_T2), false)
viaAdvance(1)
check("T2 flag", flagSet(IRQ_T2), true)
check("T2 goes on from FFFF", viaT2, 0xFFFF)
viaAdvance(3)
check("T2 counter high byte read", viaRead(REG_T2CH), 0xFF)
check("T2 counter low byte read", viaRead(REG_T2CL), 0xFC)
check("reading T2 low clears the flag", flagSet(IRQ_T2), false)
viaAdvance(100000)
check("T2 does not fire again", flagSet(IRQ_T2), false)
viaWrite(REG_T2CL, 0x34)
viaWrite(REG_T2CH, 0x12)
check("T2 loads high and latch low", viaT2, 0x1234)

## ── Interrupt enable and the IRQ line ────────────────────────────────────────────────────────────────────────────────────────
viaReset()
viaWrite(REG_T1CL, 1)
viaWrite(REG_T1CH, 0)
viaAdvance(2)
check("flag set", flagSet(IRQ_T1), true)
check("IFR bit 7 follows the enabled flags: off", viaRead(REG_IFR) & 0x80, 0)
check("no IRQ while not enabled", viaIrq(), false)
viaWrite(REG_IER, 0xC0)
check("IER reads back with bit 7 set", viaRead(REG_IER), 0xC0)
check("IRQ when enabled", viaIrq(), true)
check("IFR bit 7 is set", viaRead(REG_IFR) & 0x80, 0x80)
viaWrite(REG_IFR, 0x40)
check("writing a 1 to IFR clears the flag", flagSet(IRQ_T1), false)
check("the IRQ goes with it", viaIrq(), false)
viaWrite(REG_IER, 0x40)
check("IER bit 7 clear: the 1s disable", viaRead(REG_IER), 0x80)

## ── The ports ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
viaReset()
viaWrite(REG_DDRA, 0x0F)
viaWrite(REG_ORA, 0xFF)
viaInA = 0xA0
check("port A: low nibble is the register, high nibble the pins", viaRead(REG_ORA), 0xAF)
viaInB = 0x20
check("port B reads its input pins (the comparator is PB5)", viaRead(REG_ORB), 0x20)
viaWrite(REG_DDRB, 0xFF)
viaWrite(REG_ORB, 0x55)
check("port B as output", viaRead(REG_ORB), 0x55)
check("DDRA reads back", viaRead(REG_DDRA), 0x0F)
check("DDRB reads back", viaRead(REG_DDRB), 0xFF)
viaInA = 0
viaInB = 0

## ── The shift register, shifting out under the system clock (ACR mode 110) ──────────────────────────────────────────────────
viaReset()
viaWrite(REG_ACR, 0x18)
viaWrite(REG_SR, 0xA5)                     ## 1 0 1 0 0 1 0 1
viaAdvance(2)
check("first bit out", viaCb2(), 1)
viaAdvance(2)
check("second bit", viaCb2(), 0)
viaAdvance(2)
check("third bit", viaCb2(), 1)
viaAdvance(2)
check("fourth bit", viaCb2(), 0)
viaAdvance(2)
check("fifth bit", viaCb2(), 0)
check("SR flag not before the eighth bit", flagSet(IRQ_SR), false)
viaAdvance(2)
check("sixth bit", viaCb2(), 1)
viaAdvance(2)
check("seventh bit", viaCb2(), 0)
viaAdvance(1)
check("half a bit does not shift", flagSet(IRQ_SR), false)
viaAdvance(1)
check("eighth bit", viaCb2(), 1)
check("SR flag after the eighth bit", flagSet(IRQ_SR), true)
check("the byte is rotated, so it is back where it started", viaSr, 0xA5)
viaAdvance(20)
check("it stops after eight bits", viaSr, 0xA5)
check("reading the SR gives its byte", viaRead(REG_SR), 0xA5)
check("and clears the flag", flagSet(IRQ_SR), false)
viaAdvance(16)
check("and starts it again", flagSet(IRQ_SR), true)

viaReset()
viaWrite(REG_SR, 0xFF)
viaAdvance(100)
check("with the shift register disabled nothing shifts", flagSet(IRQ_SR), false)

## ── CB2 and CA2 by PCR when the shift register is not using CB2 ────────────────────────────────────────────────────────────
viaReset()
viaWrite(REG_PCR, 0xC0)
check("CB2 low", viaCb2(), 0)
viaWrite(REG_PCR, 0xE0)
check("CB2 high", viaCb2(), 1)
viaWrite(REG_PCR, 0x0C)
check("CA2 low", viaCa2(), 0)
viaWrite(REG_PCR, 0x0E)
check("CA2 high", viaCa2(), 1)

## ── The time a byte has been shifting does not depend on how the time is cut ───────────────────────────────────────────────
## The mode is changed mid-byte (nothing shifts), time goes by, the mode comes back: the phase of the bit must be the same whether the
## time went by in one piece or one cycle at a time.
func srPhaseAfter(parts)
    viaReset()
    viaWrite(REG_ACR, 0x18)
    viaWrite(REG_SR, 0xA5)
    viaWrite(REG_ACR, 0x00)
    for p in parts do
        viaAdvance(p)
    end
    viaWrite(REG_ACR, 0x18)
    viaAdvance(15)
    return "{viaSrLeft} {flagSet(IRQ_SR)} {viaSrCycles}"
end
check("the shift register, in one piece or cycle by cycle", srPhaseAfter([1, 1, 1]), srPhaseAfter([3]))

## ── The state, for a snapshot ────────────────────────────────────────────────────────────────────────────────────────────────────
viaReset()
viaWrite(REG_DDRB, 0xFF)
viaWrite(REG_ORB, 0x5A)
viaWrite(REG_ACR, 0x40)
viaWrite(REG_T1CL, 0x34)
viaWrite(REG_T1CH, 0x12)
viaWrite(REG_IER, 0xC0)
viaAdvance(1000)
viaSync()
var saved = viaState()
check("a state of the chip is valid", viaStateValid(saved), true)
var wanted = "{viaOrb} {viaT1} {viaIfr} {viaAcr} {totalCycles}"
viaReset()
check("a reset forgets it", "{viaOrb} {viaT1} {viaIfr} {viaAcr} {totalCycles}" <> wanted, true)
viaRestore(saved)
check("putting it back restores the chip", "{viaOrb} {viaT1} {viaIfr} {viaAcr} {totalCycles}", wanted)
viaAdvance(5000)
viaSync()
var later = viaState()
viaReset()
viaRestore(saved)
viaAdvance(5000)
viaSync()
check("and the chip goes on the same way", viaState().t1, later.t1)
check("and with the same flags", viaState().ifr, later.ifr)
var bad = viaState()
bad.t1 = 0x10000
check("a timer out of its range is not valid", viaStateValid(bad), false)
bad = viaState()
bad.orb = "x"
check("a register that is not a number is not valid", viaStateValid(bad), false)
bad = viaState()
bad.t1Armed = 1
check("a flag that is not a boolean is not valid", viaStateValid(bad), false)
bad = viaState()
bad.total = bad.clock + VIA_MAX_LAG + 1
check("a console clock far ahead of the chip's is not valid (the first image would run the chip for all of it)", viaStateValid(bad), false)
bad = viaState()
bad.total = bad.clock - 1
check("nor one behind it", viaStateValid(bad), false)
bad = viaState()
bad.due = bad.clock - 1
check("nor an event due in the past", viaStateValid(bad), false)
bad = viaState()
bad.srCycles = 500
check("nor a shift register that has waited longer than a bit", viaStateValid(bad), false)
check("something that is not a map is not valid", viaStateValid([1, 2]), false)

print("via6522: ALL GREEN")
