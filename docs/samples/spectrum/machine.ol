## The ZX Spectrum 48K as a whole: the Z80, the memory, the keyboard, the loudspeaker and the video chip's part of the timing. The picture itself is the memory
## (bus.ol): a program that draws it reads the bitmap and the attributes from there, and only the cells that changed.
##
## What the machine models of the ULA, and what it does not:
##  - the frame: 69,888 T-states (312 lines of 224), at 3.5 MHz. The maskable interrupt is raised at the start of the frame and held for 32 T-states, which is
##    what makes the ROM count the frames and scan the keyboard (mode 1, a restart to 0038); it is a level, so a program that has the interrupts off at that
##    moment does not get it at all;
##  - the keyboard: 8 half-rows of 5 keys, selected by the high byte of the port address (a 0 selects), read on any port with bit 0 clear, a 0 for a key that is down;
##  - port FE (any port with bit 0 clear): bits 0 to 2 the border, bit 3 the microphone socket (not used), bit 4 the loudspeaker. Any other port reads 0xFF, the
##    value the bus has when nothing drives it;
##  - the flash: the attributes with bit 7 swap ink and paper every 16 frames (`flashPhase`).
## Not modelled: the contention (the video chip slowing the processor down for the memory it shares, 4000-7FFF), the floating bus, the border of a picture changed
## during the frame, the tape pulses (the tape is read by the machine, tape.ol) and the 128 KB machine.

import "../lib/keymatrix.ol"
import "bus.ol"
import "../lib/z80.ol"
import "beeper.ol"

const CPU_HZ = 3500000
const LINE_T = 224
const FRAME_T = 69888           ## 312 lines
const INT_T = 32                ## how long the interrupt is held at the start of a frame

global totalCycles = 0
global frameT = 0               ## T-states into the current frame
global frameCount = 0
global border = 7
global flashPhase = 0           ## 1 for the 16 frames in which the flashing cells are inverted
global flashChanged = false     ## the phase has changed since the picture was last drawn
global fastPaths = true         ## a HALT is run in one go up to the next interrupt; false runs it one step at a time, which the tests compare with
global trapTab = [false].repeat(0x600)      ## the addresses in the ROM that the machine does itself, for the tape
global trapHook = nil           ## function(address) -> T-states, or nil when it is not its own: called at one of the addresses of trapTab

## ── The ports ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func ioInSpectrum(port)
    if (port & 1) == 0 then
        var sel = (port >> 8) & 0xFF
        var down = 0
        for r = 0, 7 do
            if (sel & (1 << r)) == 0 then
                down = down | keyRows[r + 1]
            end
        end
        return 0xE0 | (~down & 0x1F)
    end
    return 0xFF
end

func ioOutSpectrum(port, v)
    if (port & 1) == 0 then
        border = v & 7
        beeperEdge(totalCycles, (v >> 4) & 1)
    end
end

## The ports look at the clock (the loudspeaker's edges are stamped with it), which the burst loop does not keep up to date between instructions.
func setClock(t)
    totalCycles = t
end

## ── The machine ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The machine as it is at power-on, with the ROM loaded by loadRom. The RAM is cleared.
func machineReset()
    busClearRam()
    ioIn = ioInSpectrum
    ioOut = ioOutSpectrum
    plainReads = true
    burstStop = trapTab
    burstStopBelow = 0x600
    burstPlainFrom = SCREEN_END
    burstClock = setClock
    cpuReset()
    clearKeys()
    totalCycles = 0
    frameT = 0
    frameCount = 0
    border = 7
    flashPhase = 0
    flashChanged = false
    beepHz = CPU_HZ
    beeperReset(0)
end

## The end of a frame: the flash may turn over.
func endFrame()
    frameCount += 1
    if (frameCount & 15) == 0 then
        flashPhase = 1 - flashPhase
        flashChanged = true
    end
end

## Runs instructions until at least `budget` T-states have gone by; returns the T-states actually run.
## One instruction, or the machine's own version of a routine of the ROM.
func stepOne()
    if regPC < 0x600 and trapTab[regPC + 1] and trapHook <> nil then
        var taken = trapHook(regPC)
        if taken <> nil then
            return taken
        end
    end
    return step()
end

## Runs `budget` T-states, or a little more (the instruction that crosses the end is finished); returns what it ran.
func machineRun(budget)
    var start = totalCycles
    var limit = start + budget
    while totalCycles < limit do
        var t = 0
        irqLine = frameT < INT_T
        if fastPaths and haltedFlag and not nmiPending and not (irqLine and iff1 == 1) then
            ## A HALT goes through 4 T-states and one refresh at a time; nothing changes until the next frame's interrupt (if the interrupts are allowed) or the
            ## end of the budget, so that is where the machine goes at once.
            t = FRAME_T - frameT
            if limit - totalCycles < t then
                t = limit - totalCycles
            end
            t = ((t + 3) >> 2) << 2
            regR = (regR & 0x80) | ((regR + (t >> 2)) & 0x7F)
        else
            if fastPaths and not irqLine and eiDelay == 0 and not nmiPending and not haltedFlag then
                ## Nothing can interrupt the processor before the frame ends: the plain instructions run in one loop (`z80Burst`).
                var bound = FRAME_T - frameT
                if limit - totalCycles < bound then
                    bound = limit - totalCycles
                end
                t = z80Burst(bound, totalCycles)
            end
            if t == 0 then
                t = stepOne()
            end
        end
        totalCycles += t
        frameT += t
        while frameT >= FRAME_T do
            frameT -= FRAME_T
            endFrame()
        end
    end
    return totalCycles - start
end
