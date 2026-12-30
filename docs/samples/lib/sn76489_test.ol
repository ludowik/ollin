## The sound chip (docs/samples/lib/sn76489.ol), against the description of the SN76489 on SMS Power and its data sheet. The model is the author's own reading of
## them: this checks the code against that model, written here a second time in the plainest way (one tick at a time), not the model against a console.

import "sn76489.ol"
import "emu_testlib.ol"

const CLOCK = 3579545
snSetClock(CLOCK, 90)

## Writes a tone register the way a program does: latch with the low 4 bits, then the high 6.
func setTone(channel, value)
    snPut(0x80 | (channel << 5) | (value & 15))
    snPut(value >> 4)
end

func setVolume(channel, v)
    snPut(0x90 | (channel << 5) | v)
end

## Runs for `n` samples and hands over what the chip made.
func run(n)
    snOut = []
    snRender(n)
    return snOut
end

## ── The bytes ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
snReset()
snPut(0x8E)
snPut(0x0F)
check("a latch byte and a data byte make a tone: 0x0F then 0xE is 0xFE", snTone[1], 0xFE)
snPut(0x9F)
snPut(0x00)
check("the latch stays after a data byte: the next data byte goes to the same register (a volume now)", snVol[1], 0)
check("and the tone is not touched by it", snTone[1], 0xFE)
snPut(0xDF)
check("a volume of channel 2 is a latch with bit 4", snVol[3], 15)
snPut(0xC1)
snPut(0x2A)
check("a data byte after a tone of channel 2 gives its high 6 bits", snTone[3], (0x2A << 4) | 1)
snPut(0xE5)
check("the noise register has 3 bits", snNoise, 5)
snPut(0x04)
check("and a data byte replaces them", snNoise, 4)
snPut(0xEF)
check("the 4th bit of the noise is dropped", snNoise, 7)
snPut(0x81)
snPut(0x3F)
check("only a tone register keeps all 10 bits: the high 6 are written whole", snTone[1], 0x3F1)

## ── The tones ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
## A tone of register 254 at 3.579545 MHz is 440.4 Hz: the output goes high 440 times in a second.
snReset()
setTone(0, 254)
setVolume(0, 0)
var wave = run(snRate)
check("a tone of 254 rises 440 times in a second", risings(wave, 0.5), 440)
checkNear("at full volume its level is 1", math.max(wave[1], wave[2], wave[3], wave[4], wave[5], wave[6], wave[7], wave[8]), 1.0)

## The pitch is the period: twice the register is half the frequency.
snReset()
setTone(0, 508)
setVolume(0, 0)
wave = run(snRate)
check("508 is an octave lower", risings(wave, 0.5), 220)

## A tone written after the chip has run (a program writes its first note long after power-on) starts all the same: the counter of a held tone has been counting down.
snReset()
snRun(64 * 100)
setTone(0, 254)
setVolume(0, 0)
wave = run(snRate)
check("a tone written late still sounds", risings(wave, 0.5), 440)

snReset()
setTone(0, 1)
setVolume(0, 0)
wave = run(100)
checkNear("a register of 1 holds the output high", math.min(wave[1], wave[50], wave[100]), 1.0)
setTone(0, 0)
wave = run(100)
checkNear("so does 0", math.min(wave[1], wave[50], wave[100]), 1.0)

snReset()
setTone(0, 254)
wave = run(1000)
checkNear("a volume of 15 is silence", math.max(wave[1], wave[500], wave[1000]), 0.0)

## ── The volumes ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
for n = 0, 14 do
    checkNear("attenuation {n} is {n * 2} dB", SN_VOLUME[n + 1], math.pow(10, -n / 10))
end
check("15 is off", SN_VOLUME[16], 0.0)
snReset()
setTone(1, 1)
setVolume(1, 5)
wave = run(10)
checkNear("channel 1 at attenuation 5 holds its level", wave[5], SN_VOLUME[6])
setTone(2, 1)
setVolume(2, 0)
wave = run(10)
checkNear("channels add", wave[5], SN_VOLUME[6] + 1.0)

## ── The noise ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
## One tick at a time, as the data sheet has it: a counter that goes down, a flip when it reaches zero, a shift on each rise.
func modelNoise(register, ticks, tone2)
    var rate = register & 3
    var period = if rate == 3 then tone2 else (16 << rate)
    var white = (register & 4) <> 0
    var lfsr = 0x4000
    var count = 16                  ## the counter of a chip just reset goes on from there with the new period, from its next zero
    var bit = 0
    for t = 1, ticks do
        count -= 1
        if count <= 0 then
            count = period
            bit = bit ~ 1
            if bit == 1 then
                var feedback = lfsr & 1
                if white then
                    feedback = (lfsr ~ (lfsr >> 1)) & 1
                end
                lfsr = (lfsr >> 1) | (feedback << 14)
            end
        end
    end
    return lfsr
end

for register in [0, 1, 2, 4, 5, 6] do
    snReset()
    snPut(0xE0 | register)
    setVolume(3, 0)
    snRender(500)
    check("noise register {register}: the shift register after 2000 ticks", snLfsr, modelNoise(register, 2000, 0))
end
snReset()
setTone(2, 37)
snPut(0xE7)
snRender(500)
check("noise driven by the third tone counts down from its register", snLfsr, modelNoise(7, 2000, 37))

snReset()
snPut(0xE0)
check("a write to the noise register puts the shift register back to bit 14", snLfsr, 0x4000)
snRender(50)
snPut(0xE0)
check("and does it again", snLfsr, 0x4000)

## Periodic noise goes round its 15 bits: after 15 rises the shift register is where it began.
snReset()
snPut(0xE0)
snRender(15 * 32 // 4 + 1)
check("periodic noise repeats after 15 shifts", snLfsr, 0x4000)

## A channel that nobody hears goes on all the same: after any time its counters, its outputs and the shift register are what they would be if it were heard.
func stateAfter(periods, noise, volumes, lengths)
    snReset()
    snPut(0xE0 | noise)
    var made = 0
    for i, n in lengths do
        for channel, period in periods do
            setTone(channel - 1, period * i)
        end
        for channel, v in volumes do
            setVolume(channel - 1, v)
        end
        made += #run(n)
    end
    return "{snCount.join(",")} {snBit.join(",")} {snNoiseCount} {snNoiseBit} {snLfsr} {made}"
end

for periods in [[2, 3, 5], [40, 7, 255], [0, 0, 1]] do
    for noise = 0, 7 do
        var heard = stateAfter(periods, noise, [0, 0, 0, 0], [1, 2, 37, 400])
        for volumes in [[15, 0, 0, 0], [0, 15, 15, 0], [0, 0, 0, 15], [15, 15, 15, 15]] do
            check("tones {periods}, noise {noise}, volumes {volumes}: silent or not, the same state", stateAfter(periods, noise, volumes, [1, 2, 37, 400]), heard)
        end
    end
end

## White noise visits many states: after 15 shifts it is not back.
snReset()
snPut(0xE4)
snRender(15 * 32 // 4 + 1)
check("white noise does not repeat after 15", snLfsr <> 0x4000, true)

## ── What comes out ───────────────────────────────────────────────────────────────────────────────────────────────────────────────
snReset()
snWriteAt(0, 0x9F)
setTone(0, 1)
snWriteAt(640, 0x90)
snRun(1280)
check("two writes in time: the chip ran 20 samples", #snOut, 20)
checkNear("silence before the volume was lowered", snOut[5], 0.0)
checkNear("the level after", snOut[15], 1.0)
snRun(1280)
check("running to a cycle already reached does nothing", #snOut, 20)
snRun(1280 + 63)
check("less than a sample of time runs nothing", #snOut, 20)

snReset()
setTone(0, 1)
setVolume(0, 0)
snRender(30000)
var taken = snTake()
check("snTake hands over every sample", #taken, 30000)
check("and empties the queue", #snOut, 0)
checkNear("a level held for long is taken out by the coupling", taken[30000], 0.0)
check("the first samples are not: the step is heard", taken[2] > 0.2, true)

## ── A snapshot ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
snReset()
setTone(0, 200)
setVolume(0, 3)
snPut(0xE5)
snRender(321)
var kept = snState()
check("the state of the chip is valid", snStateValid(kept), true)
var before = run(100)
snReset()
snRestore(kept)
var after = run(100)
check("restored, the chip goes on as it would have", after.join(","), before.join(","))
check("a state with a volume out of range is refused", snStateValid({tone: kept.tone, vol: [16, 0, 0, 0], noise: 0, latch: 0, clock: 0, count: kept.count, bit: kept.bit, noiseCount: 1, noiseBit: 0, lfsr: 1, hpIn: 0.0, hpOut: 0.0}), false)
check("so is one that is not a map", snStateValid(nil), false)

print("sn76489: ALL GREEN")
