## The Amstrad CPC 6128 as a whole: the Z80 at 4 MHz, the memory (bus.ol), the video chip and the interrupts (raster.ol), the keyboard, the sound chip and the ports between them, and the disk drive (disk.ol).
## The picture is made in video.ol, which this file does not know.
##
## A port is chosen by the address lines that are LOW, and a program may choose several at once:
##  - 7Fxx, the gate array: the two high bits of the byte say what it is for: 00 the pen to colour, 01 its colour, 10 the mode of the picture and the ROMs, 11 the banks of RAM;
##  - BCxx to BFxx, the video chip: a register's number, its value, nothing, its reading;
##  - DFxx, the upper ROM that is read;
##  - F4xx to F7xx, an 8255: the port A is the sound chip's data, B what the machine says of itself (the vertical pulse in bit 0), C the row of the keyboard and the lines of the sound chip;
##  - FA7E, FB7E, FB7F, the disk drive.
## Not modelled: the tape, the printer, the sound chip's own memory of what the 8255 drives while it is an input.

import "../lib/keymatrix.ol"
import "../lib/psg.ol"
import "bus.ol"
import "z80_times.ol"
import "../lib/z80.ol"
import "raster.ol"
import "disk.ol"

const CPU_HZ = 4000000
const FRAME_T = FRAME_LINES * 64 * T_CHAR
const AY_CUT_HZ = 30            ## the capacitor between the sound chip and the amplifier
const BUS_IDLE = 0xFF           ## what a port that nothing answers reads
const LINE_T_MOST = 256 * T_CHAR + 100  ## the longest line the video chip makes, and an instruction
const PENS = 17                 ## the 16 pens and the border
const BORDER = 16
const KEY_ROWS = 10
## What port B says beside the pulse: an Amstrad (bits 1 to 3), 50 Hz (4), no expansion (5); the printer is not ready (6).
const PORT_B = 0x7E

global pens = [0].repeat(PENS)  ## the colour of each, 0 to 31 as the gate array numbers them
global pen = 0                  ## the one a colour is given to
global modeAsked = 1            ## the mode of the lines to come
global ppiA = 0
global ppiC = 0
global ppiControl = 0x9B        ## which of its ports are inputs: all at power-on
global onColour = nil           ## function(): the colour of a pen is about to change

func gateWrite(v)
    switch v >> 6
    case 0
        pen = if (v & 16) <> 0 then BORDER else v & 15
    case 1
        if pens[pen + 1] <> (v & 31) then
            rasterSync(totalCycles)
            onColour?()
            pens[pen + 1] = v & 31
        end
    case 2
        rasterSync(totalCycles)
        modeAsked = v & 3
        selectView((if (v & 4) == 0 then LOWER else 0) | (if (v & 8) == 0 then UPPER else 0))
        if (v & 16) <> 0 then
            interruptReset()
        end
    else
        if (v & 7) <> busLayout then
            selectLayout(v & 7)
        end
    end
end

## The row of the keyboard that port C selects, a 0 for a key that is down.
func keyboardPins()
    var row = ppiC & 15
    if row >= KEY_ROWS then
        return 0xFF
    end
    return ~keyRows[row + 1] & 0xFF
end

## The two high bits of port C are the lines of the sound chip: 3 latches the number of a register, 2 writes it, 1 reads it.
func soundLines()
    psgBusStep(ppiC >> 6, ppiA, 0, totalCycles >> 2)
end

func ppiWrite(which, v)
    switch which
    case 0
        ppiA = v
        if (ppiC >> 6) >= 2 then
            psgBus = 0
            soundLines()
        end
    case 2
        ppiC = v
        soundLines()
    case 3
        if (v & 0x80) <> 0 then
            ppiControl = v
            ppiA = 0
            ppiC = 0
        else
            var bit = 1 << ((v >> 1) & 7)
            ppiC = if (v & 1) <> 0 then ppiC | bit else ppiC & ~bit
        end
        soundLines()
    end
end

func ppiRead(which)
    switch which
    case 0
        if (ppiControl & 0x10) == 0 then
            return ppiA
        end
        if (ppiC >> 6) == 1 then
            return psgGet(psgLatch, keyboardPins())
        end
    case 1
        rasterSync(totalCycles)
        return PORT_B | (if vsyncLeft > 0 then 1 else 0)
    case 2
        return ppiC
    end
    return BUS_IDLE
end

func ioOutCpc(port, v)
    if (port & 0xC000) == 0x4000 then
        gateWrite(v)
    end
    if (port & 0x4000) == 0 then
        switch (port >> 8) & 3
        case 0
            crtcReg = v & 31
        case 1
            rasterSync(totalCycles)
            crtcWrite(v)
            burstLeave = true
        end
    end
    if (port & 0x2000) == 0 then
        selectUpper(v)
    end
    if (port & 0x0800) == 0 then
        ppiWrite((port >> 8) & 3, v)
    end
    if (port & 0x0480) == 0 then
        diskPortOut(port, v)
    end
end

func ioInCpc(port)
    var v = BUS_IDLE
    if (port & 0x4300) == 0x0300 then
        v = v & crtcRead()
    end
    if (port & 0x0800) == 0 then
        v = v & ppiRead((port >> 8) & 3)
    end
    if (port & 0x0480) == 0 then
        v = v & diskPortIn(port)
    end
    return v
end

## The bit 0 of the port B follows the vertical pulse, and nothing else changes.
func ioSteadyCpc(port, clock)
    if (port & 0xFF00) <> 0xF500 then
        return 0, 0
    end
    rasterSync(clock)
    return ppiRead(1), lineT + lineLength * (if vsyncLeft > 0 then vsyncLeft else linesToPulse()) - 1 - clock
end

## The machine as it is at power-on, with the ROMs loaded by loadRoms. The RAM is cleared.
func machineReset()
    busReset()
    ioIn = ioInCpc
    ioOut = ioOutCpc
    irqAck = interruptTaken
    ioSteady = ioSteadyCpc
    plainReads = true
    cpuReset()
    totalCycles = 0
    pens = [0].repeat(PENS)
    pen = 0
    modeAsked = 1
    ppiA = 0
    ppiC = 0
    ppiControl = 0x9B
    psgSetClock(CPU_HZ >> 2, AY_CUT_HZ)
    psgReset()
    rasterReset()
    diskReset()
end

## Runs `budget` T-states, or a little more (the instruction that crosses the end is finished); returns what it ran.
func machineRun(budget)
    var start = totalCycles
    var limit = start + budget
    while totalCycles < limit do
        rasterSync(totalCycles)
        var bound = limit - totalCycles
        if not displayOn or (not lineEndSeen and (vsyncWait > 0 or intLines == LINES_INT - 1)) then
            bound = math.min(bound, rasterWait(totalCycles))
        end
        if displayOn then
            bound = math.min(bound, lineT + lineLength - totalCycles)       ## the picture is read line by line (video.ol): what the program writes behind the beam must not show before the next one
        end
        totalCycles += z80Advance(bound)
    end
    psgRun(totalCycles >> 2)
    return totalCycles - start
end

## The machine as it is, for a snapshot. The keys are read again.
func machineState()
    rasterSync(totalCycles)
    return {cpu: cpuState(), raster: rasterState(), disk: diskState(), psg: psgState(), ram: busRam(), layout: busLayout, view: busView, rom: upperRom, pens: pens.copy(), pen: pen, asked: modeAsked,
            a: ppiA, c: ppiC, control: ppiControl, total: totalCycles}
end

func machineStateValid(s)
    return isShaped(s, [], {layout: [0, 7], view: [0, 3], rom: [0, 255], pen: [0, BORDER], asked: [0, 3], a: [0, 255], c: [0, 255], control: [0, 255], total: [0, 1 << 60]}, {}) and upperRoms.has(s.rom) and isWholes(s.pens, PENS, 0, 31) and isBytes(s.ram, BANKS * BANK) and cpuStateValid(s.cpu) and rasterStateValid(s.raster) and diskStateValid(s.disk)
        and isWhole(s.total - s.raster.lineT, 0, LINE_T_MOST) and psgStateValid(s.psg) and psgInStep(s.psg, s.total >> 2)
end

func machineRestore(s)
    cpuRestore(s.cpu)
    rasterRestore(s.raster)
    diskRestore(s.disk)
    psgRestore(s.psg)
    busLayout = s.layout
    busSetRam(s.ram)
    showUpper(s.rom)
    selectView(s.view)
    pens = s.pens.copy()
    pen = s.pen
    modeAsked = s.asked
    ppiA = s.a
    ppiC = s.c
    ppiControl = s.control
    totalCycles = s.total
end
