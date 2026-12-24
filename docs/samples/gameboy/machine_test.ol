## The Game Boy as a whole (gameboy/machine.ol): the timers to the T-state, the transfer into sprite memory, the joypad, the serial port, and small programs that run on the
## processor with the video chip's interrupts, from a frame to a snapshot. The chips are read through the bus, at times set by hand.

import "machine.ol"
import "../lib/emu_testlib.ol"

## A blank cartridge of 32 KB with `code` put at `at`.
func blankRom()
    return [0].repeat(0x8000)
end

func put(r, at, bytes)
    for i = 1, #bytes do
        r[at + i] = bytes[i]
    end
end

## The cartridge of the program: the interrupt handler of the vertical blank counts in FF80, and the main loop waits for it with HALT.
func counterRom()
    var r = blankRom()
    put(r, 0x40, [0x21, 0x80, 0xFF, 0x34, 0xD9])            ## LD HL,FF80; INC (HL); RETI
    put(r, 0x100, [0xC3, 0x50, 0x01])                       ## JP 0150
    put(r, 0x150, [0x3E, 0x01, 0xE0, 0xFF, 0xFB, 0x76, 0x18, 0xFD])    ## LD A,1; LDH (FF),A; EI; HALT; JR HALT
    return r
end

func at(t)
    clockT = t
    cpuT = 0
end

func fresh()
    machineReset(blankRom())
    at(0)
    write8(0xFF04, 0)
    regIF = 0
end

## ── Power on ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
check("a frame is 154 lines of 456 dots", FRAME_T, 70224)
check("the processor starts at 0100", regPC, 0x100)
check("with the stack at FFFE", regSP, 0xFFFE)
check("DIV reads from its counter", read8(0xFF04), 0)
check("IF reads with its top bits up", read8(0xFF0F), 0xE0)
check("IE is clear", read8(0xFFFF), 0)
check("a register nobody drives reads 0xFF", read8(0xFF03), 0xFF)
check("the transfer register reads 0xFF at power-on", read8(0xFF46), 0xFF)
check("the sound chip is on", read8(0xFF26) & 0x80, 0x80)
check("and its registers are as the boot ROM leaves them", read8(0xFF24), 0x77)

## ── DIV and TIMA ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
at(255)
check("DIV is the top byte of a counter of T-states: still 0 at 255", read8(0xFF04), 0)
at(256)
check("1 at 256", read8(0xFF04), 1)
at(256 * 255)
check("0xFF", read8(0xFF04), 255)
at(256 * 256)
check("and it wraps", read8(0xFF04), 0)
at(300)
write8(0xFF04, 7)
check("a write to DIV clears it", read8(0xFF04), 0)

fresh()
write8(0xFF07, 5)
at(15)
check("TAC 5 counts every 16 T-states: not yet at 15", read8(0xFF05), 0)
at(16)
check("1 at 16", read8(0xFF05), 1)
at(160)
check("10 at 160", read8(0xFF05), 10)
check("TAC reads with its top bits up", read8(0xFF07), 0xFD)

fresh()
write8(0xFF07, 4)
at(1023)
check("TAC 4 counts every 1024", read8(0xFF05), 0)
at(1024)
check("1 at 1024", read8(0xFF05), 1)
fresh()
write8(0xFF07, 6)
at(64)
check("TAC 6 counts every 64", read8(0xFF05), 1)
fresh()
write8(0xFF07, 7)
at(256)
check("TAC 7 counts every 256", read8(0xFF05), 1)
fresh()
write8(0xFF07, 1)
at(100)
check("a timer that is off does not count", read8(0xFF05), 0)

## TIMA overflows: it reads 0 for a machine cycle, then takes TMA and the request is made.
fresh()
write8(0xFF07, 5)
write8(0xFF06, 0x23)
write8(0xFF05, 0xFF)
at(15)
check("no overflow before its edge", read8(0xFF05), 0xFF)
at(16)
check("TIMA reads 0 on the overflow", read8(0xFF05), 0)
check("with no request yet", regIF & 4, 0)
at(19)
check("and still at 19", read8(0xFF05), 0)
at(20)
check("TMA is loaded a machine cycle later", read8(0xFF05), 0x23)
check("and the request is made", regIF & 4, 4)

## The machine looks at the timer again when it can have something to say: the overflow, then the reload.
fresh()
write8(0xFF07, 5)
write8(0xFF05, 0xFF)
syncTo(0)
check("the next event of the timer is the reload, a machine cycle after the overflow", timerNext(), 16 + 4)
at(16)
read8(0xFF05)
check("then the reload", timerNext(), 20)
fresh()
check("a timer that is off has none", timerNext(), NEVER)

## A write to TIMA in the window of the overflow cancels the reload.
fresh()
write8(0xFF07, 5)
write8(0xFF06, 0x23)
write8(0xFF05, 0xFF)
at(18)
write8(0xFF05, 0x77)
at(26)
check("a write to TIMA while it reads 0 cancels the reload", read8(0xFF05), 0x77)
check("and the request", regIF & 4, 0)
at(32)
check("it goes on from there", read8(0xFF05), 0x78)

## In the machine cycle of the reload a write to TIMA is lost, and one to TMA goes to TIMA as well.
fresh()
write8(0xFF07, 5)
write8(0xFF06, 0x23)
write8(0xFF05, 0xFF)
at(20)
write8(0xFF05, 0x77)
check("a write to TIMA in the cycle of the reload is lost", read8(0xFF05), 0x23)
fresh()
write8(0xFF07, 5)
write8(0xFF06, 0x23)
write8(0xFF05, 0xFF)
at(20)
write8(0xFF06, 0x55)
check("a write to TMA in that cycle reaches TIMA", read8(0xFF05), 0x55)
at(24)
write8(0xFF05, 0x66)
check("a cycle later a write to TIMA counts", read8(0xFF05), 0x66)

## A write to DIV, and one to TAC, can make the falling edge TIMA counts.
fresh()
write8(0xFF07, 5)
at(10)
write8(0xFF04, 0)
check("DIV cleared while the watched bit is up counts one", read8(0xFF05), 1)
at(25)
check("and the counter starts again from the write", read8(0xFF05), 1)
at(26)
check("the next edge is 16 after it", read8(0xFF05), 2)
fresh()
write8(0xFF07, 5)
at(10)
write8(0xFF07, 4)
check("a TAC that drops the watched signal counts one", read8(0xFF05), 1)
fresh()
write8(0xFF07, 5)
at(10)
write8(0xFF07, 0)
check("a timer turned off while the signal is up counts one", read8(0xFF05), 1)
fresh()
write8(0xFF07, 5)
at(2)
write8(0xFF07, 4)
check("but not while the signal is down", read8(0xFF05), 0)

## ── The transfer into sprite memory ────────────────────────────────────────────────────────────────────────────────────────────

fresh()
for i = 0, 159 do
    write8(0xC100 + i, i + 1)
end
at(1000)
write8(0xFF46, 0xC1)
check("FF46 reads what was written", read8(0xFF46), 0xC1)
at(1100)
check("the sprite memory is shut to the processor during the transfer", read8(0xFE00), 0xFF)
check("so is the work RAM", read8(0xC100), 0xFF)
check("the high RAM is not", (write8(0xFF90, 9) == nil) and read8(0xFF90), 9)
at(1000 + 7)
check("the machine cycle after the write is not held yet", read8(0xC100), 1)
at(1000 + 8)
check("the next one is", read8(0xC100), 0xFF)
at(1000 + 647)
check("it is still shut one T-state before the end", read8(0xC100), 0xFF)
at(1000 + 648)
check("and open at the end", read8(0xC100), 1)
check("the bytes are there", read8(0xFE00) + read8(0xFE05) * 256 + read8(0xFE9F) * 65536, 1 + 6 * 256 + 160 * 65536)
at(3000)
write8(0xFF46, 0xE1)
at(4000)
check("a source above DFFF is the echo of the work RAM", read8(0xFE03), 4)

## ── The joypad ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
check("at power-on both groups are selected and nothing is held", read8(0xFF00), 0xCF)
write8(0xFF00, 0x30)
check("nothing is selected: the keys read open", read8(0xFF00), 0xFF)
write8(0xFF00, 0x20)
machineButtons(PAD_RIGHT | PAD_A)
check("a pressed direction reads 0 when directions are selected", read8(0xFF00), 0xEE)
check("and the request of the joypad is made", regIF & 16, 16)
write8(0xFF00, 0x10)
check("the buttons are another group (A is bit 0)", read8(0xFF00), 0xDE)
write8(0xFF00, 0x00)
check("both groups are read together", read8(0xFF00) & 0x0F, 0x0E)
write8(0xFF00, 0x30)
check("neither: all open", read8(0xFF00) & 0x0F, 0x0F)
regIF = 0
machineButtons(0)
write8(0xFF00, 0x10)
check("a release raises nothing", regIF & 16, 0)
machineButtons(PAD_DOWN | PAD_START)
check("a key of the group not selected does not read", read8(0xFF00) & 0x0F, 0x07)
check("start is bit 3 of the buttons", read8(0xFF00) & 8, 0)
check("it raises the request", regIF & 16, 16)
regIF = 0
machineButtons(PAD_RIGHT | PAD_START)
write8(0xFF00, 0x20)
check("selecting a group in which a key is held raises the request", regIF & 16, 16)
regIF = 0
write8(0xFF00, 0x20)
check("a line that was low and stays low raises nothing", regIF & 16, 0)
regIF = 0
machineButtons(0)
write8(0xFF00, 0x10)
machineButtons(PAD_UP)
check("a key of the group not selected raises nothing", regIF & 16, 0)

## ── The serial port ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
at(100)
write8(0xFF01, 0x41)
write8(0xFF02, 0x81)
at(4095)
check("a byte is sent by the 8 falling edges of bit 8 of the counter that follow the write", read8(0xFF02), 0xFF)
check("nothing is out before", serialText, "")
at(4096)
check("the transfer flag falls", read8(0xFF02), 0x7F)
check("the byte is out", serialText, "A")
check("nothing is plugged in: the line reads 1s", read8(0xFF01), 0xFF)
check("the request is made", regIF & 8, 8)
fresh()
write8(0xFF01, 0x42)
write8(0xFF02, 0x80)
at(10000)
check("an external clock never comes", serialText, "")

fresh()
write8(0xFF01, 0x43)
at(10)
write8(0xFF02, 0x81)
at(20)
write8(0xFF02, 0x01)
at(10000)
check("clearing the start bit aborts the transfer", serialText, "")
check("and raises nothing", regIF & 8, 0)
fresh()
at(5000)
write8(0xFF02, 0x81)
at(8703)
check("the first edge of the clock comes up to 511 T-states after the write: it is out 512 - (5000 mod 512) + 7 * 512 later", read8(0xFF02) & 0x80, 0x80)
at(8704)
check("not before", read8(0xFF02) & 0x80, 0)
fresh()
for i = 1, 5000 do
    serialText += "x"
end
at(10)
write8(0xFF01, 0x41)
write8(0xFF02, 0x81)
at(5000)
read8(0xFF02)
check("what the game sent is kept to a bounded length", #serialText <= SERIAL_KEEP, true)
check("the latest characters are kept", string.substr(serialText, #serialText, 1), "A")

## ── The sound ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
write8(0xFF17, 0xF0)
write8(0xFF19, 0x80)
check("a trigger written to the sound chip turns its voice on", read8(0xFF26) & 2, 2)
apuOut = []
at(FRAME_T)
check("the sound is made up to the time of the machine, 128 T-states a sample", apuRun(clockT) == nil and #apuOut, FRAME_T // 128)
fresh()
write8(0xFF30, 0x5A)
check("the wave RAM is at FF30", read8(0xFF30), 0x5A)

## ── The interrupt registers ──────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
write8(0xFF0F, 0xFF)
check("IF keeps its low 5 bits", regIF, 0x1F)
write8(0xFFFF, 0xA5)
check("IE is the whole byte", read8(0xFFFF), 0xA5)

## ── A program: the vertical blank counted by an interrupt handler ───────────────────────────────────────────────────────────────

machineReset(counterRom())
var ran = machineFrame()
check("a frame of the video chip is 144 lines of 456 dots to the vertical blank", ran >= 65664 and ran < 65664 + 24, true)
check("and counts it", frames, 1)
check("the request made at power-on (IF = E1) was taken when the program allowed it, the new one is waiting", read8(0xFF80), 1)
for f = 1, 4 do
    machineFrame()
end
check("five frames", frames, 5)
check("the handler has run once for each, the one waiting at power-on included", hram[1], 5)
check("a halted processor does not spend its time: it goes to the next event", clockT < 5 * FRAME_T, true)

## A frame that ends in the middle of an instruction stops the machine after that instruction.
for nops = 0, 5 do
    var poll = blankRom()
    put(poll, 0x100 + nops, [0xF0, 0x44, 0x18, 0xFC])       ## NOPs; LDH A,(44); JR -4
    machineReset(poll)
    ran = machineFrame()
    check("the machine stops at the end of the frame, {nops} NOPs before the loop", ran >= 65664 and ran < 65664 + 24, true)
end

## The same program, run in budgets of time, is on the same clock.
machineReset(counterRom())
var total = 0
for f = 1, 10 do
    total += machineRun(10000)
end
check("budgets add up to the clock", total, clockT)
check("a budget is run, or a little more", total >= 100000 and total < 100000 + 40, true)
check("the counter is that of the frames the chip has finished", hram[1] >= frames and hram[1] <= frames + 1, true)

## With the screen off a frame is a frame's time.
var off = blankRom()
put(off, 0x100, [0xAF, 0xE0, 0x40, 0x18, 0xFE])             ## XOR A; LDH (40),A; JR -2
machineReset(off)
ran = machineFrame()
check("with the screen off no vertical blank comes: a frame is its time", ran >= FRAME_T and ran < FRAME_T + 24, true)
check("and no frame is counted", frames, 0)
ran = machineFrame()
check("the next one too", ran >= FRAME_T and ran < FRAME_T + 24, true)
check("the screen is off", read8(0xFF41) & 3, 0)

## With the screen off and the processor halted a frame is still one frame's time.
off = blankRom()
put(off, 0x100, [0xAF, 0xE0, 0x40, 0x76, 0x00, 0x18, 0xFB])         ## XOR A; LDH (40),A; HALT; NOP; JR HALT
machineReset(off)
ran = machineFrame()
check("halted with the screen off, a frame is a frame's time and not two", ran >= FRAME_T and ran < FRAME_T + 24, true)

## ── A snapshot ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

machineReset(counterRom())
for f = 1, 3 do
    machineFrame()
end
write8(0xC123, 0x5A)
var snap = machineState()
check("a snapshot is valid", machineStateValid(snap), true)
check("it is made where the video chip is not in the middle of a line", snap.ppu.mode <> 3, true)
for f = 1, 2 do
    machineFrame()
end
var want = [frames, hram[1], regPC, clockT, regSP]
machineRestore(snap)
check("a snapshot puts back the work RAM", read8(0xC123), 0x5A)
check("the frames", frames, 3)
for f = 1, 2 do
    machineFrame()
end
var got = [frames, hram[1], regPC, clockT, regSP]
for i = 1, #want do
    check("running again from it gives the same machine, field {i}", got[i], want[i])
end
var again = machineState()
check("and the same snapshot", again.cpu.pc == machineState().cpu.pc and again.ppu.line == machineState().ppu.line, true)

## A snapshot taken in the middle of a line is taken a little later, where the chip is steady.
machineReset(counterRom())
machineRun(65664 // 2 + 7)
snap = machineState()
check("a snapshot asked for anywhere is steady", snap.ppu.mode <> 3, true)
check("and valid", machineStateValid(snap), true)

## What is not a snapshot is refused.
var bad = machineState()
bad.cpu.pc = 70000
check("a program counter out of range is refused", machineStateValid(bad), false)
bad = machineState()
bad.wram = [0, 1]
check("a work RAM of the wrong size is refused", machineStateValid(bad), false)
bad = machineState()
bad.ppu.mode = 3
check("a chip in the middle of a line is refused", machineStateValid(bad), false)
bad = machineState()
bad.tac = 9
check("a timer control out of range is refused", machineStateValid(bad), false)
check("nothing is refused for a field that is not there", machineStateValid({}), false)
check("and a number is not a state", machineStateValid(5), false)

## A state whose times do not agree with its clock would make the first sync replay what never happened, or keep the processor off the memory for ever: it is refused.
machineReset(counterRom())
machineFrame()
var base = machineState()
bad = machineState()
bad.clock = 1 << 40
check("a clock far from the chips' times is refused", machineStateValid(bad), false)
bad = machineState()
bad.tac = 5
bad.timerT = 5
check("a timer far behind its clock is refused", machineStateValid(bad), false)
bad = machineState()
bad.dmaUntil = NEVER
check("a transfer that never ends is refused", machineStateValid(bad), false)
bad = machineState()
bad.pending = bad.clock + 100
check("a reload that is not about to happen is refused", machineStateValid(bad), false)
bad = machineState()
bad.serialEnd = bad.clock + 100000
check("a serial transfer longer than a transfer is refused", machineStateValid(bad), false)
bad = machineState()
bad.ppu.lineT = bad.ppu.lineT + 0.5
check("a time that is not whole is refused", machineStateValid(bad), false)
bad = machineState()
bad.ppu.line = 150
bad.ppu.phase = 2
bad.ppu.mode = 2
check("a sprite scan in the vertical blank is refused", machineStateValid(bad), false)
bad = machineState()
bad.ppu.phase = 3
bad.ppu.mode = 0
check("a pending end of mode 3 outside mode 3 is refused", machineStateValid(bad), false)
bad = machineState()
bad.text = "x"
for i = 1, 13 do
    bad.text = bad.text + bad.text
end
check("a long text of the serial port is refused", machineStateValid(bad), false)
check("the state itself is valid", machineStateValid(base), true)

## A game of an MBC3 cartridge that writes any value to the banking registers is still a snapshot.
var mbc3 = blankRom()
mbc3[0x148] = 0x10                  ## the type byte of the header, at 0147: MBC3 with a clock and a battery
machineReset(mbc3)
write8(0x4000, 0x20)
write8(0x6000, 0x05)
check("the circuit's registers, whatever was written to them, are a valid state", machineStateValid(machineState()), true)

## ── A run that shows each frame ──────────────────────────────────────────────────────────────────────────────────────────────────
machineReset(counterRom())
var shownAt = []
func noteFrame()
    shownAt.push(frames)
end
var shownRan = machineRunShowing(3 * FRAME_T + 1000, noteFrame)
check("it runs at least what it was given", shownRan >= 3 * FRAME_T + 1000, true)
check("and shows the last frame of the budget as it ends, the others being drawn over before anyone sees them", shownAt.join(","), "3")
machineReset(counterRom())
shownAt = []
machineRunShowing(FRAME_T + 1000, noteFrame)
check("a budget of a frame and a little shows that frame", shownAt.join(","), "1")
check("with the screen off nothing is shown, and the time still goes by", (func()
    machineReset(blankRom())
    write8(0xFF40, 0x00)
    shownAt = []
    var r = machineRunShowing(2 * FRAME_T, noteFrame)
    return #shownAt == 0 and r >= 2 * FRAME_T
end)(), true)
