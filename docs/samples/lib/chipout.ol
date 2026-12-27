## What the sound chips of the emulators (the AY-3-8912 of lib/psg.ol, the SN76489 of lib/sn76489.ol) and the loudspeaker of the Spectrum do with the samples they make: the filter of the
## coupling capacitor, the hand-over to an engine `sound.stream` that does not let the queue grow, and a counter moved ahead at once. Imported with a path relative to the importing file,
## "../lib/chipout.ol".

## How much sound a stream may hold before a machine stops feeding it, in seconds. Before the first gesture of a browser nobody plays the sound, and what piled up
## would play late for good, the queue staying as long as it was when playing began.
const CHIP_MAX_QUEUED_SECONDS = 0.25

## Filters `samples` in place: what is below the cut of the capacitor that couples the output is removed (a first-order high pass whose `pole` the chip worked out
## from the cut and its rate), and the level is multiplied by `gain`. `x1` and `y1` are the memory of the filter from the previous call; the new ones are returned.
func highPassScale(samples, x1, y1, pole, gain)
    for i = 1, #samples do
        var x = samples[i]
        var y = x - x1 + pole * y1
        x1 = x
        y1 = y
        samples[i] = y * gain
    end
    return x1, y1
end

global chipMuted = false        ## the machine runs faster than its sound can play (fast forward)

## Once a frame: `take()` gives the samples the chip has made to `stream` (an engine `sound.stream` at the chip's `rate`) if the device plays and the stream is not
## full, and it is not muted; otherwise `discard()` drops them.
func chipFeed(stream, rate, take, discard)
    if not chipMuted and audio.isReady() and stream.queued() < rate * CHIP_MAX_QUEUED_SECONDS then
        stream.write(take())
    else
        discard()
    end
end

## A counter that goes down from `period`, `ticks` ticks later: what is left of it and how many times it came to zero.
func skipCounter(count, period, ticks)
    if ticks < count then
        return count - ticks, 0
    end
    var over = ticks - math.max(count, 1)
    return period - over % period, 1 + over // period
end
