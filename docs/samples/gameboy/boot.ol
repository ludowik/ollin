## What the console shows before the game, in place of the maker's boot program (which is not ours to ship): the name "Ollin" slides down the screen and stops in
## the middle, and two notes ring as it stops, as the real one's logo and chime do. It is a picture and a sound of its own, drawn and played by the host: the machine does not run
## during it, and the game starts at its first instruction afterwards (the state the real boot program leaves). It can be skipped, and turned off for good (gameboy.ol).

import "video.ol"
import "../lib/chipout.ol"
import "../lib/gamekit.ol"

const BOOT_SECONDS = 2.4
const BOOT_SLIDE = 1.1          ## the name has come to rest at this time
const BOOT_RATE = 32768         ## the rate of the chime's samples: the sound chip's (lib/gbapu.ol)
const CHIME_NOTES = [[1046.5, 0.09], [2093, 0.5]]       ## [pitch in hertz, seconds]: the chime is the first and then the second, one after the other
const CHIME_LEVEL = 0.25

global bootT = nil              ## seconds since the boot picture began, nil when it is not showing
global bootSent = 0             ## the samples of the chime that have been given to the stream

func bootStart()
    bootT = 0
    bootSent = 0
end

func bootShowing()
    return bootT <> nil
end

func bootSkip()
    bootT = nil
end

## How far down the screen the name is at `t` seconds, as a part of the way it goes (0 above the screen, 1 at rest): it slows down as it arrives.
func bootSlide(t)
    var p = math.clamp(t / BOOT_SLIDE, 0, 1)
    return 1 - (1 - p) * (1 - p)
end

## The level of the chime at the sample `n` (counted from the beginning of the boot picture): a square wave in the notes, in silence before and after, the end of each
## note fading out so that it does not click.
func bootSample(n)
    var t = n / BOOT_RATE - BOOT_SLIDE
    if t < 0 then
        return 0
    end
    for note in CHIME_NOTES do
        if t < note[2] then
            var wave = (t * note[1]) % 1 < 0.5 and 1 or -1
            return wave * CHIME_LEVEL * math.min(1, (note[2] - t) / 0.03)
        end
        t -= note[2]
    end
    return 0
end

## The samples from the next one that is owed up to the time `bootT`, for the stream.
func bootTake()
    var upTo = math.floor(bootT * BOOT_RATE)
    var samples = []
    while bootSent < upTo do
        bootSent += 1
        samples.push(bootSample(bootSent - 1))
    end
    return samples
end

func bootDiscard()
    bootSent = math.floor(bootT * BOOT_RATE)
end

## Once an image of the host: the time goes on, the chime goes to the stream and the boot picture ends when its time is up.
func bootTick(dt, stream)
    bootT += dt
    chipFeed(stream, BOOT_RATE, bootTake, bootDiscard)
    if bootT >= BOOT_SECONDS then
        bootT = nil
    end
end

## The boot picture over the area of the screen at (x, y), `scale` host pixels to one of the console's.
func drawBoot(x, y, scale)
    var top = -24
    var rest = PIC_H / 2 - 12
    var at = top + (rest - top) * bootSlide(bootT)
    gfx.noStroke()
    gfx.fill(shadeColour(0))
    gfx.rect(x, y, PIC_W * scale, PIC_H * scale)
    label("Ollin", x + PIC_W * scale / 2, y + at * scale, 22 * scale, shadeColour(3), "center")
end
