## The sound chip of the Vectrex and of the Oric, a General Instrument AY-3-8912, EMULATED: its registers, its three tone counters, its noise shift
## register, its envelope and its mixer run as the chip's datasheet describes them, and what comes out is a stream of samples, not a
## call to something that merely sounds alike. A write reaches the chip at the console cycle it happened at, so the music and the
## game stay in step.
##
## Checked against the General Instrument data manual and MAME's source; README.md says what is verified and what is not. What the model
## assumes:
##  - the chip's counters tick every 8 console cycles. A tone toggles when its counter reaches its period (the 12 bits of registers
##    0-1, 2-3, 4-5; a period of 0 acts as 1), so a tone is console clock / (16 * period) hertz. The noise shift register and the
##    envelope count every other tick: a shift every `noise period` of those, an envelope step every `envelope period`.
##  - the noise is a 17-bit shift register whose input is bit 0 XOR bit 3, starting from 1, and the noise level is its bit 0.
##  - a channel plays when (its tone OR its tone is disabled) AND (the noise OR the noise is disabled): with both disabled it plays a
##    constant, which is how a program makes the chip play samples. Its level is a 4-bit volume, or the envelope when bit 4 is set.
##  - the envelope has 16 steps. Register 13 picks one of ten shapes and restarts it; at each end of a ramp it holds, repeats or
##    reverses, and the extreme level is played twice when it reverses (the counter has 16 values each way).
##  - the 16 volume levels are the table PSG_DAC, the nominal steps of 3 dB of the data manual.
##  - the output of the three channels is summed, then a capacitor that couples the amplifier removes what is low: a first-order high pass
##    whose cut the machine sets (psgSetClock; the Vectrex's is 90 Hz, from the 220 uF into 8 ohms of the service manual's power board
##    schematic). The rest of the path (the volume control, the amplifier's own response, the speaker) is not modelled; the level is scaled
##    by PSG_GAIN into [-1;1].
##
## The chip is run in whole OUTPUT SAMPLES of 32 console cycles (psgRate: 46,875 a second for a console clocked at 1.5 MHz, 31,250 at 1 MHz): a
## sample is the mean of the chip's output over its four ticks, a box filter that keeps a high tone from folding back as a lower one. A write
## lands on the sample it falls in, a quantisation of 21 microseconds at 1.5 MHz.
##
## The chip is clocked by the console's processor clock on both machines, so it counts in console cycles; what a machine tells the chip is
## that clock's frequency in hertz, for the rate of the samples and for the cut of the high pass. Until it does, the Vectrex's apply.

import "keep.ol"
import "chipout.ol"

const PSG_CYCLES_PER_SAMPLE = 32
const PSG_GAIN = 1 / 3          ## the sum of three channels at full level is 3: scaled so that the step it makes when the coupling sees it first is 1

global psgRate = nil            ## output samples a second (psgSetClock)
global psgHighPass = 0.0        ## the pole of the high pass, per sample

## Tells the chip the frequency of the console clock `hz` and the cut `cutHz` of the capacitor that couples its output.
func psgSetClock(hz, cutHz)
    psgRate = hz // PSG_CYCLES_PER_SAMPLE
    psgHighPass = math.exp(-math.TAU * cutHz / psgRate)
end

## The 16 volume levels: steps of 3 dB, 2^((level - 15) / 2) with level 0 silent, as figure 9 of the data manual draws them (1 V, 0.707, 0.5,
## 0.354, 0.25, 0.177, 0.125...). A real chip's converter is not exactly this: it is the nominal curve, not a measurement.
const PSG_DAC = [0.0, 0.0078125, 0.011048543456039805, 0.015625, 0.022097086912079608, 0.03125, 0.04419417382415922, 0.0625,
                 0.08838834764831845, 0.125, 0.1767766952966369, 0.25, 0.35355339059327373, 0.5, 0.7071067811865476, 1.0]

const NEVER_COUNTED = 1 << 60   ## the period of a counter that is not followed
const PSG_REG_MIXER = 7
const PSG_REG_ENV_SHAPE = 13
const PSG_REG_PORT_A = 14

global psgRegs = [0].repeat(16)
global psgClock = 0             ## the console cycle the chip has been run to, a multiple of the sample length
global psgOut = []              ## the raw output so far, one value per sample, 0 to 3

## What the registers say, worked out once per write: the periods (a 0 counts as 1), the disables of the mixer, the fixed levels.
global psgPeriodA = 1
global psgPeriodB = 1
global psgPeriodC = 1
global psgNoisePeriod = 1
global psgEnvPeriod = 1

## The chip's running state.
global psgCountA = 0
global psgCountB = 0
global psgCountC = 0
global psgToneA = 0
global psgToneB = 0
global psgToneC = 0
global psgNoiseCount = 0
global psgLfsr = 1
global psgEnvCount = 0
global psgEnvStep = 15          ## counts 15 to 0 within a ramp; the level is this step XOR psgEnvAttack
global psgEnvAttack = 0         ## 15 while the ramp goes up, 0 while it goes down
global psgEnvAlt = false
global psgEnvHold = false
global psgEnvHolding = false

## The high pass of psgTake.
global psgHpIn = 0.0
global psgHpOut = 0.0

## The chip's bus, as the VIA's pins drive it: the register number latched, and the bus state the last write to port B asked for.
global psgLatch = 0
global psgBus = 0

func psgReset()
    psgLatch = 0
    psgBus = 0
    psgRegs = [0].repeat(16)
    psgClock = 0
    psgOut = []
    psgCountA = 0
    psgCountB = 0
    psgCountC = 0
    psgToneA = 0
    psgToneB = 0
    psgToneC = 0
    psgNoiseCount = 0
    psgLfsr = 1
    psgEnvCount = 0
    psgEnvStep = 15
    psgEnvAttack = 0
    psgEnvAlt = false
    psgEnvHold = false
    psgEnvHolding = false
    psgHpIn = 0.0
    psgHpOut = 0.0
    psgDerive()
end

func psgPeriodOf(v)
    if v == 0 then
        return 1
    end
    return v
end

func psgDerive()
    psgPeriodA = psgPeriodOf(psgRegs[1] | ((psgRegs[2] & 0x0F) << 8))
    psgPeriodB = psgPeriodOf(psgRegs[3] | ((psgRegs[4] & 0x0F) << 8))
    psgPeriodC = psgPeriodOf(psgRegs[5] | ((psgRegs[6] & 0x0F) << 8))
    psgNoisePeriod = psgPeriodOf(psgRegs[7] & 0x1F)
    psgEnvPeriod = psgPeriodOf(psgRegs[12] | (psgRegs[13] << 8))
end

## The level the envelope is at, 0 to 15.
func psgEnvLevel()
    return psgEnvStep ~ psgEnvAttack
end

## Register 13: the shape restarts at every write, even a repeated one.
func psgStartEnvelope(shape)
    psgEnvAttack = if (shape & 4) <> 0 then 15 else 0
    if (shape & 8) == 0 then
        ## Continue off: a single ramp, then the level stays at 0 (it stays where the ramp ends, and a ramp up ends high, so it falls back)
        psgEnvHold = true
        psgEnvAlt = psgEnvAttack <> 0
    else
        psgEnvHold = (shape & 1) <> 0
        psgEnvAlt = (shape & 2) <> 0
    end
    psgEnvStep = 15
    psgEnvHolding = false
    psgEnvCount = 0
end

## Writes register `reg` (0 to 15). The caller has run the chip up to the cycle of the write (psgWriteAt).
func psgPut(reg, v)
    switch reg
    case 1, 3, 5, 13
        v = v & 0x0F
    case 6, 8, 9, 10
        v = v & 0x1F
    end
    psgRegs[reg + 1] = v
    if reg == PSG_REG_ENV_SHAPE then
        psgStartEnvelope(v)
    end
    psgDerive()
end

## What a read of register `reg` gives. Port A (register 14) answers with the pins when the mixer made it an input (bit 6 of register 7
## clear), and with what was written when it is an output; `pins` is what the outside puts on it.
func psgGet(reg, pins)
    if reg == PSG_REG_PORT_A and (psgRegs[PSG_REG_MIXER + 1] & 0x40) == 0 then
        return pins
    end
    return psgRegs[reg + 1]
end

const BUS_FREE = 0xFF           ## what lines that nothing drives read: a program that looks for a joystick there takes a 0 for one

## What the chip's bus does when the machine sets its two control lines. `state` is BDIR * 2 + BC1: 3 latches a register number from the data
## lines `a`, 2 writes `a` to the latched register, 1 puts that register on the data lines, 0 does nothing; `pins` is what the controllers put on
## register 14 and `cycle` the console cycle of the change. It acts when the state CHANGES: that is when the strobe happens on the chip. Returns
## what the data lines then read, the byte of the chip or BUS_FREE when it lets them go, and nil when nothing has changed.
func psgBusStep(state, a, pins, cycle)
    if state == psgBus then
        return nil
    end
    psgBus = state
    switch state
    case 3
        psgLatch = a & 0xF
    case 2
        psgWriteAt(cycle, psgLatch, a)
    case 1
        return psgGet(psgLatch, pins)
    end
    return BUS_FREE
end

## A counter of `period` that is at `count`, `ticks` ticks later, and how many times it came round.
func psgSkip(count, period, ticks)
    var total = math.min(count, period - 1) + ticks         ## a period made shorter leaves the count past it: it comes round at the next tick
    return total % period, total // period
end

## The noise and the envelope `ticks` ticks later, for `psgRender` when no voice lets them be heard: their state must be exact all the same, for when one does.
func psgSkipNoise(ticks)
    var turns = 0
    psgNoiseCount, turns = psgSkip(psgNoiseCount, psgNoisePeriod, ticks)
    var lfsr = psgLfsr
    for i = 1, turns do
        lfsr = (lfsr >> 1) | (((lfsr ~ (lfsr >> 3)) & 1) << 16)
    end
    psgLfsr = lfsr
end

## A tone `ticks` ticks later: its counter and its level.
func psgSkipTone(count, tone, period, ticks)
    var left, turns = psgSkip(count, period, ticks)
    return left, tone ~ (turns & 1)
end

func psgSkipEnvelope(ticks)
    if psgEnvHolding then
        return
    end
    var turns = 0
    psgEnvCount, turns = psgSkip(psgEnvCount, psgEnvPeriod, ticks)
    if turns <= psgEnvStep then
        psgEnvStep -= turns
        return
    end
    var ramps = 1 + (turns - psgEnvStep - 1) // 16          ## how many ended
    if psgEnvHold then
        ramps = 1
        psgEnvHolding = true
        psgEnvCount = 0
        psgEnvStep = 0
    else
        psgEnvStep = (psgEnvStep - turns) & 15
    end
    if psgEnvAlt and ramps % 2 == 1 then
        psgEnvAttack = psgEnvAttack ~ 15
    end
end

## Runs `n` output samples with the registers as they are, and appends them to psgOut. The state is taken into locals and given back at
## the end: this loop is the hot code of the emulator, and a global is dearer to read than a local. A sample with no event in it (no counter
## reaches its period) costs one comparison per counter and adds the same level four times; one with an event is run tick by tick. The noise and the envelope that no voice uses, and the tone
## of a voice that is silent or does not play it, whose periods are often the shortest ones, would make an event in every sample: they are moved on in one go.
func psgRender(n)
    var regs = psgRegs
    var dac = PSG_DAC
    var mixer = regs[PSG_REG_MIXER + 1]
    var dtA = mixer & 1
    var dtB = (mixer >> 1) & 1
    var dtC = (mixer >> 2) & 1
    var dnA = (mixer >> 3) & 1
    var dnB = (mixer >> 4) & 1
    var dnC = (mixer >> 5) & 1
    var volA = regs[9]
    var volB = regs[10]
    var volC = regs[11]
    var envA = (volA & 0x10) <> 0
    var envB = (volB & 0x10) <> 0
    var envC = (volC & 0x10) <> 0
    var envUsed = envA or envB or envC
    var noiseUsed = (dnA == 0 and volA <> 0) or (dnB == 0 and volB <> 0) or (dnC == 0 and volC <> 0)
    if not envUsed then
        psgSkipEnvelope(2 * n)
    end
    if not noiseUsed then
        psgSkipNoise(2 * n)
    end
    var pA = NEVER_COUNTED
    var pB = NEVER_COUNTED
    var pC = NEVER_COUNTED
    var heardA = volA <> 0 and dtA == 0
    var heardB = volB <> 0 and dtB == 0
    var heardC = volC <> 0 and dtC == 0
    if heardA then
        pA = psgPeriodA
    else
        psgCountA, psgToneA = psgSkipTone(psgCountA, psgToneA, psgPeriodA, 4 * n)
    end
    if heardB then
        pB = psgPeriodB
    else
        psgCountB, psgToneB = psgSkipTone(psgCountB, psgToneB, psgPeriodB, 4 * n)
    end
    if heardC then
        pC = psgPeriodC
    else
        psgCountC, psgToneC = psgSkipTone(psgCountC, psgToneC, psgPeriodC, 4 * n)
    end
    var np = if noiseUsed then psgNoisePeriod else NEVER_COUNTED
    var ep = psgEnvPeriod
    var tcA = if heardA then psgCountA else 0
    var tcB = if heardB then psgCountB else 0
    var tcC = if heardC then psgCountC else 0
    var toA = psgToneA
    var toB = psgToneB
    var toC = psgToneC
    var nc = if noiseUsed then psgNoiseCount else 0
    var lfsr = psgLfsr
    var noise = lfsr & 1
    var ec = psgEnvCount
    var step = psgEnvStep
    var attack = psgEnvAttack
    var alt = psgEnvAlt
    var hold = psgEnvHold
    var holding = psgEnvHolding or not envUsed
    var levA = dac[(volA & 0x0F) + 1]
    var levB = dac[(volB & 0x0F) + 1]
    var levC = dac[(volC & 0x0F) + 1]
    if envA then
        levA = dac[(step ~ attack) + 1]
    end
    if envB then
        levB = dac[(step ~ attack) + 1]
    end
    if envC then
        levC = dac[(step ~ attack) + 1]
    end
    var out = psgOut
    for s = 1, n do
        var amp = 0.0
        if tcA + 4 < pA and tcB + 4 < pB and tcC + 4 < pC and nc + 2 < np and (holding or ec + 2 < ep) then
            tcA += 4
            tcB += 4
            tcC += 4
            nc += 2
            if not holding then
                ec += 2
            end
            amp = ((toA | dtA) & (noise | dnA)) * levA + ((toB | dtB) & (noise | dnB)) * levB + ((toC | dtC) & (noise | dnC)) * levC
        else
            var acc = 0.0
            for k = 1, 4 do
                tcA += 1
                if tcA >= pA then
                    tcA = 0
                    toA = toA ~ 1
                end
                tcB += 1
                if tcB >= pB then
                    tcB = 0
                    toB = toB ~ 1
                end
                tcC += 1
                if tcC >= pC then
                    tcC = 0
                    toC = toC ~ 1
                end
                if k == 2 or k == 4 then
                    nc += 1
                    if nc >= np then
                        nc = 0
                        lfsr = (lfsr >> 1) | (((lfsr ~ (lfsr >> 3)) & 1) << 16)
                        noise = lfsr & 1
                    end
                    if not holding then
                        ec += 1
                        if ec >= ep then
                            ec = 0
                            step -= 1
                            if step < 0 then
                                if alt then
                                    attack = attack ~ 15
                                end
                                if hold then
                                    holding = true
                                    step = 0
                                else
                                    step = 15
                                end
                            end
                            if envA then
                                levA = dac[(step ~ attack) + 1]
                            end
                            if envB then
                                levB = dac[(step ~ attack) + 1]
                            end
                            if envC then
                                levC = dac[(step ~ attack) + 1]
                            end
                        end
                    end
                end
                acc += ((toA | dtA) & (noise | dnA)) * levA + ((toB | dtB) & (noise | dnB)) * levB + ((toC | dtC) & (noise | dnC)) * levC
            end
            amp = acc / 4
        end
        out.push(amp)
    end
    if heardA then
        psgCountA = tcA
        psgToneA = toA
    end
    if heardB then
        psgCountB = tcB
        psgToneB = toB
    end
    if heardC then
        psgCountC = tcC
        psgToneC = toC
    end
    if noiseUsed then
        psgNoiseCount = nc
        psgLfsr = lfsr
    end
    if envUsed then
        psgEnvCount = ec
        psgEnvStep = step
        psgEnvAttack = attack
        psgEnvHolding = holding
    end
end

## Runs the chip up to console cycle `cycle`: the whole samples that have gone by since the last call.
func psgRun(cycle)
    var n = (cycle - psgClock) // PSG_CYCLES_PER_SAMPLE
    if n > 0 then
        psgRender(n)
        psgClock += n * PSG_CYCLES_PER_SAMPLE
    end
end

## A write at console cycle `cycle`: the chip first runs up to it, so the change starts at the right sample.
func psgWriteAt(cycle, reg, v)
    ## Many programs write all the registers again at every tick: the same value changes nothing, but for the shape, which restarts.
    if psgRegs[reg + 1] == v and reg <> PSG_REG_ENV_SHAPE then
        return
    end
    psgRun(cycle)
    psgPut(reg, v)
end

## Forgets the samples produced since the last call, for a host that is not playing them: nothing is filtered or scaled.
func psgDiscard()
    psgOut = []
end

## The samples produced since the last call, ready for a stream at psgRate: what is below the coupling's cut removed and the level scaled into [-1;1].
func psgTake()
    var samples = psgOut
    psgOut = []
    psgHpIn, psgHpOut = highPassScale(samples, psgHpIn, psgHpOut, psgHighPass, PSG_GAIN)
    return samples
end

## Once a frame: the samples the chip has made go to `stream` (an engine `sound.stream` at psgRate) if the device plays and the stream is not
## full; otherwise they are dropped.
func psgFeed(stream)
    chipFeed(stream, psgRate, psgTake, psgDiscard)
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────

## The chip as it is: the registers and the running state. What was made of the sound so far (`psgOut`) is not part of it.
func psgState()
    return {regs: psgRegs.copy(), clock: psgClock, countA: psgCountA, countB: psgCountB, countC: psgCountC, toneA: psgToneA, toneB: psgToneB, toneC: psgToneC,
            noiseCount: psgNoiseCount, lfsr: psgLfsr, envCount: psgEnvCount, envStep: psgEnvStep, envAttack: psgEnvAttack, envAlt: psgEnvAlt, envHold: psgEnvHold,
            envHolding: psgEnvHolding, hpIn: psgHpIn, hpOut: psgHpOut, latch: psgLatch, bus: psgBus}
end

## Whether `s` is what `psgState` gives, as far as a program can tell.
func psgStateValid(s)
    return isShaped(s, ["envAlt", "envHold", "envHolding"],
        {clock: [0, 1 << 60], countA: [0, 0xFFFFFF], countB: [0, 0xFFFFFF], countC: [0, 0xFFFFFF], toneA: [0, 1], toneB: [0, 1], toneC: [0, 1], noiseCount: [0, 0xFFFFFF],
         lfsr: [0, 0x1FFFF], envCount: [0, 0xFFFFFFF], envStep: [0, 15], envAttack: [0, 15], latch: [0, 15], bus: [0, 255]}, {hpIn: [-1000, 1000], hpOut: [-1000, 1000]})
        and isBytes(s.regs, 16)
end

const PSG_MAX_LAG = 1 << 20

## Whether the chip's state `s` is in step with a machine whose clock is at `cycle`: the chip is run up to it at the end of every image, so it is never further behind than one image.
func psgInStep(s, cycle)
    return isWhole(cycle - s.clock, 0, PSG_MAX_LAG)
end

## Puts the chip back as `psgState` gave it (valid: `psgStateValid`): the sound that was not taken yet is forgotten.
func psgRestore(s)
    psgRegs = s.regs.copy()
    psgClock = s.clock
    psgOut = []
    psgCountA = s.countA
    psgCountB = s.countB
    psgCountC = s.countC
    psgToneA = s.toneA
    psgToneB = s.toneB
    psgToneC = s.toneC
    psgNoiseCount = s.noiseCount
    psgLfsr = s.lfsr
    psgEnvCount = s.envCount
    psgEnvStep = s.envStep
    psgEnvAttack = s.envAttack
    psgEnvAlt = s.envAlt
    psgEnvHold = s.envHold
    psgEnvHolding = s.envHolding
    psgHpIn = s.hpIn
    psgHpOut = s.hpOut
    psgLatch = s.latch
    psgBus = s.bus
    psgDerive()
end
