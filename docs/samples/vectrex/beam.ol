## The Vectrex's analog side: the two integrators that move the beam, the sample-and-hold circuits that feed them, and the list of
## lines the beam has drawn. It listens to the VIA (../lib/via6522.ol) through its two hooks and draws nothing itself. via6522.ol calls the tick hook only when a pin that
## beamRun reads changes, so a run of cycles reaches it in one piece.
##
## The structure (DAC, multiplexer, integrators, RAMP and ZERO) follows the service manual and the select codes and arithmetic follow vecx;
## the screen size and the gain are not confirmed. README.md says what is verified. What the model assumes:
##  - port A is the DAC. Its value, as a signed byte, is the X velocity at once; the mux (PB0 low enables it, PB1-PB2 choose) copies
##    it into the Y hold (0), the zero offset (1) or the brightness hold (2) while it is enabled. The velocity of an axis is its value
##    minus the zero offset (brightness is not offset).
##  - the integrators run while PB7 is low (the ramp), at one unit per cycle per unit of velocity, and stand still otherwise.
##  - CA2 low zeroes both integrators: the beam sits in the centre. CB2 high unblanks the beam, and it draws when the brightness is
##    above 0. A beam that is not drawing still moves.
##  - the screen spans about 33000 x 41000 of these units (vecx's constants, themselves a calibration), the centre being (0, 0), Y up.

import "../lib/bytes.ol"
import "../lib/via6522.ol"

## An unblanked beam that stands still (the ramp off) draws a dot. The system ROM's Dot routines hold it for about 34 cycles (a loop of Vec_Dot_Dwell, 7, turns) and a game draws its shots
## and its stars that way; but every line is also preceded by 4 to 15 cycles with the beam on and the ramp not yet started, and that is a lead-in, not a dot of the picture.
const DOT_MIN_TICKS = 24

const SCREEN_W = 33000
const SCREEN_H = 41000

global beamX = 0
global beamY = 0
global beamYHold = 0
global beamZero = 0           ## the zero offset
global beamBright = 0         ## the brightness hold
global beamTime = 0           ## cycles the beam has run: totalCycles, once the VIA is caught up (viaCatchUp)
global beamLines = []         ## [x0, y0, x1, y1, brightness, the time it ended, dx, dy], oldest first

## The phosphor does not go out all at once: what was on the screen a moment ago is still there, dimmer. A game that redraws too slowly (Berzerk with many robots, at about 27 Hz,
## which flickers on the real console too) would show, with lines that vanish a frame after they were drawn, a picture with whole parts missing in turns. So the picture
## is kept as it was at a few earlier moments (the ghosts), and drawn under the present one with a brightness that halves every GHOST_HALF_LIFE cycles. A game that redraws at
## 50 Hz is not changed (its lines are redrawn on top of their ghosts); a moving shape leaves a trail that fades. THE DECAY IS AN APPROXIMATION: no real screen was measured.
const GHOST_HALF_LIFE = 8000    ## cycles for the brightness of a ghost to halve (5 ms at 1.5 MHz); 20000, over a span of 60000, was too long a persistence for the user
const GHOST_SPACING = 10000     ## a ghost is kept at most this often: a fast host does not keep hundreds of them, and each is drawn again every image
const GHOST_SPAN = 30000        ## older, a ghost is under a tenth of its brightness and is dropped
const PERSISTENCE = 30000       ## cycles a line stays lit: one frame of the console's 50 Hz
global beamGhosts = []          ## [[the time, the lines then]], oldest first

## The brightness of a ghost that is `age` cycles old, as a fraction of the brightness of its lines.
func ghostFactor(age)
    return 0.5 ^ (age / GHOST_HALF_LIFE)
end

## Keeps the picture as it is now as a ghost, unless the last one is too recent, and drops the ghosts that are too old. Called once an image, before the beam moves on.
func ghostsKeep()
    var kept = beamGhosts.filter(func(g) return beamTime - g[1] <= GHOST_SPAN end)
    if #kept == 0 or beamTime - kept[#kept][1] >= GHOST_SPACING then
        kept.push([beamTime, beamLines.copy()])
    end
    beamGhosts = kept
end

## After a write to a port: while the mux is enabled, the hold it selects follows the DAC. Given the pins, which the write hook has read once
## for all the parts that watch them.
func beamMuxPins(b, a)
    if (b & 1) <> 0 then
        return
    end
    var dac = signed8(a)
    switch (b >> 1) & 3
    case 0
        beamYHold = dac
    case 1
        beamZero = dac
    case 2
        beamBright = dac
    end
end

## The beam moves for `ticks` cycles with the pins as they are. Hot (a call per pin change), so viaCa2, viaRampOn, viaPinsA, signed8 and
## viaCb2 are written out. A line from the beam to (x1, y1) goes on the line before it when that one ends where the beam is, at the same
## velocity and brightness, which a pattern of dashes that are all drawn does all the time.
func beamRun(ticks)
    beamTime += ticks
    if ((viaPcr >> 1) & 7) == 6 then                                    ## viaCa2() == 0
        beamX = 0
        beamY = 0
        return
    end
    var ramp = true                                                     ## viaRampOn()
    if (viaAcr & 0x80) <> 0 then
        ramp = viaPb7 == 0
    elseif ((viaOrb & viaDdrb) | (viaInB & ~viaDdrb & 0xFF)) >= 0x80 then
        ramp = false
    end
    var dx = 0
    var dy = 0
    if ramp then
        var dac = (viaOra & viaDdra) | (viaInA & ~viaDdra & 0xFF)        ## signed8(viaPinsA())
        if dac >= 0x80 then
            dac -= 0x100
        end
        dx = dac - beamZero
        dy = beamYHold - beamZero
    elseif beamBright <= 0 or ticks < DOT_MIN_TICKS then
        return
    end
    var x1 = beamX + dx * ticks
    var y1 = beamY + dy * ticks
    if beamBright > 0 then
        var cb2 = 1                                                      ## viaCb2()
        if ((viaAcr >> 2) & 7) == 6 then
            cb2 = viaCb2Out
        elseif ((viaPcr >> 5) & 7) == 6 then
            cb2 = 0
        end
        if cb2 == 1 then
            var n = #beamLines
            var last = n > 0 and beamLines[n]
            if last and last[3] == beamX and last[4] == beamY and last[5] == beamBright and last[7] == dx and last[8] == dy then
                last[3] = x1
                last[4] = y1
                last[6] = beamTime
            else
                beamLines.push([beamX, beamY, x1, y1, beamBright, beamTime, dx, dy])
            end
        end
    end
    beamX = x1
    beamY = y1
end

## The picture that the phosphor shows: `paint(line, level)` is called for every line, `level` being its brightness (1 to 127), the ghosts first. A line of a ghost that is still lit is
## left out, since it comes after them at full brightness.
func beamPicture(paint)
    var alive = beamTime - PERSISTENCE
    for g in beamGhosts do
        var factor = ghostFactor(beamTime - g[1])
        for ln in g[2] do
            if ln[6] < alive then
                paint(ln, math.floor(ln[5] * factor))
            end
        end
    end
    for ln in beamLines do
        paint(ln, ln[5])
    end
end

## Forgets the lines older than `cycles`, which the phosphor has stopped showing.
func beamForget(cycles)
    var oldest = beamTime - cycles
    var first = 1
    while first <= #beamLines and beamLines[first][6] < oldest do
        first += 1
    end
    beamLines = blockOf(beamLines, first, #beamLines - first + 1)
end

func beamReset()
    beamRestore({x: 0, y: 0, yHold: 0, zero: 0, bright: 0, time: 0})
end

## The state, for a snapshot of the machine

## Where the beam is and what the holds say. The picture is not part of it: the lines are drawn again by the program within an image.
func beamState()
    return {x: beamX, y: beamY, yHold: beamYHold, zero: beamZero, bright: beamBright, time: beamTime}
end

func beamStateValid(s)
    return isShaped(s, [], {x: [-1 << 40, 1 << 40], y: [-1 << 40, 1 << 40], yHold: [-128, 127], zero: [-128, 127], bright: [-128, 127], time: [0, 1 << 60]}, {})
end

## Puts the beam back as `beamState` gave it (valid: `beamStateValid`), with an empty picture.
func beamRestore(s)
    beamX = s.x
    beamY = s.y
    beamYHold = s.yHold
    beamZero = s.zero
    beamBright = s.bright
    beamTime = s.time
    beamLines = []
    beamGhosts = []
end
