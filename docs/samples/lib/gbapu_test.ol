## The sound chip of the Game Boy (docs/samples/lib/gbapu.ol): the registers and what a read of them gives, the pitch and the duty of the square voices, the length
## counters, the envelope, the sweep, the wave voice, the noise voice, the mixing, the power switch and the snapshot. The chip is run by hand: `apuRun(t)` to a time,
## then a look at what it holds or made.

import "gbapu.ol"
import "emu_testlib.ol"

const SAMPLE = 128
const STEP = 8192               ## the sequencer steps this often

func power()
    apuReset()
    apuWrite(0xFF26, 0x80)
    apuWrite(0xFF25, 0xFF)
    apuWrite(0xFF24, 0x77)
end

func runSamples(n)
    apuRun(apuClock + n * SAMPLE)
end

func runSteps(n)
    apuRun(apuClock + n * STEP)
end

func status()
    return apuRead(0xFF26) & 0x0F
end

## The mean, and the number of times the output goes up through its mean, of what the chip has made since the last call.
func measure()
    var samples = apuOut
    apuOut = []
    var sum = 0.0
    for v in samples do
        sum += v
    end
    var mean = sum / #samples
    var rises = 0
    for i = 2, #samples do
        if samples[i - 1] < mean and samples[i] >= mean then
            rises += 1
        end
    end
    return mean, rises, samples
end

## ── The registers ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

apuReset()
check("the chip is off at power-on: NR52 reads with its unused bits up", apuRead(0xFF26), 0x70)
apuWrite(0xFF26, 0x80)
check("it is on", apuRead(0xFF26), 0xF0)
apuWrite(0xFF10, 0xFF)
check("NR10 keeps its top bit up when read", apuRead(0xFF10), 0xFF)
apuWrite(0xFF10, 0x00)
check("NR10 reads 0x80 for a 0", apuRead(0xFF10), 0x80)
apuWrite(0xFF11, 0x00)
check("the length bits of NR11 cannot be read", apuRead(0xFF11), 0x3F)
apuWrite(0xFF13, 0x55)
check("a frequency register cannot be read", apuRead(0xFF13), 0xFF)
apuWrite(0xFF14, 0x00)
check("only the length enable of NR14 can", apuRead(0xFF14), 0xBF)
apuWrite(0xFF14, 0x40)
check("NR14 length enable", apuRead(0xFF14), 0xFF)
apuWrite(0xFF24, 0x77)
check("NR50 reads as written", apuRead(0xFF24), 0x77)
apuWrite(0xFF25, 0xA5)
check("NR51 reads as written", apuRead(0xFF25), 0xA5)
check("the unused registers read 0xFF", apuRead(0xFF27), 0xFF)
check("wave RAM reads what was written", (apuWrite(0xFF35, 0x3C) == nil) and apuRead(0xFF35), 0x3C)

## ── The pitch and the duty of a square voice ──────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF18, 1750 & 0xFF)
apuWrite(0xFF19, 0x80 | (1750 >> 8))
check("voice 2 is on after a trigger", status(), 2)
runSamples(32768)
var mean = 0.0
var rises = 0
var samples = []
mean, rises, samples = measure()
check("a frequency of 1750 is 440 hertz: the output goes up 440 times in a second", rises >= 438 and rises <= 442, true)
check("the output is not silent", mean > 0.01, true)

## What fraction of the time the output is high, for each duty: 12.5, 25, 50 and 75 percent.
for duty = 0, 3 do
    power()
    apuWrite(0xFF16, duty << 6)
    apuWrite(0xFF17, 0xF0)
    apuWrite(0xFF18, 0x00)
    apuWrite(0xFF19, 0x80)
    runSamples(20000)
    apuOut = []
    runSamples(4096)
    var high = 0
    var low = 1e9
    var top = -1e9
    for v in apuOut do
        top = math.max(top, v)
        low = math.min(low, v)
    end
    var halfway = (top + low) / 2
    for v in apuOut do
        if v > halfway then
            high += 1
        end
    end
    var want = [0.125, 0.25, 0.5, 0.75][duty + 1]
    check("duty {duty}: the output is high {want * 100}% of the time", math.abs(high / #apuOut - want) < 0.03, true)
end

## ── The length counter ─────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF16, 63)
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0xC0)
check("a voice with a length of 1 plays", status(), 2)
runSteps(1)
check("until the sequencer's first step clocks it", status(), 0)
power()
apuWrite(0xFF16, 63)
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0x80)
runSteps(20)
check("a voice whose length is not enabled does not stop", status(), 2)
power()
apuWrite(0xFF16, 60)
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0xC0)
runSteps(5)
check("a length of 4 lasts through 3 clocks of the length counter (steps 0, 2, 4)", status(), 2)
runSteps(2)
check("and ends on the fourth (step 6)", status(), 0)
power()
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0xC0)
check("a trigger with no length takes the maximum", chLen[2], 64)

power()
apuWrite(0xFF1B, 0)
check("the wave voice counts a length of 256", chLen[3], 256)
apuWrite(0xFF1B, 255)
check("down to 1", chLen[3], 1)

## Turning the length counter on at a step that does not clock it takes one off, and can stop the voice.
power()
apuWrite(0xFF16, 63)
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0x80)
runSteps(1)
apuWrite(0xFF19, 0x40)
check("enabling the length at a step that will not clock it clocks it once more", status(), 0)
power()
apuWrite(0xFF16, 63)
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0x80)
apuWrite(0xFF19, 0x40)
check("but not at a step that will", status(), 2)

## ── The DAC ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF17, 0x00)
apuWrite(0xFF19, 0x80)
check("a voice whose DAC is off cannot be triggered", status(), 0)
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0x80)
check("with the DAC on it can", status(), 2)
apuWrite(0xFF17, 0x07)
check("turning the DAC off stops the voice", status(), 0)
apuWrite(0xFF1A, 0x00)
apuWrite(0xFF1E, 0x80)
check("the wave voice has its own DAC switch (NR30)", status(), 0)
apuWrite(0xFF1A, 0x80)
apuWrite(0xFF1E, 0x80)
check("which turns it on", status(), 4)

## ── The envelope ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF17, 0xF1)
apuWrite(0xFF19, 0x80)
check("the volume starts at the register's", chVol[2], 15)
runSteps(7)
check("the envelope is clocked at step 7: not yet", chVol[2], 15)
runSteps(1)
check("a period of 1 takes one step of volume per envelope clock", chVol[2], 14)
runSteps(8)
check("and the next", chVol[2], 13)
power()
apuWrite(0xFF17, 0x09)
apuWrite(0xFF19, 0x80)
runSteps(8 * 3)
check("an envelope that goes up", chVol[2], 3)
runSteps(8 * 30)
check("stops at 15", chVol[2], 15)
power()
apuWrite(0xFF17, 0x21)
apuWrite(0xFF19, 0x80)
runSteps(8 * 6)
check("a decreasing envelope stops at 0", chVol[2], 0)
power()
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0x80)
runSteps(8 * 4)
check("a period of 0 holds the volume", chVol[2], 15)

## ── The sweep ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF10, 0x11)
apuWrite(0xFF12, 0xF0)
apuWrite(0xFF13, 0x00)
apuWrite(0xFF14, 0x84)
check("the frequency is that of the registers", chFreq[1], 0x400)
runSteps(3)
check("a sweep of period 1 adds a half of the frequency at step 2", chFreq[1], 0x600)
check("and writes it to the registers", apuReg(0xFF13) + ((apuReg(0xFF14) & 7) << 8), 0x600)
power()
apuWrite(0xFF10, 0x19)
apuWrite(0xFF12, 0xF0)
apuWrite(0xFF13, 0x00)
apuWrite(0xFF14, 0x84)
runSteps(3)
check("with the negate bit it subtracts", chFreq[1], 0x200)
power()
apuWrite(0xFF10, 0x11)
apuWrite(0xFF12, 0xF0)
apuWrite(0xFF13, 0xFF)
apuWrite(0xFF14, 0x86)
check("a trigger whose first calculation overflows stops the voice", status(), 0)
power()
apuWrite(0xFF10, 0x11)
apuWrite(0xFF12, 0xF0)
apuWrite(0xFF13, 0x00)
apuWrite(0xFF14, 0x85)
runSteps(3)
check("a sweep that goes past 2047 stops the voice", status() & 1, 0)
power()
apuWrite(0xFF10, 0x11)
apuWrite(0xFF12, 0xF0)
apuWrite(0xFF13, 0x00)
apuWrite(0xFF14, 0x82)
runSteps(6)
check("the sweep is clocked at step 2 and not again by step 5", chFreq[1], 0x200 + 0x100)
runSteps(1)
check("it is clocked again at step 6", chFreq[1], 0x200 + 0x100 + 0x180)
power()
apuWrite(0xFF10, 0x00)
apuWrite(0xFF12, 0xF0)
apuWrite(0xFF13, 0x00)
apuWrite(0xFF14, 0x84)
runSteps(16)
check("a period of 0 turns the sweep off", chFreq[1], 0x400)

## ── The wave voice ─────────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
for i = 0, 15 do
    apuWrite(0xFF30 + i, i < 8 and 0xFF or 0x00)
end
apuWrite(0xFF1A, 0x80)
apuWrite(0xFF1C, 0x20)
apuWrite(0xFF1D, 0x00)
apuWrite(0xFF1E, 0x80)
runSamples(20000)
apuOut = []
runSamples(16384)
var wmean = 0.0
wmean, rises, samples = measure()
check("a wave of 16 high samples and 16 low at frequency 0 is a square of 32 hertz: 16 rises in half a second", rises >= 15 and rises <= 17, true)
var top = -1.0
var low = 1.0
for v in samples do
    top = math.max(top, v)
    low = math.min(low, v)
end
check("full volume", top - low > 0.2, true)
apuWrite(0xFF1C, 0x40)
apuWrite(0xFF1E, 0x80)
runSamples(20000)
apuOut = []
runSamples(16384)
var half = 0.0
half, rises, samples = measure()
var top2 = -1.0
var low2 = 1.0
for v in samples do
    top2 = math.max(top2, v)
    low2 = math.min(low2, v)
end
check("a volume code of 2 halves the output", math.abs((top2 - low2) / (top - low) - 0.5) < 0.05, true)
apuWrite(0xFF1C, 0x00)
apuWrite(0xFF1E, 0x80)
runSamples(20000)
apuOut = []
runSamples(2048)
var top3 = -1.0
var low3 = 1.0
for v in apuOut do
    top3 = math.max(top3, v)
    low3 = math.min(low3, v)
end
check("a volume code of 0 mutes it", top3 - low3 < 0.001, true)

## ── The noise voice ────────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF21, 0xF0)
apuWrite(0xFF22, 0x33)
apuWrite(0xFF23, 0x80)
check("the noise voice plays", status(), 8)
check("its register starts full", lfsr, 0x7FFF)
runSamples(200)
check("the register has moved", lfsr <> 0x7FFF, true)
var ones = 0
apuOut = []
runSamples(4096)
for v in apuOut do
    if v > 0.01 then
        ones += 1
    end
end
check("the noise is on for a part of the time and not all of it", ones > 500 and ones < 3600, true)
power()
apuWrite(0xFF21, 0xF0)
apuWrite(0xFF22, 0x08)
apuWrite(0xFF23, 0x80)
runSamples(2000)
check("the short mode (7 bits) repeats: the register is 15 bits and bit 6 is a copy of the new bit", ((lfsr >> 6) & 1) == ((lfsr >> 14) & 1), true)
power()
apuWrite(0xFF21, 0xF0)
apuWrite(0xFF22, 0xE0)
apuWrite(0xFF23, 0x80)
runSamples(2000)
check("a shift of 14 or more stops the register", lfsr, 0x7FFF)

## ── The mixing ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func squareLevel(nr50, nr51)
    power()
    apuWrite(0xFF24, nr50)
    apuWrite(0xFF25, nr51)
    apuWrite(0xFF17, 0xF0)
    apuWrite(0xFF18, 0x00)
    apuWrite(0xFF19, 0x80)
    runSamples(2000)
    apuOut = []
    runSamples(2048)
    var top = -1.0
    for v in apuOut do
        top = math.max(top, v)
    end
    return top
end

var both = squareLevel(0x77, 0xFF)
check("a voice that is sent nowhere is silent", squareLevel(0x77, 0x00), 0.0)
check("sent to one side only it is half as loud as to both", math.abs(squareLevel(0x77, 0x02) / both - 0.5) < 0.02, true)
check("the volume of the side it goes to counts", math.abs(squareLevel(0x70, 0x02) / both - 0.0625) < 0.01, true)
check("the volume of the other side does not", math.abs(squareLevel(0x07, 0x02) / both - 0.5) < 0.02, true)

## ── The power switch ───────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF17, 0xF0)
apuWrite(0xFF19, 0x80)
apuWrite(0xFF30, 0x12)
apuWrite(0xFF26, 0x00)
check("switching off stops every voice", status(), 0)
check("and reads 0x70", apuRead(0xFF26), 0x70)
check("clears the registers", apuRead(0xFF17), 0x00)
check("but not the wave RAM", apuRead(0xFF30), 0x12)
apuWrite(0xFF17, 0xF0)
check("writes to the registers are lost while it is off", apuReg(0xFF17), 0)
apuWrite(0xFF16, 0x3F)
check("except the length counters", chLen[2], 1)
apuWrite(0xFF26, 0x80)
check("switching on brings the sequencer back to its first step", apuStep, 0)
apuRun(apuClock + 1000)
power()
apuWrite(0xFF26, 0x00)
apuOut = []
runSamples(10)
check("an off chip makes silence, a sample at a time", #apuOut, 10)
check("silence", apuOut[1], 0.0)

## ── Samples ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuOut = []
apuRun(apuClock + 128 * 7 + 100)
check("the chip is run in whole samples of 128 T-states", #apuOut, 7)
check("and keeps the rest for the next call", apuClock, 128 * 7)
check("the output rate is 32768 a second", APU_RATE, 32768)

## ── A snapshot ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────

power()
apuWrite(0xFF10, 0x11)
apuWrite(0xFF12, 0xF1)
apuWrite(0xFF13, 0x00)
apuWrite(0xFF14, 0x84)
apuWrite(0xFF21, 0xA2)
apuWrite(0xFF22, 0x41)
apuWrite(0xFF23, 0x80)
runSamples(777)
var snap = apuState()
apuOut = []
check("a snapshot is valid", apuStateValid(snap), true)
runSamples(3000)
var want = apuOut.copy()
apuOut = []
apuRestore(snap)
runSamples(3000)
var same = #apuOut == #want
for i = 1, math.min(#apuOut, #want) do
    if apuOut[i] <> want[i] then
        same = false
    end
end
check("the chip, put back, makes the same sound", same, true)
## What the review of the chip found.
power()
for i = 0, 15 do
    apuWrite(0xFF30 + i, 0x0F)
end
apuWrite(0xFF1A, 0x80)
apuWrite(0xFF1C, 0x20)
apuWrite(0xFF1E, 0x80)
check("the wave voice plays a high nibble of 0 as 0, not as the low nibble", levelOf(3), 0)

apuReset()
apuBoot()
apuWrite(0xFF1C, 0x20)
apuWrite(0xFF1E, 0x80)
check("after the boot the wave voice's DAC is off: a trigger starts nothing", status() & 4, 0)

power()
apuWrite(0xFF21, 0xF0)
apuWrite(0xFF22, 0xE0)
apuWrite(0xFF23, 0x80)
runSamples(2000)
var frozen = lfsr
apuWrite(0xFF22, 0x00)
runSamples(100)
check("a noise voice slowed to a standstill goes on when the clock is set again", lfsr <> frozen, true)

power()
apuWrite(0xFF21, 0xF0)
apuWrite(0xFF23, 0x80)
apuWrite(0xFF22, 0xE0)
for i = 1, 10 do
    runSamples(20000)
end
check("the sound made and not taken is not kept for ever", #apuOut <= APU_RATE + 20000, true)
apuOut = []
check("a read outside the chip is open", apuRead(0xFF40) == 0xFF and apuRead(0xFF05) == 0xFF, true)
apuWrite(0xFF18, 0x900)
check("a write is a byte", apuRead(0xFF18) == 0xFF and chFreq[2] <= 255, true)

var bad = apuState()
bad.freq = [0, 5000, 0, 0]
check("a frequency out of range is refused", apuStateValid(bad), false)
bad = apuState()
bad.regs = [1, 2]
check("registers of the wrong size are refused", apuStateValid(bad), false)
bad = apuState()
bad.step = 9
check("a step out of range is refused", apuStateValid(bad), false)
check("a number is not a state", apuStateValid(3), false)
bad = apuState()
bad.pos = [0, 20, 0, 0]
check("a duty position out of range is refused", apuStateValid(bad), false)
