## The counters of the picture and the interrupts (raster.ol).

global irqLine = false
import "raster.ol"
import "../lib/keep.ol"
import "../lib/emu_testlib.ol"

const LINE = 64 * T_CHAR

## The lines, from `from`, at which an interrupt is asked for over `lines`; each is taken at once.
func interrupts(from, lines)
    var list = []
    for i = from, from + lines - 1 do
        rasterSync((i + 1) * LINE - 1)
        if irqLine then
            list.push(i)
            interruptTaken()
        end
    end
    return list
end

rasterReset()
global pulses = []
onFrame = func() pulses.push(lineT // LINE) end
var first = interrupts(0, 3 * FRAME_LINES)
check("the vertical pulse comes at the row R7, every 312 lines", pulses.join(","), "240,552,864")
check("an interrupt every 52 lines, and the count starts again two lines into the pulse", first.join(","), "51,103,155,207,241,293,345,397,449,501,553,605,657,709,761,813,865,917")
check("so there are 6 in a frame", #first, 18)

rasterReset()
rasterSync(51 * LINE + 59 * T_CHAR)
check("it is asked for as the pulse of the line ends", irqLine, false)
rasterSync(51 * LINE + 60 * T_CHAR)
check("and not before", irqLine, true)
rasterSync(90 * LINE)
interruptTaken()
rasterSync(103 * LINE + 60 * T_CHAR)
check("one that is taken late puts the next off: the count loses its bit of 32", irqLine, false)
rasterSync(135 * LINE + 60 * T_CHAR)
check("by 32 lines", irqLine, true)
interruptReset()
check("a program may start the count again", [irqLine, intLines].join(","), "false,0")

## An interrupt that is due within 32 lines of the last one is not asked for at the pulse.
rasterReset()
interrupts(0, 220)
intLines = 5
pulses = []
var late = interrupts(220, 60)
check("near the pulse, one that would come too soon is not asked for", late.join(","), "")

## The width of the pulse, 0 being 16
func setCrtc(reg, v)
    crtcReg = reg
    crtcWrite(v)
end
func pulseLines(width)
    rasterReset()
    setCrtc(3, (width << 4) | 14)
    var n = 0
    for i = 0, FRAME_LINES - 1 do
        rasterSync(i * LINE)
        if vsyncLeft > 0 then
            n += 1
        end
    end
    return n
end
check("the pulse lasts what R3 says", [pulseLines(8), pulseLines(0), pulseLines(1)].join(","), "8,16,1")

## A line without a pulse is not counted.
rasterReset()
setCrtc(3, 0x80)
check("a pulse of no width", #interrupts(0, 700), 0)
rasterReset()
setCrtc(2, 70)
check("one after the end of the line", #interrupts(0, 700), 0)

## The addresses of the rows, and the lines R5 adds
rasterReset()
setCrtc(13, 0x55)
check("R13 is read back", crtcRead(), 0x55)
setCrtc(5, 3)
check("R5 is not", crtcRead(), 0)
global rows = []
onLine = func()
    if rowLine == 0 then
        rows.push("{charRow}:{rowAddress:X}")
    end
end
pulses = []
rasterSync(2 * (FRAME_LINES + 3) * LINE)
check("a row reads what follows the one before, and the frame the address of R12 and R13", [rows[1], rows[2], rows[39], rows[40], rows[41], rows[42]].join(" "), "1:3028 2:3050 39:3618 0:3055 1:307D 2:30A5")
check("the lines of R5 make the frame longer", pulses.join(","), "240,555")
onLine = nil
onFrame = nil

## A picture made of several screens: the row of the pulse is set to the one that is going by, and the pulse begins at once, in the middle of the row.
rasterReset()
setCrtc(7, 127)
rasterSync(20 * LINE)
check("the row is going by", [charRow, rowLine, vsyncLeft].join(","), "2,4,0")
setCrtc(7, 2)
check("the pulse begins at once", [vsyncLeft > 0, frameCount, lineY].join(","), "true,1,0")
setCrtc(7, 2)
check("and once", frameCount, 1)
rasterSync(40 * LINE)
setCrtc(7, 30)
rasterSync(240 * LINE)
check("the next is at its row", [frameCount, charRow].join(","), "2,30")

## The end of the frame is decided when its last line begins: the registers written during that line are for the next frame, as one that splits the screen counts on.
rasterReset()
setCrtc(9, 0)
setCrtc(4, 20)
rasterSync(20 * LINE + 100)
check("the last row, of one line", [charRow, lastLine].join(","), "20,true")
setCrtc(9, 7)
rasterSync(21 * LINE)
check("ends with its line, though rows have 8 of them now", [charRow, rowLine].join(","), "0,0")
rasterSync(22 * LINE)
check("which the next row has", [charRow, rowLine].join(","), "0,1")

## `rasterWait` never goes past an interrupt, whatever the registers: the clock is moved by it, and by one T-state at a time.
seed = 7
for trial = 1, 60 do
    rasterReset()
    if trial > 1 then
        setCrtc(0, 40 + rnd(30))
        setCrtc(2, rnd(70))
        setCrtc(3, rnd(256))
        setCrtc(4, rnd(40))
        setCrtc(5, rnd(10))
        setCrtc(7, rnd(45))
        setCrtc(9, rnd(10))
    end
    var start = rasterState()
    var plain = []
    var limit = 700 * LINE
    for now = 0, limit, T_CHAR do
        rasterSync(now)
        if irqLine then
            plain.push(now)
            interruptTaken()
        end
    end
    rasterRestore(start)
    var jumps = []
    var now = 0
    while now <= limit do
        rasterSync(now)
        if irqLine then
            jumps.push(now)
            interruptTaken()
        end
        now += rasterWait(now)
    end
    assert(jumps.join(",") == plain.join(","), "trial {trial}, registers {crtc.join(" ")}: interrupts at {jumps.join(" ")}, expected {plain.join(" ")}")
end

## Nor when they change on the way, to what makes the counters go round or a pulse begin at once.
func change(e)
    switch e[2]
    case 0
        setCrtc(7, charRow + e[3] % 3)
    case 1
        setCrtc(4, charRow + e[3] % 3)
    case 2
        setCrtc(9, math.max(0, rowLine + e[3] % 4 - 2))
    case 3
        setCrtc(7, e[3])
    case 4
        setCrtc(9, e[3] % 10)
    end
end
func interruptsWith(changes, limit, step)
    rasterReset()
    var list = []
    var now = 0
    for e in changes.concat([[limit, 5, 0]]) do
        while now < e[1] do
            rasterSync(now)
            if irqLine then
                list.push(now)
                interruptTaken()
            end
            now = math.min(e[1], now + step(now))
        end
        rasterSync(now)
        change(e)
    end
    return list.join(",")
end
for trial = 1, 150 do
    var changes = []
    var at = 0
    for i = 1, 25 do
        at += T_CHAR * rnd(1200)
        changes.push([at, rnd(5), rnd(40)])
    end
    var limit = at + 300 * LINE
    var plain = interruptsWith(changes, limit, func(now) return T_CHAR end)
    assert(interruptsWith(changes, limit, rasterWait) == plain, "the interrupts move, trial {trial}")
end

print("cpc raster: ALL GREEN")
