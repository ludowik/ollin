## The sound chip of the Game Boy, EMULATED: two square voices (the first with a frequency sweep), a voice that plays a 32-sample waveform and a noise voice, each with the
## length counter, the volume envelope and the DAC the chip gives it, run by a frame sequencer of 512 Hz. What comes out is a stream of samples of one mono channel.
##
## What the model assumes (README.md of the Game Boy says what is verified and what is not):
##  - the chip counts in T-states (4194304 a second). A square voice steps through its 8-position duty pattern every (2048 - frequency) * 4 T-states, the wave voice through its
##    32 samples every (2048 - frequency) * 2, the noise voice shifts its register every divisor * 2^shift (the divisor 8, then 16 * the code).
##  - the sequencer, which clocks the length counters at its even steps, the sweep at steps 2 and 6 and the envelopes at step 7, runs one step in 8192 T-states, from
##    the time the chip was powered; the real one is driven by bit 4 of the upper byte of DIV (a write to DIV that shifts it is not modelled).
##  - the chip is run in whole OUTPUT SAMPLES of 128 T-states (32768 a second): a sample is the mean of the voices' output over its 128 T-states, so a high tone does not
##    fold back as a lower one. A register write lands on the sample it falls in.
##  - the two sides of the stereo output are mixed into one: each side takes the voices NR51 sends to it at the volume of NR50, and the output is the mean of the two.
##
## What is not modelled: the stereo image, the wave RAM and register access rules of a voice that is playing as the DMG gives them to the byte (it reads 0xFF and its writes are
## lost), the delay of a trigger by a few T-states, and the zombie mode of the envelope.

import "keep.ol"
import "chipout.ol"

const APU_CYCLES_PER_SAMPLE = 128
const APU_STEP_SAMPLES = 64     ## the sequencer steps every 8192 T-states
const APU_RATE = 4194304 // APU_CYCLES_PER_SAMPLE
const APU_GAIN = 0.5
const APU_CUT_HZ = 20
const APU_POLE = math.exp(-math.TAU * APU_CUT_HZ / APU_RATE)

const DUTY = [[0, 0, 0, 0, 0, 0, 0, 1], [1, 0, 0, 0, 0, 0, 0, 1], [1, 0, 0, 0, 0, 1, 1, 1], [0, 1, 1, 1, 1, 1, 1, 0]]
## What a read of a register gives besides its value: the bits that cannot be read, FF10-FF26.
const READ_OR = [0x80, 0x3F, 0x00, 0xFF, 0xBF, 0xFF, 0x3F, 0x00, 0xFF, 0xBF, 0x7F, 0xFF, 0x9F, 0xFF, 0xBF, 0xFF, 0xFF, 0x00, 0x00, 0xBF, 0x00, 0x00, 0x70]

global apuRegs = [0].repeat(0x17)   ## what was written to FF10-FF26, by address - 0xFF10 + 1
global waveRam = [0].repeat(16)
global apuOn = false
global apuStep = 0              ## the step of the sequencer to be run next
global apuStepSample = 0        ## the samples run since the last step of the sequencer
global apuClock = 0             ## the time the chip has been run to, a multiple of the sample length
global apuOut = []              ## the output so far, a value for each sample
global apuHpIn = 0.0
global apuHpOut = 0.0

## The voices are 1 (square with sweep), 2 (square), 3 (wave) and 4 (noise); a list holds a value for each, indexed by the voice, so the few slots that mean nothing to a voice (the
## envelope of the wave voice, the frequency register and the position of the noise voice) stay zero.
global chOn = [false, false, false, false]
global chDac = [false, false, false, false]
global chLen = [0, 0, 0, 0]
global chLenEn = [false, false, false, false]
global chVol = [0, 0, 0, 0]     ## the volume the envelope has reached
global chEnvTimer = [0, 0, 0, 0]
global chFreq = [0, 0, 0, 0]
global chTimer = [0, 0, 0, 0]   ## T-states to the next step of the voice
global chPos = [0, 0, 0, 0]     ## the position in the duty pattern, in the wave
global swShadow = 0
global swTimer = 0
global swEnabled = false
global swNegUsed = false        ## a calculation of the sweep has gone down since the voice was triggered: leaving that mode then stops the voice
global lfsr = 0x7FFF

func apuReg(a)
    return apuRegs[a - 0xFF10 + 1]
end

## ── The voices ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func squarePeriod(ch)
    return (2048 - chFreq[ch]) * 4
end

func noisePeriod()
    var r = apuReg(0xFF22)
    var divisor = (r & 7) == 0 and 8 or (r & 7) * 16
    return divisor << (r >> 4)
end

func chPeriod(ch)
    if ch == 3 then
        return (2048 - chFreq[3]) * 2
    elseif ch == 4 then
        return noisePeriod()
    end
    return squarePeriod(ch)
end

## The register of the envelope of a voice (NR12, NR22, NR42) and the one of the length counter's maximum.
func envReg(ch)
    return apuReg(ch == 1 and 0xFF12 or (ch == 2 and 0xFF17 or 0xFF21))
end

func lenMax(ch)
    return ch == 3 and 256 or 64
end

## A period of 0 counts as 8, for the envelope and the sweep.
func periodOr8(p)
    return p == 0 and 8 or p
end

func envPeriodOf(ch)
    return periodOr8(envReg(ch) & 7)
end

## The frequency the sweep would move to.
func sweepTarget()
    var nr10 = apuReg(0xFF10)
    var d = swShadow >> (nr10 & 7)
    if (nr10 & 8) <> 0 then
        swNegUsed = true
        return swShadow - d
    end
    return swShadow + d
end

## The sweep moves the frequency of the first voice, and the registers that hold it follow.
func setSweepFreq(f)
    chFreq[1] = f
    apuRegs[0xFF13 - 0xFF10 + 1] = f & 0xFF
    apuRegs[0xFF14 - 0xFF10 + 1] = (apuReg(0xFF14) & 0xF8) | (f >> 8)
end

func trigger(ch)
    if chDac[ch] then
        chOn[ch] = true
    end
    if chLen[ch] == 0 then
        chLen[ch] = lenMax(ch)
        if chLenEn[ch] and (apuStep & 1) == 1 then
            chLen[ch] -= 1
        end
    end
    chTimer[ch] = chPeriod(ch)
    if ch <> 3 then
        chVol[ch] = envReg(ch) >> 4
        chEnvTimer[ch] = envPeriodOf(ch)
    end
    if ch == 4 then
        lfsr = 0x7FFF
    elseif ch == 3 then
        chPos[3] = 0
    elseif ch == 1 then
        var nr10 = apuReg(0xFF10)
        swShadow = chFreq[1]
        swNegUsed = false
        var period = (nr10 >> 4) & 7
        swTimer = periodOr8(period)
        swEnabled = period <> 0 or (nr10 & 7) <> 0
        if (nr10 & 7) <> 0 and sweepTarget() > 2047 then
            chOn[1] = false
        end
    end
end

## ── The sequencer ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

func clockLengths()
    for ch = 1, 4 do
        if chLenEn[ch] and chLen[ch] > 0 then
            chLen[ch] -= 1
            if chLen[ch] == 0 then
                chOn[ch] = false
            end
        end
    end
end

func clockSweep()
    swTimer -= 1
    if swTimer > 0 then
        return
    end
    var period = (apuReg(0xFF10) >> 4) & 7
    swTimer = periodOr8(period)
    if swEnabled and period <> 0 then
        var f = sweepTarget()
        if f > 2047 then
            chOn[1] = false
        elseif (apuReg(0xFF10) & 7) <> 0 then
            swShadow = f
            setSweepFreq(f)
            if sweepTarget() > 2047 then
                chOn[1] = false
            end
        end
    end
end

func clockEnvelopes()
    for ch = 1, 4 do
        if ch <> 3 and chOn[ch] then
            var nr = envReg(ch)
            var period = nr & 7
            if period <> 0 then
                chEnvTimer[ch] -= 1
                if chEnvTimer[ch] <= 0 then
                    chEnvTimer[ch] = periodOr8(period)
                    if (nr & 8) <> 0 then
                        if chVol[ch] < 15 then
                            chVol[ch] += 1
                        end
                    elseif chVol[ch] > 0 then
                        chVol[ch] -= 1
                    end
                end
            end
        end
    end
end

func sequencerStep()
    if (apuStep & 1) == 0 then
        clockLengths()
    end
    if apuStep == 2 or apuStep == 6 then
        clockSweep()
    elseif apuStep == 7 then
        clockEnvelopes()
    end
    apuStep = (apuStep + 1) & 7
end

## ── The samples ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The level of a voice (0-15) as it stands.
func levelOf(ch)
    if not chOn[ch] then
        return 0
    end
    if ch <= 2 then
        return DUTY[(apuReg(ch == 1 and 0xFF11 or 0xFF16) >> 6) + 1][chPos[ch] + 1] * chVol[ch]
    end
    if ch == 3 then
        var code = (apuReg(0xFF1C) >> 5) & 3
        if code == 0 then
            return 0
        end
        var b = waveRam[(chPos[3] >> 1) + 1]
        var s = b & 15
        if (chPos[3] & 1) == 0 then
            s = b >> 4
        end
        return s >> (code - 1)
    end
    return (lfsr & 1) == 0 and chVol[4] or 0
end

## Moves a square or the wave voice on by `n` T-states and gives the mean of its level over them (the noise voice has `advanceNoise`).
func advanceVoice(ch, n)
    if not chOn[ch] then
        return 0.0
    end
    var timer = chTimer[ch]
    if timer > n then
        chTimer[ch] = timer - n
        return levelOf(ch)
    end
    var acc = 0.0
    var left = n
    var period = chPeriod(ch)
    while left > 0 do
        var dt = math.min(left, timer)
        acc += levelOf(ch) * dt
        left -= dt
        timer -= dt
        if timer <= 0 then
            timer = period
            if ch == 3 then
                chPos[3] = (chPos[3] + 1) & 31
            else
                chPos[ch] = (chPos[ch] + 1) & 7
            end
        end
    end
    chTimer[ch] = timer
    return acc / n
end

## The noise voice moved on by `n` T-states: the mean of its level over them. The same walk as `advanceVoice`, with what does not change over `n` read once and the level
## worked out inline (the shifting register steps thousands of times a frame at the shortest periods, which makes this the dearest of the voices).
func advanceNoise(n)
    var r = apuRegs[0x13]
    var divisor = (r & 7) * 16
    if divisor == 0 then
        divisor = 8
    end
    var period = divisor << (r >> 4)
    var stepping = (r >> 4) < 14
    var narrow = (r & 8) <> 0
    var timer = chTimer[4]
    var state = lfsr
    var zero = 0
    var left = n
    while left > 0 do
        var dt = math.min(left, timer)
        if (state & 1) == 0 then
            zero += dt
        end
        left -= dt
        timer -= dt
        if timer <= 0 then
            timer = period
            if stepping then
                var x = (state & 1) ~ ((state >> 1) & 1)
                state = (state >> 1) | (x << 14)
                if narrow then
                    state = (state & 0x7FBF) | (x << 6)
                end
            end
        end
    end
    lfsr = state
    chTimer[4] = timer
    return chVol[4] * zero / n
end

func mixSample()
    var nr50 = apuRegs[0x15]
    var nr51 = apuRegs[0x16]
    var left = 0.0
    var right = 0.0
    for ch = 1, 4 do
        if chOn[ch] then
            var v = 0.0
            if ch == 4 then
                v = advanceNoise(APU_CYCLES_PER_SAMPLE)
            else
                v = advanceVoice(ch, APU_CYCLES_PER_SAMPLE)
            end
            if v <> 0.0 then
                if (nr51 & (0x10 << (ch - 1))) <> 0 then
                    left += v
                end
                if (nr51 & (1 << (ch - 1))) <> 0 then
                    right += v
                end
            end
        end
    end
    left = left * (((nr50 >> 4) & 7) + 1) / 8
    right = right * ((nr50 & 7) + 1) / 8
    return (left + right) / 120
end

## Runs the chip up to the time `t` (T-states of the machine): the whole samples that have gone by since the last call.
func apuRun(t)
    var n = (t - apuClock) // APU_CYCLES_PER_SAMPLE
    if n <= 0 then
        return
    end
    if #apuOut > APU_RATE then
        apuOut = []
    end
    var seq = apuStepSample
    var out = apuOut
    for s = 1, n do
        if apuOn then
            seq += 1
            if seq == APU_STEP_SAMPLES then
                seq = 0
                sequencerStep()
            end
            out.push(mixSample())
        else
            out.push(0.0)
        end
    end
    apuStepSample = seq
    apuClock += n * APU_CYCLES_PER_SAMPLE
end

## ── The registers ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

func apuPower(on)
    if not on then
        apuRegs = [0].repeat(0x17)
        for ch = 1, 4 do
            chOn[ch] = false
            chDac[ch] = false
            chLenEn[ch] = false
            chVol[ch] = 0
            chFreq[ch] = 0
        end
        swEnabled = false
        swNegUsed = false
    else
        apuStep = 0
        apuStepSample = 0
    end
    apuOn = on
end

func apuRead(a)
    if a >= 0xFF30 and a <= 0xFF3F then
        return waveRam[a - 0xFF30 + 1]
    end
    if a > 0xFF26 or a < 0xFF10 then
        return 0xFF
    end
    if a == 0xFF26 then
        var v = 0x70
        if apuOn then
            v = v | 0x80
        end
        for ch = 1, 4 do
            if chOn[ch] then
                v = v | (1 << (ch - 1))
            end
        end
        return v
    end
    return apuReg(a) | READ_OR[a - 0xFF10 + 1]
end

## What a write to the length register of a voice loads, which the chip accepts even while it is off.
func loadLength(ch, v)
    chLen[ch] = lenMax(ch) - (ch == 3 and v or (v & 0x3F))
end

## A write to a register of the voice `ch` (NRx0-NRx4 at `a`).
func voiceWrite(ch, k, v)
    if k == 0 and ch == 1 and (v & 8) == 0 and swNegUsed then
        chOn[1] = false
    end
    if k == 1 then
        loadLength(ch, v)
    elseif k == 2 and ch <> 3 then
        chDac[ch] = (v & 0xF8) <> 0
        if not chDac[ch] then
            chOn[ch] = false
        end
    elseif k == 0 and ch == 3 then
        chDac[3] = (v & 0x80) <> 0
        if not chDac[3] then
            chOn[3] = false
        end
    elseif k == 3 then
        chFreq[ch] = (chFreq[ch] & 0x700) | v
    elseif k == 4 then
        var wasEnabled = chLenEn[ch]
        chLenEn[ch] = (v & 0x40) <> 0
        chFreq[ch] = (chFreq[ch] & 0xFF) | ((v & 7) << 8)
        if chLenEn[ch] and not wasEnabled and (apuStep & 1) == 1 and chLen[ch] > 0 then
            chLen[ch] -= 1
            if chLen[ch] == 0 and (v & 0x80) == 0 then
                chOn[ch] = false
            end
        end
        if (v & 0x80) <> 0 then
            trigger(ch)
        end
    end
end

## The chip has been run up to the time of the write by the caller (`apuRun`).
func apuWrite(a, v)
    v = v & 0xFF
    if a >= 0xFF30 then
        if a <= 0xFF3F then
            waveRam[a - 0xFF30 + 1] = v
        end
        return
    end
    if a > 0xFF26 then
        return
    end
    if a == 0xFF26 then
        var on = (v & 0x80) <> 0
        if on <> apuOn then
            apuPower(on)
        end
        return
    end
    if not apuOn then
        if a == 0xFF11 then
            loadLength(1, v)
        elseif a == 0xFF16 then
            loadLength(2, v)
        elseif a == 0xFF1B then
            loadLength(3, v)
        elseif a == 0xFF20 then
            loadLength(4, v)
        end
        return
    end
    apuRegs[a - 0xFF10 + 1] = v
    if a >= 0xFF10 and a <= 0xFF14 then
        voiceWrite(1, a - 0xFF10, v)
    elseif a >= 0xFF16 and a <= 0xFF19 then
        voiceWrite(2, a - 0xFF15, v)
    elseif a >= 0xFF1A and a <= 0xFF1E then
        voiceWrite(3, a - 0xFF1A, v)
    elseif a >= 0xFF20 and a <= 0xFF23 then
        voiceWrite(4, a - 0xFF1F, v)
    end
end

## ── The samples for the engine ─────────────────────────────────────────────────────────────────────────────────────────────────

func apuDiscard()
    apuOut = []
end

func apuTake()
    var samples = apuOut
    apuOut = []
    apuHpIn, apuHpOut = highPassScale(samples, apuHpIn, apuHpOut, APU_POLE, APU_GAIN)
    return samples
end

func apuFeed(stream)
    chipFeed(stream, APU_RATE, apuTake, apuDiscard)
end

func apuReset()
    apuPower(false)
    apuStep = 0
    apuStepSample = 0
    waveRam = [0].repeat(16)
    apuClock = 0
    apuOut = []
    apuHpIn = 0.0
    apuHpOut = 0.0
    chLen = [0, 0, 0, 0]
    chEnvTimer = [0, 0, 0, 0]
    chTimer = [0, 0, 0, 0]
    chPos = [0, 0, 0, 0]
    swShadow = 0
    swTimer = 0
    lfsr = 0x7FFF
end

## The registers as the boot ROM leaves them: the chip on, the voices off, and the sound the boot made left in the registers it wrote.
func apuBoot()
    apuOn = true
    var boot = {[0xFF10]: 0x80, [0xFF11]: 0xBF, [0xFF12]: 0xF3, [0xFF14]: 0xBF, [0xFF16]: 0x3F, [0xFF19]: 0xBF, [0xFF1A]: 0x7F, [0xFF1B]: 0xFF, [0xFF1C]: 0x9F, [0xFF1E]: 0xBF,
        [0xFF20]: 0xFF, [0xFF23]: 0xBF, [0xFF24]: 0x77, [0xFF25]: 0xF3}
    for a, v in boot do
        apuRegs[a - 0xFF10 + 1] = v
    end
    chDac[1] = true
end

## ── The state, for a snapshot of the machine ───────────────────────────────────────────────────────────────────────────────────

## The chip as it is. What was made of the sound so far (`apuOut`) is not part of it.
func apuState()
    return {regs: apuRegs.copy(), wave: waveRam.copy(), on: apuOn, step: apuStep, stepSample: apuStepSample, clock: apuClock, hpIn: apuHpIn, hpOut: apuHpOut, voices: chOn.copy(),
        dac: chDac.copy(), len: chLen.copy(), lenEn: chLenEn.copy(), vol: chVol.copy(), env: chEnvTimer.copy(), freq: chFreq.copy(), timer: chTimer.copy(), pos: chPos.copy(),
        swShadow: swShadow, swTimer: swTimer, swEnabled: swEnabled, swNegUsed: swNegUsed, lfsr: lfsr}
end

func apuStateValid(s)
    return isShaped(s, ["on", "swEnabled", "swNegUsed"], {step: [0, 7], stepSample: [0, APU_STEP_SAMPLES - 1], clock: [0, 1 << 60], swShadow: [0, 4095], swTimer: [0, 8], lfsr: [1, 0x7FFF]},
        {hpIn: [-1000, 1000], hpOut: [-1000, 1000]}) and isBytes(s.regs, 0x17) and isBytes(s.wave, 16) and isArrayOf(s.voices, 4, 4, isBool) and isArrayOf(s.dac, 4, 4, isBool)
        and isArrayOf(s.lenEn, 4, 4, isBool) and isWholes(s.len, 4, 0, 256) and isWholes(s.vol, 4, 0, 15) and isWholes(s.env, 4, 0, 8) and isWholes(s.freq, 4, 0, 2047)
        and isWholes(s.timer, 4, 0, 1 << 22) and isWholes(s.pos, 4, 0, 31)
        and s.pos[1] <= 7 and s.pos[2] <= 7
end

func apuRestore(s)
    apuRegs = s.regs.copy()
    waveRam = s.wave.copy()
    apuOn = s.on
    apuStep = s.step
    apuStepSample = s.stepSample
    apuClock = s.clock
    apuOut = []
    apuHpIn = s.hpIn
    apuHpOut = s.hpOut
    chOn = s.voices.copy()
    chDac = s.dac.copy()
    chLen = s.len.copy()
    chLenEn = s.lenEn.copy()
    chVol = s.vol.copy()
    chEnvTimer = s.env.copy()
    chFreq = s.freq.copy()
    chTimer = s.timer.copy()
    chPos = s.pos.copy()
    swShadow = s.swShadow
    swTimer = s.swTimer
    swEnabled = s.swEnabled
    swNegUsed = s.swNegUsed
    lfsr = s.lfsr
end
