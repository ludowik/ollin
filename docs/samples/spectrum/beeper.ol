## The Spectrum's loudspeaker: one bit, bit 4 of what the program writes to port FE. The processor writes it at the instants it chooses and the
## machine notes each change with the clock (`beeperEdge`); the samples of a stream come from those, an interval at a time (`beeperTake`): the level
## of each sample is the mean of the speaker over the time it covers, which is what a loudspeaker's own inertia makes of the square wave, so that a
## high note does not fold back into a lower one. What sits below the cut of the coupling is removed, as the real one does.

const AUDIO_RATE = 44100
const BEEPER_CUT_HZ = 30
const BEEPER_GAIN = 0.5

global beepLevel = 0            ## what the speaker is at now: 0 or 1
global beepEdges = []           ## [clock, level, clock, level...]: the changes not yet turned into samples
global beepAt = 0               ## the clock up to which samples have been made, in cycles (it keeps the fraction that a sample is not a whole number of cycles)
global beepHpIn = 0
global beepHpOut = 0
global beepHz = 3500000         ## the processor's clock, set by the machine

## The speaker silent from the clock `at` on: the samples are made from there, so it is the machine's clock when the machine is not at zero (a snapshot loaded
## in a run that has gone on for minutes), or the first call of `beeperTake` would make every sample of the minutes that went by.
func beeperReset(at)
    beepLevel = 0
    beepEdges = []
    beepAt = at
    beepHpIn = 0
    beepHpOut = 0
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
        out.push(y * BEEPER_GAIN * 2)
        from = to
    end
    beepAt = from
    beepHpIn = x1
    beepHpOut = y1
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
