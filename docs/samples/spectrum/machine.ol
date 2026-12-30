## The ZX Spectrum 48K as a whole: the Z80, the memory, the keyboard, the loudspeaker and the video chip's part of the timing. The picture itself is the memory
## (bus.ol): a program that draws it reads the bitmap and the attributes from there, and only the cells that changed.
##
## What the machine models of the ULA, and what it does not:
##  - the frame: 69,888 T-states (312 lines of 224), at 3.5 MHz. The maskable interrupt is raised at the start of the frame and held for 32 T-states, which is
##    what makes the ROM count the frames and scan the keyboard (mode 1, a restart to 0038); it is a level, so a program that has the interrupts off at that
##    moment does not get it at all;
##  - the keyboard: 8 half-rows of 5 keys, selected by the high byte of the port address (a 0 selects), read on any port with bit 0 clear, a 0 for a key that is down;
##  - port FE (any port with bit 0 clear): bits 0 to 2 the border, bit 3 the microphone socket (not used), bit 4 the loudspeaker. Any other port reads 0xFF, the
##    value the bus has when nothing drives it, but for the Kempston joystick (port 1F, any port with bit 5 clear);
##  - the flash: the attributes with bit 7 swap ink and paper every 16 frames (`flashPhase`).
## Not modelled: the contention (the video chip slowing the processor down for the memory it shares, 4000-7FFF), the floating bus, the border of a picture changed
## during the frame, the tape pulses (the tape is read by the machine, tape.ol) and the 128 KB machine.

import "../lib/sinclairkeys.ol"
import "bus.ol"
import "../lib/z80_times.ol"
import "../lib/z80.ol"
import "beeper.ol"

const CPU_HZ = 3500000
const FRAME_T = 69888           ## 312 lines
const KEY_WAIT = 0x15DE         ## where the ROM waits for a key (`keyWaitRun`), and the T-states and the refreshes of a pass that finds none
const KEY_WAIT_T = 223
const KEY_WAIT_R = 25
const CURCHL = 0x5C51           ## the system variable that says where the channel in use is described, its input routine at the third byte
const KEY_INPUT = 0x10A8        ## that of the keyboard
const INT_T = 32                ## how long the interrupt is held at the start of a frame
const TRAPS_END = 0x600         ## the tape is below this address

global frameT = 0               ## T-states into the current frame
global frameCount = 0
global border = 7
global keyWaitAt = -1           ## the clock at the last pass by KEY_WAIT
global trapTab = [false].repeat(KEY_WAIT + 1)       ## the addresses in the ROM that the machine does itself: those of the tape (below TRAPS_END), and KEY_WAIT
trapTab[KEY_WAIT + 1] = true
global trapHook = nil           ## function(address) -> T-states, or nil when the ROM is to run after all: called at one of the addresses of trapTab

## The ports

## The joystick as the interface gives it, from the directions held (up, right, down, left, from bit 0) and the button.
func kempstonOf(dirs, fire)
    return ((dirs >> 1) & 1) | ((dirs >> 2) & 2) | (dirs & 4) | ((dirs & 1) << 3) | (if fire then 16 else 0)
end

global kempston = 0             ## what the joystick of a Kempston interface holds: right, left, down, up and fire, from bit 0

func ioInSpectrum(port)
    if (port & 1) == 0 then
        return halfRows(port)
    end
    if (port & 0x20) == 0 then
        return kempston
    end
    return 0xFF
end

func ioOutSpectrum(port, v)
    if (port & 1) == 0 then
        border = v & 7
        beeperEdge(totalCycles, (v >> 4) & 1)
    end
end

## The machine

## The machine as it is at power-on, with the ROM loaded by loadRom. The RAM is cleared.
func machineReset()
    busClearRam()
    ioIn = ioInSpectrum
    ioOut = ioOutSpectrum
    plainReads = true
    burstStop = trapTab
    burstPlainFrom = SCREEN_END
    cpuReset()
    clearKeys()
    totalCycles = 0
    frameT = 0
    frameCount = 0
    keyWaitAt = -1
    border = 7
    beepHz = CPU_HZ
    beeperReset(0)
end

## 1 for the 16 frames in which the flashing cells are inverted, 0 for the 16 before them.
func flashPhase()
    return (frameCount >> 4) & 1
end

## One instruction, or the machine's own version of a routine of the ROM.
func stepOne()
    if regPC < TRAPS_END and trapTab[regPC + 1] then
        var taken = trapHook(regPC)
        if taken <> nil then
            return taken
        end
    end
    return step()
end

## The ROM waits for a key, at the prompt of BASIC and in an INPUT, in a loop that asks the channel for one over and over: hundreds of times in a frame. A pass that has
## taken KEY_WAIT_T is one that no interrupt came into and that found nothing. It leaves the registers as the one before did and stores the same return addresses, so
## the next ones are the same up to the interrupt, and are run in one go, as a HALT is: all those that end before `bound`. Returns the T-states run, 0 for none.
func keyWaitRun(bound)
    var last = keyWaitAt
    keyWaitAt = totalCycles
    if totalCycles - last <> KEY_WAIT_T or read16(read16(CURCHL) + 2) <> KEY_INPUT then
        return 0
    end
    var n = bound // KEY_WAIT_T
    regR = (regR & 0x80) | ((regR + n * KEY_WAIT_R) & 0x7F)
    return n * KEY_WAIT_T
end

## Runs `budget` T-states, or a little more (the instruction that crosses the end is finished); returns what it ran.
func machineRun(budget)
    var start = totalCycles
    var limit = start + budget
    while totalCycles < limit do
        var t = 0
        irqLine = frameT < INT_T
        if fastPaths then
            ## Nothing changes around the processor before the next frame's interrupt or the end of the budget.
            var bound = math.min(limit - totalCycles, FRAME_T - frameT)
            if regPC == KEY_WAIT and not irqLine and eiDelay == 0 then
                t = keyWaitRun(bound)
            end
            if t == 0 then
                t = z80Together(bound)
            end
        end
        if t == 0 then
            t = stepOne()
        end
        totalCycles += t
        frameT += t
        while frameT >= FRAME_T do
            frameT -= FRAME_T
            frameCount += 1
        end
    end
    return totalCycles - start
end

## The state, for a snapshot of the machine

## The machine as it is: the processor, the RAM (the picture is in it) and the clock. The loudspeaker starts again from silence, and the keys are read again.
func machineState()
    return {cpu: cpuState(), ram: blockOf(mem, ROM_SIZE + 1, RAM_SIZE), border: border, total: totalCycles, frameT: frameT, frames: frameCount}
end

## Whether `s` is what `machineState` gives.
func machineStateValid(s)
    return isShaped(s, [], {border: [0, 7], total: [0, 1 << 60], frameT: [0, FRAME_T], frames: [0, 1 << 40]}, {}) and cpuStateValid(s.cpu) and isBytes(s.ram, RAM_SIZE)
end

## Puts the machine back as `machineState` gave it (valid: `machineStateValid`), with the ROM it has. The whole picture is drawn again.
func machineRestore(s)
    cpuRestore(s.cpu)
    busSetRam(s.ram, 1)
    border = s.border
    totalCycles = s.total
    frameT = s.frameT
    frameCount = s.frames
    keyWaitAt = -1
    beeperReset(totalCycles)
end
