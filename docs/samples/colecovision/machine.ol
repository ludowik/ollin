## The ColecoVision as a whole: the Z80, the memory (bus.ol), the video chip (../lib/tms9918.ol), the sound chip (../lib/sn76489.ol) and the controllers (controls.ol),
## with the timing that ties them together.
##
## What the machine models, and what it does not:
##  - the frame: 262 lines of 228 T-states, 59,736 in all, at 3.579545 MHz, which is the 59.92 images a second of the video chip. The last line of the picture ends
##    after 192 lines (43,776 T-states); the video chip then raises its flag and, if it is allowed to, the non-maskable interrupt of the processor (an edge: the line
##    falling, which a write to the chip's register 1 can also do). The maskable interrupt is not wired.
##  - the ports (the console decodes only the top three bits of an address): 0xA0-0xBF the video chip, its data port when bit 0 is clear and its control or status
##    port when set; 0x80 and 0xC0 select the half of the controllers that is read; 0xE0-0xFF the sound chip when written, the controllers when read (bit 1 of the
##    address says which). Anything else reads 0xFF.
##  - the sound chip is stamped with the console cycle of each write, so the music and the game stay in step.
##  - the picture is the video chip's RAM at the moment its last line is reached: `vblankHook` (the program's) is called then, before the interrupt, and draws
##    from the chip's tables what that frame shows; the interrupt handler of the game, which changes the tables for the next frame, comes after.
## Not modelled: the video chip's timing within the picture (a register or the RAM changed while the picture is drawn takes effect for the whole picture), the
## expansion port and the Super Game Module, the spinner of the driving controller.

import "bus.ol"
import "../lib/z80.ol"
import "../lib/tms9918.ol"
import "../lib/sn76489.ol"
import "controls.ol"

const CPU_HZ = 3579545
const LINE_T = 228
const FRAME_T = 59736           ## 262 lines
const VBLANK_T = 43776          ## the end of the 192nd line, where the picture ends

global totalCycles = 0
global frameT = 0               ## T-states into the current frame
global frameCount = 0
global vblanked = false         ## the end of the picture of this frame has been reached
global nmiLine = false          ## the video chip's interrupt line was low the last time it was looked at
global cartEntered = false      ## the processor has been seen in the cartridge since power-on: the BIOS's title is over (a game calls the BIOS too, so the address alone does not say)
global fastPaths = true         ## a HALT is run in one go up to the next end of picture or frame, and plain instructions in bursts; false runs one at a time, as the tests compare
global vblankHook = nil         ## function(): called at the end of the picture, before the interrupt

## ── The ports ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The processor's non-maskable interrupt is an edge: it is taken when the video chip's line goes low, not while it stays there.
func updateNmi()
    var line = vdpIntLine()
    if line and not nmiLine then
        nmiPending = true
    end
    nmiLine = line
end

func ioInColeco(port)
    var group = port & 0xE0
    if group == 0xA0 then
        if (port & 1) == 0 then
            return vdpReadData()
        end
        var status = vdpReadStatus()
        updateNmi()
        return status
    elseif group == 0xE0 then
        return controllerRead((port >> 1) & 1)
    end
    return 0xFF
end

func ioOutColeco(port, v)
    var group = port & 0xE0
    if group == 0xA0 then
        if (port & 1) == 0 then
            vdpWriteData(v)
        else
            vdpWriteControl(v)
            updateNmi()
        end
    elseif group == 0x80 or group == 0xC0 then
        controlsStrobe(port)
    elseif group == 0xE0 then
        snWriteAt(totalCycles, v)
    end
end

## The ports look at the clock (the sound chip's writes are stamped with it), which the burst loop does not keep up to date between instructions.
func setClock(t)
    totalCycles = t
end

## ── The machine ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The console as it is at power-on, with the BIOS and the cartridge loaded by loadBios and loadCart. The RAM is cleared.
func machineReset()
    busClearRam()
    ioIn = ioInColeco
    ioOut = ioOutColeco
    plainReads = true
    burstStop = []
    burstStopBelow = 0
    burstPlainFrom = 0x10000
    burstClock = setClock
    cpuReset()
    controlsReset()
    vdpReset()
    snReset()
    snSetClock(CPU_HZ, 90)
    totalCycles = 0
    frameT = 0
    frameCount = 0
    vblanked = false
    nmiLine = false
    cartEntered = false
end

## The end of the picture: the chip looks at its sprites and raises its flag, the program draws, and the interrupt is taken if it is allowed.
func endOfPicture()
    vblanked = true
    vdpFrameEnd()
    if vblankHook <> nil then
        vblankHook()
    end
    updateNmi()
end

## Runs `budget` T-states, or a little more (the instruction that crosses the end is finished); returns what it ran.
func machineRun(budget)
    var start = totalCycles
    var limit = start + budget
    while totalCycles < limit do
        var t = 0
        var bound = (vblanked and FRAME_T or VBLANK_T) - frameT
        if fastPaths and haltedFlag and not nmiPending then
            ## Nothing changes before the next event: the processor, halted, goes straight to it (or to the end of the budget).
            t = bound
            if limit - totalCycles < t then
                t = limit - totalCycles
            end
            t = ((t + 3) >> 2) << 2
            regR = (regR & 0x80) | ((regR + (t >> 2)) & 0x7F)
        else
            if fastPaths and not nmiPending and eiDelay == 0 and not haltedFlag then
                if limit - totalCycles < bound then
                    bound = limit - totalCycles
                end
                t = z80Burst(bound, totalCycles)
            end
            if t == 0 then
                t = step()
            end
        end
        totalCycles += t
        frameT += t
        if not vblanked and frameT >= VBLANK_T then
            endOfPicture()
        end
        if frameT >= FRAME_T then
            frameT -= FRAME_T
            vblanked = false
            frameCount += 1
        end
    end
    snRun(totalCycles)
    if regPC >= CART_START then
        cartEntered = true
    end
    return totalCycles - start
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────
## The console as it is: the processor, the two chips, the 1 KB of RAM and where it is in the frame. The BIOS and the cartridge are not part of it (the same program
## is loaded again), nor are the controllers (what is held is what the player holds now).

func machineState()
    var ram = []
    for i = 1, 0x400 do
        ram.push(mem[0x7000 + i])
    end
    return {cpu: cpuState(), vdp: vdpState(), sn: snState(), ram: ram, frameT: frameT, vblanked: vblanked, nmiLine: nmiLine, total: totalCycles, frames: frameCount, entered: cartEntered}
end

func machineStateValid(s)
    return isShaped(s, ["vblanked", "nmiLine", "entered"], {frameT: [0, FRAME_T], total: [0, 1 << 60], frames: [0, 1 << 40]}, {}) and cpuStateValid(s.cpu) and vdpStateValid(s.vdp)
        and snStateValid(s.sn) and isBytes(s.ram, 0x400) and s.total - s.sn.clock >= 0 and s.total - s.sn.clock < SN_CYCLES_PER_SAMPLE
end

## Puts the console back as `machineState` gave it (valid: `machineStateValid`).
func machineRestore(s)
    for i = 1, 0x400 do
        write8(0x6000 + i - 1, s.ram[i])
    end
    cpuRestore(s.cpu)
    vdpRestore(s.vdp)
    snRestore(s.sn)
    frameT = s.frameT
    vblanked = s.vblanked
    nmiLine = s.nmiLine
    totalCycles = s.total
    frameCount = s.frames
    cartEntered = s.entered
end
