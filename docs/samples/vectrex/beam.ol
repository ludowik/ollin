## The Vectrex's analog side: the two integrators that move the beam, the sample-and-hold circuits that feed them, and the list of
## lines the beam has drawn. It listens to the VIA (via.ol) through its two hooks and draws nothing itself.
##
## Written from the author's knowledge of the machine, NOT checked against a schematic or another emulator; README.md says what is
## verified. What the model assumes:
##  - port A is the DAC. Its value, as a signed byte, is the X velocity at once; the mux (PB0 low enables it, PB1-PB2 choose) copies
##    it into the Y hold (0), the zero offset (1) or the brightness hold (2) while it is enabled. The velocity of an axis is its value
##    minus the zero offset (brightness is not offset).
##  - the integrators run while PB7 is low (the ramp), at one unit per cycle per unit of velocity, and stand still otherwise.
##  - CA2 low zeroes both integrators: the beam sits in the centre. CB2 high unblanks the beam, and it draws when the brightness is
##    above 0. A beam that is not drawing still moves.
##  - the screen spans about 33000 x 41000 of these units, the centre being (0, 0), Y up. This size is a guess.

import "via.ol"

const SCREEN_W = 33000
const SCREEN_H = 41000

global beamX = 0
global beamY = 0
global beamYHold = 0
global beamZero = 0           ## the zero offset
global beamBright = 0         ## the brightness hold
global beamTime = 0           ## cycles the beam has run
global beamLines = []         ## [x0, y0, x1, y1, brightness, the time it ended, dx, dy], oldest first

func signed8(v)
    if v >= 0x80 then
        return v - 0x100
    end
    return v
end

## After a write to a port: while the mux is enabled, the hold it selects follows the DAC.
func beamMux()
    var b = viaPinsB()
    if (b & 1) <> 0 then
        return
    end
    var dac = signed8(viaPinsA())
    switch (b >> 1) & 3
    case 0
        beamYHold = dac
    case 1
        beamZero = dac
    case 2
        beamBright = dac
    end
end

## A line from the beam to (x1, y1) at velocity (dx, dy): it goes on the line before it when that one ends where the beam is, at the same
## velocity and brightness, which a pattern of dashes that are all drawn does all the time.
func addLine(x1, y1, dx, dy)
    var n = #beamLines
    if n > 0 then
        var last = beamLines[n]
        if last[3] == beamX and last[4] == beamY and last[5] == beamBright and last[7] == dx and last[8] == dy then
            last[3] = x1
            last[4] = y1
            last[6] = beamTime
            return
        end
    end
    beamLines.push([beamX, beamY, x1, y1, beamBright, beamTime, dx, dy])
end

## The beam moves for `ticks` cycles with the pins as they are.
func beamRun(ticks)
    beamTime += ticks
    if viaCa2() == 0 then
        beamX = 0
        beamY = 0
        return
    end
    var pinsB = viaPinsB()
    if (pinsB & 0x80) <> 0 then
        return
    end
    var x1 = beamX + (signed8(viaPinsA()) - beamZero) * ticks
    var y1 = beamY + (beamYHold - beamZero) * ticks
    if viaCb2() == 1 and beamBright > 0 then
        addLine(x1, y1, (signed8(viaPinsA()) - beamZero), (beamYHold - beamZero))
    end
    beamX = x1
    beamY = y1
end

## Forgets the lines older than `cycles`, which the phosphor has stopped showing.
func beamForget(cycles)
    var oldest = beamTime - cycles
    var n = 0
    while n < #beamLines and beamLines[n + 1][6] < oldest do
        n += 1
    end
    if n > 0 then
        var kept = []
        for i = n + 1, #beamLines do
            kept.push(beamLines[i])
        end
        beamLines = kept
    end
end

func beamReset()
    beamX = 0
    beamY = 0
    beamYHold = 0
    beamZero = 0
    beamBright = 0
    beamTime = 0
    beamLines = []
    viaTickHook = beamRun
    viaWriteHook = beamMux
end
