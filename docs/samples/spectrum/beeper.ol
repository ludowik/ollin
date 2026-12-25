## The Spectrum's loudspeaker: one bit, bit 4 of what the program writes to port FE. The processor writes it at the instants it chooses and the
## machine notes each change with the clock (`beeperEdge`); the samples of a stream come from those, an interval at a time (`beeperTake`): the level
## of each sample is the mean of the speaker over the time it covers, which is what a loudspeaker's own inertia makes of the square wave, so that a
## high note does not fold back into a lower one. What sits below the cut of the coupling is removed, as the real one does.
##
## Then what the speaker does to it. The ULA gives a square wave and the machine's own speaker is a small one in a plastic case: it gives almost nothing below a few
## hundred Hertz and little above a few thousand, so the harshness of a pure square wave is softened. That is modelled by two filters of the second order (a
## high-pass and a low-pass, with no peak), besides the coupling. THE CUTS ARE AN APPROXIMATION of what a small speaker does, chosen by ear and from the usual figures for
## such speakers: no real machine was measured. `beepFilter` false gives the square wave as it is (the tests use it).

import "../lib/chipout.ol"

const AUDIO_RATE = 44100
const BEEPER_POLE = 1 - math.TAU * 30 / AUDIO_RATE         ## the coupling cuts at 30 Hz
const BEEPER_GAIN = 0.6
const SPEAKER_LOW_HZ = 300          ## below it the small speaker gives less and less
const SPEAKER_HIGH_HZ = 4000        ## above it too
const SPEAKER_Q = 0.707             ## no peak at the cut

## The coefficients [b0, b1, b2, a1, a2] of a filter of the second order (the "Audio EQ Cookbook" of R. Bristow-Johnson), `kind` being "low" or "high".
func biquadCoeffs(kind, hz, q)
    var w = 2 * math.PI * hz / AUDIO_RATE
    var c = math.cos(w)
    var alpha = math.sin(w) / (2 * q)
    var a0 = 1 + alpha
    var b0 = (1 + c) / 2
    var b1 = -(1 + c)
    if kind == "low" then
        b0 = (1 - c) / 2
        b1 = 1 - c
    end
    return [b0 / a0, b1 / a0, b0 / a0, -2 * c / a0, (1 - alpha) / a0]
end

const SPEAKER_HP = biquadCoeffs("high", SPEAKER_LOW_HZ, SPEAKER_Q)
const SPEAKER_LP = biquadCoeffs("low", SPEAKER_HIGH_HZ, SPEAKER_Q)

global beepLevel = 0            ## what the speaker is at now: 0 or 1
global beepEdges = []           ## the clocks of the changes not yet turned into samples: each one turns the level over
global beepAt = 0               ## the clock up to which samples have been made, in cycles (it keeps the fraction that a sample is not a whole number of cycles)
global beepHpIn = 0
global beepHpOut = 0
global beepFilter = true        ## the speaker's filters are applied
global beepHighPass = [0, 0, 0, 0]          ## the memory of each: its last two inputs, then its last two outputs
global beepLowPass = [0, 0, 0, 0]
global beepHz = 3500000         ## the processor's clock, set by the machine

## The speaker silent from the clock `at` on: the samples are made from there, so it is the machine's clock when the machine is not at zero (a snapshot loaded
## in a run that has gone on for minutes), or the first call of `beeperTake` would make every sample of the minutes that went by.
func beeperReset(at)
    beepLevel = 0
    beepEdges = []
    beepAt = at
    beepHpIn = 0
    beepHpOut = 0
    beepHighPass = [0, 0, 0, 0]
    beepLowPass = [0, 0, 0, 0]
end

## The speaker goes to `level` at the clock `at`.
func beeperEdge(at, level)
    if level <> beepLevel then
        beepEdges.push(at)
        beepLevel = level
    end
end

## Runs `samples` through the filter of the coefficients `c`, in place, from where its memory `last` left it.
func speakerFilter(samples, c, last)
    var b0, b1, b2, a1, a2 = c[1], c[2], c[3], c[4], c[5]
    var x1, x2, y1, y2 = last[1], last[2], last[3], last[4]
    for i = 1, #samples do
        var x = samples[i]
        var y = b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
        x2 = x1
        x1 = x
        y2 = y1
        y1 = y
        samples[i] = y
    end
    last.overwrite(1, [x1, x2, y1, y2])
end

## The samples from the last call up to the clock `upTo`, in [-1; 1], for a stream at AUDIO_RATE. The part of the last sample that is not over yet is left for the next call.
func beeperTake(upTo)
    var step = beepHz / AUDIO_RATE
    var out = []
    var edges = beepEdges
    var n = #edges
    var next = 1                    ## the next change that has not been used
    var level = (beepLevel + n) & 1         ## what the speaker was at before the pending changes
    var from = beepAt
    if upTo - from > beepHz then
        from = upTo - beepHz            ## never more than a second of samples at once, whatever happened to the clock
    end
    while from + step <= upTo do
        var to = from + step
        var area = 0                ## cycles at 1 in [from, to)
        var cursor = from
        while next <= n and edges[next] < to do
            var at = edges[next]
            if at > cursor then
                area += level * (at - cursor)
                cursor = at
            end
            level = 1 - level
            next += 1
        end
        area += level * (to - cursor)
        out.push(area / step)
        from = to
    end
    beepAt = from
    if next > 1 then
        var kept = []
        for i = next, n do
            kept.push(edges[i])
        end
        beepEdges = kept
    end
    if beepFilter then
        speakerFilter(out, SPEAKER_HP, beepHighPass)
        speakerFilter(out, SPEAKER_LP, beepLowPass)
    end
    beepHpIn, beepHpOut = highPassScale(out, beepHpIn, beepHpOut, BEEPER_POLE, BEEPER_GAIN)
    return out
end

## Nobody hears the time up to the clock `upTo`: the next samples are made from there.
func beeperDiscard(upTo)
    beepAt = upTo
    beepEdges = []
end

## Once a frame: the samples go to a stream, if the host plays sound and the stream is not full.
func beeperFeed(stream, upTo)
    chipFeed(stream, AUDIO_RATE, func() return beeperTake(upTo) end, func() beeperDiscard(upTo) end)
end
