## The sound chip (docs/samples/lib/psg.ol), against the datasheet's description of it. The model is the author's own knowledge of the
## chip: this checks the code against that model, written here a second time in the plainest way (one chip tick at a time, the envelope
## from the picture of its shapes), not the model against a real console.

import "psg.ol"
import "emu_testlib.ol"

const CLOCK = 1500000          ## the Vectrex's: the chip is checked at that clock and at that cut
const CUT_HZ = 90
psgSetClock(CLOCK, CUT_HZ)

## A chip with the channel A tone alone audible at full level, at `period`.
func toneOnly(period)
    psgReset()
    psgPut(0, period & 0xFF)
    psgPut(1, period >> 8)
    psgPut(7, 0x3E)
    psgPut(8, 15)
end

func render(samples)
    psgRun(samples * PSG_CYCLES_PER_SAMPLE)
    return psgOut
end

## ── The tone: a half period is `period` ticks of 8 cycles ───────────────────────────────────────────────────────────────────
## Period 8 is two samples high and two low, entered gradually: the output is the mean over the four ticks of a sample.
toneOnly(8)
var wave = render(8)
var want = [0.0, 0.25, 1.0, 0.75, 0.0, 0.25, 1.0, 0.75]
for i = 1, 8 do
    checkNear("period 8, sample {i}", wave[i], want[i])
end

## The frequency is the console clock over 16 times the period.
toneOnly(100)
wave = render(psgRate)
var edges = 0
for i = 2, #wave do
    if wave[i - 1] < 0.5 and wave[i] >= 0.5 then
        edges += 1
    end
end
assert(edges == 937 or edges == 938, "a period of 100 is 937.5 Hz: {edges} rising edges in a second")
toneOnly(1)
wave = render(4)
check("a period of 1 toggles at every tick: the mean of four ticks is a half", wave[1], 0.5)
toneOnly(0)
var wave0 = render(16)
toneOnly(1)
var wave1 = render(16)
for i = 1, 16 do
    checkNear("a period of 0 acts as 1, sample {i}", wave0[i], wave1[i])
end

## ── The registers ────────────────────────────────────────────────────────────────────────────────────────────────────────────
psgReset()
for reg = 0, 15 do
    psgPut(reg, 0xFF)
end
check("the coarse tone registers keep 4 bits", psgGet(1, 0), 0x0F)
check("all three", psgGet(3, 0) + psgGet(5, 0), 0x1E)
check("the noise period keeps 5 bits", psgGet(6, 0), 0x1F)
check("the volumes keep 5 bits", psgGet(8, 0) + psgGet(9, 0) + psgGet(10, 0), 0x5D)
check("the envelope shape keeps 4 bits", psgGet(13, 0), 0x0F)
check("the fine registers and the mixer keep 8", psgGet(0, 0) + psgGet(2, 0) + psgGet(4, 0) + psgGet(7, 0) + psgGet(11, 0) + psgGet(12, 0), 6 * 0xFF)
psgReset()
psgPut(7, 0x3F)
check("port A is an input while bit 6 of the mixer is clear: it gives the pins", psgGet(14, 0xA5), 0xA5)
psgPut(7, 0x7F)
psgPut(14, 0x12)
check("and an output when it is set: it gives what was written", psgGet(14, 0xA5), 0x12)

## ── The mixer and the levels ─────────────────────────────────────────────────────────────────────────────────────────────────
psgReset()
psgPut(7, 0x3F)                 ## every tone and every noise disabled
psgPut(8, 15)
psgPut(9, 9)
psgPut(10, 0)
wave = render(4)
checkNear("with the tone and the noise both disabled a channel plays its level for ever", wave[1], PSG_DAC[16] + PSG_DAC[10])
for v = 0, 15 do
    psgReset()
    psgPut(7, 0x3F)
    psgPut(8, v)
    checkNear("volume {v} plays level {v} of the table", render(1)[1], PSG_DAC[v + 1])
end
assert(PSG_DAC[1] == 0.0 and PSG_DAC[16] == 1.0, "the table runs from silence to full")
for level = 1, 15 do
    checkNear("level {level} is a step of 3 dB below the next one, as figure 9 of the manual draws it", PSG_DAC[level + 1], 2 ^ ((level - 15) / 2))
end
psgReset()
psgPut(7, 0x3F)
psgPut(8, 0x10 | 5)             ## bit 4: the envelope sets the level
psgPut(11, 1)
psgPut(13, 13)                  ## a ramp up, then it holds at the top
wave = render(40)
checkNear("the envelope starts from its bottom and climbs a step every second tick", wave[1], (PSG_DAC[1] + 2 * PSG_DAC[2] + PSG_DAC[3]) / 4)
checkNear("and ends held at the top", wave[40], PSG_DAC[16])

## ── The noise: a 17-bit shift register, input bit 0 XOR bit 3, from 1 ────────────────────────────────────────────────────────
## The reference keeps the 17 bits in a list and moves them one by one.
func shiftBits(bits)
    var fresh = bits[1] ~ bits[4]
    for i = 1, 16 do
        bits[i] = bits[i + 1]
    end
    bits[17] = fresh
end

psgReset()
psgPut(7, 0x37)                 ## tone off, noise on for channel A only (bit 3 clear)
psgPut(8, 15)
psgPut(6, 1)                    ## one shift every two ticks: two per sample
wave = render(2000)
var bits = [1].concat([0].repeat(16))
var ok = true
for i = 1, 2000 do
    var before = bits[1]
    shiftBits(bits)
    var first = bits[1]
    shiftBits(bits)
    var mean = (before + 2 * first + bits[1]) / 4
    if not near(wave[i], mean * PSG_DAC[16]) then
        ok = false
    end
end
assert(ok, "the noise follows the 17-bit register shift by shift over 2000 samples")
psgReset()
psgPut(7, 0x37)
psgPut(8, 15)
psgPut(6, 1)
psgRender(131071)
check("the register has a maximal period: 131071 shifts bring it back", psgLfsr, 1)
psgReset()
psgPut(7, 0x37)
psgPut(8, 15)
psgPut(6, 1)
psgRender(65535)
assert(psgLfsr <> 1, "and not before: half way it is somewhere else")

## ── The envelope: the ten shapes, from the picture of each ───────────────────────────────────────────────────────────────────
## The level at step k (steps counted from the write of the shape): ramps of 16 levels, up or down, then what the shape does at the end.
func shapeLevel(shape, k)
    var cont = (shape & 8) <> 0
    var attack = (shape & 4) <> 0
    var alt = (shape & 2) <> 0
    var hold = (shape & 1) <> 0
    var ramp = k // 16
    var pos = k % 16
    var up = attack
    if cont and not hold and alt and ramp % 2 == 1 then
        up = not attack
    end
    if ramp >= 1 then
        if not cont then
            return 0
        end
        if hold then
            if alt then
                if attack then
                    return 0
                end
                return 15
            end
            if attack then
                return 15
            end
            return 0
        end
    end
    if up then
        return pos
    end
    return 15 - pos
end

for shape = 0, 15 do
    psgReset()
    psgPut(11, 1)               ## one step per two ticks: two per sample
    psgPut(13, shape)
    var good = true
    for i = 0, 63 do
        if psgEnvLevel() <> shapeLevel(shape, i * 2) then
            good = false
        end
        psgRender(1)
    end
    assert(good, "envelope shape {shape} follows its picture over four ramps")
    var firstLevel = 15
    if (shape & 4) <> 0 then
        firstLevel = 0
    end
    check("shape {shape} starts at the end the picture says", shapeLevel(shape, 0), firstLevel)
end
psgReset()
psgPut(11, 3)
psgPut(12, 0)
psgPut(13, 8)
psgRender(1)
check("a period of 3 steps every three slow ticks: one step after six ticks, none after four", psgEnvLevel(), 15)
psgRender(1)
check("and the next sample brings it", psgEnvLevel(), 14)
psgReset()
psgPut(11, 1)
psgPut(13, 8)
psgRender(3)
var before = psgEnvLevel()
psgPut(13, 8)
check("writing the shape again restarts the ramp", psgEnvLevel(), 15)
assert(before < 15, "from wherever it was")

## ── The whole chip against a plain model, tick by tick ──────────────────────────────────────────────────────────────────────
## The reference is written the way the datasheet reads: one tick at a time, the noise and envelope on every other one, the envelope level
## from shapeLevel. The registers it is given are random, and some are rewritten in the middle of the run, at random cycles.
global seed = 20260612

func rnd(n)
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
    return (seed >> 8) % n
end

class Reference
    func init()
        self.regs = [0].repeat(16)
        self.count = [0, 0, 0]
        self.tone = [0, 0, 0]
        self.noiseCount = 0
        self.bits = [1].concat([0].repeat(16))
        self.envCount = 0
        self.envStepNo = 0
        self.shape = 0
    end

    func period(reg)
        var p = self.regs[reg + 1] | ((self.regs[reg + 2] & 0x0F) << 8)
        return math.max(p, 1)
    end

    func put(reg, v)
        var masks = [0xFF, 0x0F, 0xFF, 0x0F, 0xFF, 0x0F, 0x1F, 0xFF, 0x1F, 0x1F, 0x1F, 0xFF, 0xFF, 0x0F, 0xFF, 0xFF]
        self.regs[reg + 1] = v & masks[reg + 1]
        if reg == 13 then
            self.shape = v & 0x0F
            self.envStepNo = 0
            self.envCount = 0
        end
    end

    func level(channel)
        var v = self.regs[9 + channel]
        if (v & 0x10) <> 0 then
            return PSG_DAC[shapeLevel(self.shape, self.envStepNo) + 1]
        end
        return PSG_DAC[(v & 0x0F) + 1]
    end

    func tick(odd)
        for c = 0, 2 do
            self.count[c + 1] += 1
            if self.count[c + 1] >= self.period(c * 2) then
                self.count[c + 1] = 0
                self.tone[c + 1] = 1 - self.tone[c + 1]
            end
        end
        if not odd then
            self.noiseCount += 1
            if self.noiseCount >= math.max(self.regs[7] & 0x1F, 1) then
                self.noiseCount = 0
                shiftBits(self.bits)
            end
            self.envCount += 1
            if self.envCount >= math.max(self.regs[12] | (self.regs[13] << 8), 1) then
                self.envCount = 0
                self.envStepNo += 1
            end
        end
    end

    func sample()
        var sum = 0.0
        var mixer = self.regs[8]
        for t = 1, 4 do
            self.tick(t % 2 == 1)
            for c = 0, 2 do
                var toneOff = (mixer >> c) & 1
                var noiseOff = (mixer >> (c + 3)) & 1
                var on = ((self.tone[c + 1] | toneOff) & (self.bits[1] | noiseOff))
                sum += on * self.level(c)
            end
        end
        return sum / 4
    end
end

func differential(runs, samples)
    var worst = 0.0
    for run = 1, runs do
        psgReset()
        var model = Reference()
        ## The registers at the start: small periods make events in most samples, big ones leave long quiet stretches.
        var small = rnd(2) == 0
        for reg = 0, 13 do
            var v = rnd(256)
            if small and (reg == 1 or reg == 3 or reg == 5 or reg == 12) then
                v = rnd(2)
            end
            if small and (reg == 0 or reg == 2 or reg == 4) then
                v = rnd(40)
            end
            if reg == 11 and small then
                v = rnd(6)
            end
            if reg == 6 then
                v = rnd(8) * (small and 1 or 4)
            end
            psgPut(reg, v)
            model.put(reg, v)
        end
        var writes = []
        for w = 1, 6 do
            writes.push([rnd(samples), rnd(14), rnd(256)])
        end
        var got = []
        var expected = []
        var next = 0
        for i = 0, samples - 1 do
            for w in writes do
                if w[1] == i then
                    var cycle = i * PSG_CYCLES_PER_SAMPLE + rnd(PSG_CYCLES_PER_SAMPLE)
                    psgWriteAt(cycle, w[2], w[3])
                    model.put(w[2], w[3])
                end
            end
            ## By stretches of any length: what is not heard is moved on by a stretch at a time.
            if i == samples - 1 or rnd(30) == 0 then
                psgRun((i + 1) * PSG_CYCLES_PER_SAMPLE)
            end
            expected.push(model.sample())
        end
        var bits = 0
        for i, b in model.bits do
            bits = bits | (b << (i - 1))
        end
        check("run {run}: the noise is where it should be, heard or not", [psgNoiseCount, psgLfsr].join(","), [model.noiseCount, bits].join(","))
        check("run {run}: and so is the envelope", [psgEnvLevel(), psgEnvHolding and "held" or psgEnvCount].join(","),
            [shapeLevel(model.shape, model.envStepNo), psgEnvHolding and "held" or model.envCount].join(","))
        got = psgOut
        assert(#got == samples, "one value per sample: {#got}")
        for i = 1, samples do
            var d = math.abs(got[i] - expected[i])
            if d > worst then
                worst = d
            end
            assert(d < 0.000001, "run {run}, sample {i}: the chip gives {got[i]}, the plain model {expected[i]}")
        end
    end
    return worst
end

differential(120, 300)
differential(30, 3000)

## What no voice uses is moved on in one go, and must end where it does when it is heard: every shape, from one ramp to several, with a period that becomes shorter on the way.
func unheard(volume, mixer, shape, samples)
    psgReset()
    psgPut(PSG_REG_MIXER, mixer)
    psgPut(8, volume)
    psgPut(6, 29)
    psgPut(11, 40)
    psgPut(PSG_REG_ENV_SHAPE, shape)
    psgRender(17)
    psgPut(6, 3)
    psgPut(11, 3)
    psgRender(samples)
    return [psgNoiseCount, psgLfsr, psgEnvCount, psgEnvStep, psgEnvAttack, psgEnvHolding].join(",")
end
for shape = 0, 15 do
    for samples = 1, 120 do
        check("shape {shape}, {samples} samples", unheard(0, 0x3F, shape, samples), unheard(0x10, 0x37, shape, samples))
    end
end

## ── Time: a write lands on the sample it falls in ───────────────────────────────────────────────────────────────────────────
psgReset()
psgPut(7, 0x3F)
psgWriteAt(100, 8, 15)          ## cycle 100 is in sample 3 (counted from 0)
psgRun(6 * PSG_CYCLES_PER_SAMPLE)
check("six samples were run", #psgOut, 6)
checkNear("before the write: silence", psgOut[3], 0.0)
checkNear("from the sample it falls in: the level", psgOut[4], 1.0)
psgWriteAt(10 * PSG_CYCLES_PER_SAMPLE, 8, 15)
check("the same value again changes nothing: nothing has to be run before it", #psgOut, 6)
psgWriteAt(0, PSG_REG_ENV_SHAPE, 8)
psgEnvStep = 5
psgWriteAt(0, PSG_REG_ENV_SHAPE, 8)
check("but the same shape of the envelope starts it again", psgEnvStep <> 5, true)
psgReset()
psgRun(31)
check("less than a sample of time runs nothing", #psgOut, 0)
psgRun(64)
check("and the rest is run when it has come", #psgOut, 2)
psgRun(64)
check("running to a cycle already reached does nothing", #psgOut, 2)

## ── What goes to the stream: the constant part removed, the level scaled ───────────────────────────────────────────────────
psgReset()
psgPut(7, 0x3F)
psgPut(8, 15)
render(30000)
var taken = psgTake()
check("psgTake hands over every sample", #taken, 30000)
check("and empties the queue", #psgOut, 0)
checkNear("a constant that starts is a step: the whole of it, scaled, at first", taken[1], 1 * PSG_GAIN)
assert(math.abs(taken[30000]) < 0.001, "and is gone after a while: the coupling capacitor passes no constant")
toneOnly(40)
render(20000)
taken = psgTake()
var sum = 0.0
var peak = 0.0
for i = 10001, 20000 do
    sum += taken[i]
    peak = math.max(peak, math.abs(taken[i]))
end
assert(math.abs(sum / 10000) < 0.01, "a square tone is centred on zero once the transient is over: mean {sum / 10000}")
## A square wave of half period h through the coupling (time constant tau) peaks at 1 / (1 + exp(-h / tau)) of the step, here a full level.
var halfPeriod = 1 / (2 * CLOCK / (16 * 40))
var tau = 1 / (math.TAU * CUT_HZ)
var expectedPeak = PSG_GAIN / (1 + math.exp(-halfPeriod / tau))
assert(math.abs(peak - expectedPeak) < 0.03 * expectedPeak, "and peaks where the coupling's droop puts it: {peak}, expected {expectedPeak}")

## The coupling cuts below about 90 Hz: a tone far under it only gives a spike at each edge, and one far above it passes whole.
func loudShare(period)
    toneOnly(period)
    render(60000)
    var heard = psgTake()
    var loud = 0
    for i = 30001, 60000 do
        if math.abs(heard[i]) > 0.1 * PSG_GAIN then
            loud += 1
        end
    end
    return loud / 30000
end
assert(loudShare(40) > 0.9, "a tone of 2.3 kHz is heard throughout")
assert(loudShare(4095) < 0.3, "a tone of 23 Hz is only heard for a few milliseconds after each edge: {loudShare(4095)}")

## ── The state, for a snapshot ────────────────────────────────────────────────────────────────────────────────────────────────────
psgReset()
psgRegs[1] = 100
psgRegs[PSG_REG_MIXER + 1] = 0x38
psgRegs[9] = 15
psgDerive()
psgRun(32 * 5000)
var saved = psgState()
check("a state of the chip is valid", psgStateValid(saved), true)
psgRun(32 * 5000 + 32 * 777)
var wantedLfsr = psgLfsr
var wantedCount = psgCountA
psgReset()
psgRestore(saved)
check("the registers are put back", psgRegs[1], 100)
check("and the periods worked out again", psgPeriodA, 100)
psgRun(32 * 5000 + 32 * 777)
check("the chip goes on the same way: the counters", psgCountA, wantedCount)
check("and the noise", psgLfsr, wantedLfsr)
check("the saved registers are a copy", saved.regs <> psgRegs, true)
var bad = psgState()
bad.regs = [1, 2, 3]
check("registers that are not 16 bytes are not valid", psgStateValid(bad), false)
bad = psgState()
bad.toneA = 5
check("a tone level out of its range is not valid", psgStateValid(bad), false)
bad = psgState()
bad.latch = 200
check("a latched register that is not one of the 16 is not valid", psgStateValid(bad), false)
bad = psgState()
bad.hpIn = "x"
check("a filter value that is not a number is not valid", psgStateValid(bad), false)

## A machine's clock is at most an image ahead of the chip, never behind it.
var clocked = psgState()
check("a state is in step with its own clock", psgInStep(clocked, clocked.clock), true)
check("and with a clock that is a little ahead", psgInStep(clocked, clocked.clock + 30000), true)
check("not with one that is behind", psgInStep(clocked, clocked.clock - 1), false)
check("nor with one that is far ahead", psgInStep(clocked, clocked.clock + PSG_MAX_LAG + 1), false)

print("psg: ALL GREEN")
