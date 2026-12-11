## The Spectrum's loudspeaker: one bit, bit 4 of what the program writes to port FE. The processor writes it at the instants it chooses and the
## machine notes each change with the clock (`beeperEdge`); the samples of a stream come from those, an interval at a time (`beeperTake`): the level
## of each sample is the mean of the speaker over the time it covers, which is what a loudspeaker's own inertia makes of the square wave, so that a
## high note does not fold back into a lower one. What sits below the cut of the coupling is removed, as the real one does.
##
## Then what the speaker does to it. The ULA gives a square wave and the machine's own speaker is a small one in a plastic case: it gives almost nothing below a few
## hundred Hertz and little above a few thousand, so the harshness of a pure square wave is softened. That is modelled by two filters of the second order (a
## high-pass and a low-pass, with no peak), after the coupling. THE CUTS ARE AN APPROXIMATION of what a small speaker does, chosen by ear and from the usual figures for
## such speakers: no real machine was measured. `beepFilter` false gives the square wave as it is (the tests use it).

const AUDIO_RATE = 44100
const BEEPER_CUT_HZ = 30
const BEEPER_GAIN = 0.3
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
global beepEdges = []           ## [clock, level, clock, level...]: the changes not yet turned into samples
global beepAt = 0               ## the clock up to which samples have been made, in cycles (it keeps the fraction that a sample is not a whole number of cycles)
global beepHpIn = 0
global beepHpOut = 0
global beepFilter = true        ## the speaker's filters are applied
global beepSp = [0, 0, 0, 0, 0, 0, 0, 0]    ## their memory: the last two inputs and outputs of the high-pass, then of the low-pass
global beepHz = 3500000         ## the processor's clock, set by the machine

## The speaker silent from the clock `at` on: the samples are made from there, so it is the machine's clock when the machine is not at zero (a snapshot loaded
## in a run that has gone on for minutes), or the first call of `beeperTake` would make every sample of the minutes that went by.
func beeperReset(at)
    beepLevel = 0
    beepEdges = []
    beepAt = at
    beepHpIn = 0
    beepHpOut = 0
    beepSp = [0, 0, 0, 0, 0, 0, 0, 0]
end

## The speaker goes to `level` at the clock `at`.
func beeperEdge(at, level)
    if level <> beepLevel then
        beepEdges.push(at)
        beepEdges.push(level)
        beepLevel = level
    end
end

## The samples from the last call up to the clock `upTo`, in [-1; 1], for a stream at AUDIO_RATE. The part of the last sample that is not over yet is left for the next call.
func beeperTake(upTo)
    var step = beepHz / AUDIO_RATE
    var out = []
    var edges = beepEdges
    var n = #edges
    var next = 1                    ## the next change that has not been used
    var level = 0                   ## the level the speaker had at the start of this interval
    if n > 0 then
        level = 1 - edges[2]        ## the level before the first pending change: its opposite
    else
        level = beepLevel
    end
    var pole = 1 - 2 * math.PI * BEEPER_CUT_HZ / AUDIO_RATE
    var x1 = beepHpIn
    var y1 = beepHpOut
    var filtered = beepFilter
    var hp = SPEAKER_HP
    var lp = SPEAKER_LP
    var sp = beepSp
    var hx1 = sp[1]
    var hx2 = sp[2]
    var hy1 = sp[3]
    var hy2 = sp[4]
    var lx1 = sp[5]
    var lx2 = sp[6]
    var ly1 = sp[7]
    var ly2 = sp[8]
    var hb0 = hp[1]
    var hb1 = hp[2]
    var hb2 = hp[3]
    var ha1 = hp[4]
    var ha2 = hp[5]
    var lb0 = lp[1]
    var lb1 = lp[2]
    var lb2 = lp[3]
    var la1 = lp[4]
    var la2 = lp[5]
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
            level = edges[next + 1]
            next += 2
        end
        area += level * (to - cursor)
        var x = area / step
        var y = x - x1 + pole * y1
        x1 = x
        y1 = y
        if filtered then
            var h = hb0 * y + hb1 * hx1 + hb2 * hx2 - ha1 * hy1 - ha2 * hy2
            hx2 = hx1
            hx1 = y
            hy2 = hy1
            hy1 = h
            var l = lb0 * h + lb1 * lx1 + lb2 * lx2 - la1 * ly1 - la2 * ly2
            lx2 = lx1
            lx1 = h
            ly2 = ly1
            ly1 = l
            out.push(l * BEEPER_GAIN * 2)
        else
            out.push(y * BEEPER_GAIN * 2)
        end
        from = to
    end
    beepAt = from
    beepHpIn = x1
    beepHpOut = y1
    sp[1] = hx1
    sp[2] = hx2
    sp[3] = hy1
    sp[4] = hy2
    sp[5] = lx1
    sp[6] = lx2
    sp[7] = ly1
    sp[8] = ly2
    if next > 1 then
        var kept = []
        for i = next, n do
            kept.push(edges[i])
        end
        beepEdges = kept
    end
    return out
end

func beeperDiscard(upTo)
    beeperTake(upTo)
end

## The samples to a stream, if the host plays sound.
func beeperFeed(stream, upTo)
    var samples = beeperTake(upTo)
    if audio.isReady() and stream.queued() < AUDIO_RATE * 0.5 then
        stream.write(samples)
    end
end
