## The sound chip of the ColecoVision (and of the SG-1000, the BBC Micro and many arcade games), a Texas Instruments SN76489, EMULATED: its latch and data
## bytes, its three tone counters, its noise shift register and its four attenuators run as the chip's data sheet and the SMS Power description of it say, and what
## comes out is a stream of samples. A write reaches the chip at the console cycle it happened at, so the music and the game stay in step.
##
## What the model assumes (README.md of the ColecoVision says what is verified and what is not):
##  - the chip counts at the console clock divided by 16. Each of the three tone counters goes down by one at each tick; when it reaches zero it is loaded with its 10-bit
##    register and its output flips, so a tone is clock / (32 * register) hertz (440.4 Hz for 254 at 3.579545 MHz). A register of 0 or 1 holds the output at 1: that is how
##    a program makes the chip play samples.
##  - a byte with bit 7 set latches a register (bits 6-5 the channel, bit 4 volume or tone) and gives its low 4 bits; a byte with bit 7 clear gives the high 6 bits of a
##    latched tone register, or the low bits of a latched volume or noise register. The latch is never cleared by data.
##  - the noise register has 3 bits: bit 2 picks white noise (set) or periodic noise, bits 1-0 the rate (a counter of 16, 32 or 64 ticks, or the third tone's register).
##    Its output flips each time the counter reaches zero, and the shift register moves on each rise. The shift register is 15 bits wide on this machine: white noise
##    feeds back the exclusive or of bits 0 and 1 into bit 14, periodic noise feeds back bit 0 alone, and a write to the noise register puts the register back to
##    bit 14 alone. The noise is its bit 0.
##  - a volume register is an attenuation of 2 dB a step, 0 being full and 15 silent.
##  - the four channels are summed (each a level of 0 or the volume), then a capacitor that couples the amplifier removes what is low, as in lib/psg.ol (the cut is
##    the machine's to give, `snSetClock`). The loudspeaker is not modelled; the level is scaled by SN_GAIN into [-1;1].
##
## The chip is run in whole OUTPUT SAMPLES of 64 console cycles (four ticks): a sample is the mean of the chip's output over its four ticks, a box filter that keeps a
## high tone from folding back as a lower one. A write lands on the sample it falls in.

import "keep.ol"
import "chipout.ol"

const SN_CYCLES_PER_TICK = 16
const SN_TICKS_PER_SAMPLE = 4
const SN_CYCLES_PER_SAMPLE = SN_CYCLES_PER_TICK * SN_TICKS_PER_SAMPLE
const SN_GAIN = 1 / 4           ## four channels at full level sum to 4
const SN_FAR = 1 << 40           ## a counter that never reaches zero: a tone held at 1

## What the machine gives with `snSetClock`, before anything else.
global snRate = 0               ## output samples a second
global snHighPass = 0.0         ## the pole of the high pass, per sample

## Tells the chip the frequency of the console clock `hz` and the cut `cutHz` of the capacitor that couples its output.
func snSetClock(hz, cutHz)
    snRate = hz // SN_CYCLES_PER_SAMPLE
    snHighPass = math.exp(-math.TAU * cutHz / snRate)
end

## The 16 attenuations, 2 dB a step: 10^(-n / 10), the last one silent.
const SN_VOLUME = [1.0, 0.7943282347242815, 0.6309573444801932, 0.5011872336272722, 0.3981071705534972, 0.31622776601683794, 0.251188643150958,
                   0.19952623149688795, 0.15848931924611134, 0.12589254117941673, 0.1, 0.07943282347242814, 0.06309573444801933, 0.05011872336272722,
                   0.039810717055349734, 0.0]

global snTone = [0, 0, 0]       ## the three 10-bit registers
global snVol = [15, 15, 15, 15] ## the four attenuations
global snNoise = 0              ## the 3-bit noise register
global snLatch = 0              ## the register the next data byte goes to: 0-2 the tones, 3 the noise, 4-7 the volumes (4 + channel)
global snClock = 0              ## the console cycle the chip has been run to, a multiple of the sample length
global snOut = []               ## the raw output so far, one value per sample

## The running state: the counters (ticks left before the flip), the outputs, the shift register and what the noise counts down from.
global snCount = [1, 1, 1]
global snBit = [1, 1, 1]
global snNoiseCount = 1
global snNoiseBit = 0
global snLfsr = 0x4000
global snHpIn = 0.0
global snHpOut = 0.0

func snReset()
    snTone = [0, 0, 0]
    snVol = [15, 15, 15, 15]
    snNoise = 0
    snLatch = 0
    snClock = 0
    snOut = []
    snCount = [SN_FAR, SN_FAR, SN_FAR]
    snBit = [1, 1, 1]
    snNoiseCount = 16
    snNoiseBit = 0
    snLfsr = 0x4000
    snHpIn = 0.0
    snHpOut = 0.0
end

## What the noise counts down from, given its register: 16, 32 or 64 ticks, or the third tone's register.
func snNoisePeriod()
    var rate = snNoise & 3
    if rate == 3 then
        return math.max(snTone[3], 1)
    end
    return 16 << rate
end

## A byte written to the chip: a latch byte names the register and gives the low 4 bits of a tone, a data byte the high 6; a smaller register is written whole by either.
func snPut(v)
    var latch = (v & 0x80) <> 0
    if latch then
        snLatch = ((v >> 5) & 3) | ((v & 0x10) >> 2)
    end
    if snLatch < 3 then
        var tone = snTone[snLatch + 1]
        if latch then
            tone = (tone & 0x3F0) | (v & 15)
        else
            tone = ((v & 0x3F) << 4) | (tone & 15)
        end
        snSetTone(snLatch + 1, tone)
    elseif snLatch == 3 then
        ## The shift register goes back to its first state; the counter goes on from where it is, with the new period from its next zero.
        snNoise = v & 7
        snLfsr = 0x4000
    else
        snVol[snLatch - 3] = v & 15
    end
end

## A tone register changes: a period of 0 or 1 holds the output at 1; otherwise the counter, if it was held, starts from the new value.
func snSetTone(n, value)
    snTone[n] = value
    if value <= 1 then
        snBit[n] = 1
        snCount[n] = SN_FAR
    elseif snCount[n] > SN_FAR // 2 then
        snCount[n] = value
    end
end

## A counter that goes down from `period`, `ticks` ticks later: what is left of it and how many times it came to zero.
func snSkip(count, period, ticks)
    if ticks < count then
        return count - ticks, 0
    end
    var over = ticks - math.max(count, 1)
    return period - over % period, 1 + over // period
end

func snSkipTone(count, bit, period, ticks)
    var left, turns = snSkip(count, period, ticks)
    return left, bit ~ (turns & 1)
end

func snSkipNoise(count, bit, lfsr, period, white, ticks)
    var left, turns = snSkip(count, period, ticks)
    var rises = (turns + 1 - bit) // 2
    if white then
        for i = 1, rises do
            lfsr = (lfsr >> 1) | (((lfsr ~ (lfsr >> 1)) & 1) << 14)
        end
    else
        for i = 1, rises do
            lfsr = (lfsr >> 1) | ((lfsr & 1) << 14)
        end
    end
    return left, bit ~ (turns & 1), lfsr
end

## Runs `n` output samples with the registers as they are, and appends them to snOut. The state is taken into locals and given back at the end: this loop is the hot
## code of the chip. A sample with no event in it (no counter reaches zero) costs one comparison per counter and adds the same level four times; one with an event is
## run tick by tick.
func snRender(n)
    var vol = SN_VOLUME
    var l0 = vol[snVol[1] + 1]
    var l1 = vol[snVol[2] + 1]
    var l2 = vol[snVol[3] + 1]
    var l3 = vol[snVol[4] + 1]
    var r0 = snTone[1]
    var r1 = snTone[2]
    var r2 = snTone[3]
    var c0 = snCount[1]
    var c1 = snCount[2]
    var c2 = snCount[3]
    var b0 = snBit[1]
    var b1 = snBit[2]
    var b2 = snBit[3]
    var nc = snNoiseCount
    var nb = snNoiseBit
    var lfsr = snLfsr
    var white = (snNoise & 4) <> 0
    var np = snNoisePeriod()
    var out = snOut
    ## A silent tone is moved on in one go: its flips would make an event in samples where nothing is heard.
    var after0, after1, after2 = nil, nil, nil
    var ticks = 4 * n
    if l0 == 0 and r0 > 1 then
        after0, b0 = snSkipTone(c0, b0, r0, ticks)
        c0 = SN_FAR
    end
    if l1 == 0 and r1 > 1 then
        after1, b1 = snSkipTone(c1, b1, r1, ticks)
        c1 = SN_FAR
    end
    if l2 == 0 and r2 > 1 then
        after2, b2 = snSkipTone(c2, b2, r2, ticks)
        c2 = SN_FAR
    end
    var afterN = nil
    if l3 == 0 then
        afterN, nb, lfsr = snSkipNoise(nc, nb, lfsr, np, white, ticks)
        nc = SN_FAR
    end
    if l0 + l1 + l2 + l3 == 0 then
        for s = 1, n do
            out.push(0.0)
        end
        c0 -= ticks
        c1 -= ticks
        c2 -= ticks
        n = 0
    end
    for s = 1, n do
        var amp = 0.0
        if c0 > 4 and c1 > 4 and c2 > 4 and nc > 4 then
            c0 -= 4
            c1 -= 4
            c2 -= 4
            nc -= 4
            amp = b0 * l0 + b1 * l1 + b2 * l2 + (lfsr & 1) * l3
        else
            var acc = 0.0
            for k = 1, 4 do
                c0 -= 1
                if c0 <= 0 then
                    if r0 <= 1 then
                        c0 = SN_FAR
                    else
                        c0 = r0
                        b0 = b0 ~ 1
                    end
                end
                c1 -= 1
                if c1 <= 0 then
                    if r1 <= 1 then
                        c1 = SN_FAR
                    else
                        c1 = r1
                        b1 = b1 ~ 1
                    end
                end
                c2 -= 1
                if c2 <= 0 then
                    if r2 <= 1 then
                        c2 = SN_FAR
                    else
                        c2 = r2
                        b2 = b2 ~ 1
                    end
                end
                nc -= 1
                if nc <= 0 then
                    nc = np
                    nb = nb ~ 1
                    if nb == 1 then
                        if white then
                            lfsr = (lfsr >> 1) | (((lfsr ~ (lfsr >> 1)) & 1) << 14)
                        else
                            lfsr = (lfsr >> 1) | ((lfsr & 1) << 14)
                        end
                    end
                end
                acc += b0 * l0 + b1 * l1 + b2 * l2 + (lfsr & 1) * l3
            end
            amp = acc / 4
        end
        out.push(amp)
    end
    snCount = [after0 or c0, after1 or c1, after2 or c2]
    snBit = [b0, b1, b2]
    snNoiseCount = afterN or nc
    snNoiseBit = nb
    snLfsr = lfsr
end

## Runs the chip up to console cycle `cycle`: the whole samples that have gone by since the last call.
func snRun(cycle)
    var n = (cycle - snClock) // SN_CYCLES_PER_SAMPLE
    if n > 0 then
        snRender(n)
        snClock += n * SN_CYCLES_PER_SAMPLE
    end
end

## A write at console cycle `cycle`: the chip first runs up to it, so the change starts at the right sample.
func snWriteAt(cycle, v)
    snRun(cycle)
    snPut(v)
end

## Forgets the samples produced since the last call, for a host that is not playing them: nothing is filtered or scaled.
func snDiscard()
    snOut = []
end

## The samples produced since the last call, ready for a stream at snRate: what is below the coupling's cut removed and the level scaled into [-1;1].
func snTake()
    var samples = snOut
    snOut = []
    snHpIn, snHpOut = highPassScale(samples, snHpIn, snHpOut, snHighPass, SN_GAIN)
    return samples
end

## Once a frame: the samples the chip has made go to `stream` (an engine `sound.stream` at snRate) if the device plays and the stream is not full.
func snFeed(stream)
    chipFeed(stream, snRate, snTake, snDiscard)
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────

## The chip as it is. What was made of the sound so far (`snOut`) is not part of it.
func snState()
    return {tone: snTone.copy(), vol: snVol.copy(), noise: snNoise, latch: snLatch, clock: snClock, count: snCount.copy(), bit: snBit.copy(), noiseCount: snNoiseCount,
            noiseBit: snNoiseBit, lfsr: snLfsr, hpIn: snHpIn, hpOut: snHpOut}
end

## Whether the state `s` (valid) is in step with a machine whose clock is at `cycle`: the chip is run up to it at the end of every image, to less than a sample.
func snInStep(s, cycle)
    return isWhole(cycle - s.clock, 0, SN_CYCLES_PER_SAMPLE - 1)
end

## Whether `s` is what `snState` gives, as far as a program can tell.
func snStateValid(s)
    return isShaped(s, [], {noise: [0, 7], latch: [0, 7], clock: [0, 1 << 60], noiseCount: [1, SN_FAR], noiseBit: [0, 1], lfsr: [0, 0x7FFF]}, {hpIn: [-1000, 1000], hpOut: [-1000, 1000]})
        and isWholes(s.tone, 3, 0, 1023) and isWholes(s.vol, 4, 0, 15) and isWholes(s.count, 3, -4, SN_FAR) and isWholes(s.bit, 3, 0, 1)
end

func snRestore(s)
    snTone = s.tone.copy()
    snVol = s.vol.copy()
    snNoise = s.noise
    snLatch = s.latch
    snClock = s.clock
    snOut = []
    snCount = s.count.copy()
    snBit = s.bit.copy()
    snNoiseCount = s.noiseCount
    snNoiseBit = s.noiseBit
    snLfsr = s.lfsr
    snHpIn = s.hpIn
    snHpOut = s.hpOut
end

snReset()
