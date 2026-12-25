## The ZX81 as a whole: the Z80, the memory, the keyboard and the video, which is made of the processor itself. There is no video chip with a memory of
## its own. The picture is the display file, a list of the characters of the screen in the RAM, which the ROM runs AS CODE from the upper half of the
## address space: the video chip (the ULA) sees each instruction fetched there, takes the byte for a character code, gives the processor a NOP instead
## and draws the 8 pixels of the character for the line it is on (the character set, in the ROM at 1E00, is read at the address the I register and the
## code make). A row of the screen ends with a NEWLINE (76, which is a HALT and so is run for real), and each of the 8 lines of a row is one pass over it.
##
## What the machine models of this, and what it does not:
##  - the line: every 207 T-states. While the NMI generator is on (OUT to port FE turns it on, FD off), each line ends with a non-maskable interrupt,
##    which is what wakes the HALT at the end of a row and what the ROM counts the lines with;
##  - the picture: a pass over a row (from the first display fetch after a HALT to the next HALT) is a line of the picture, the 8 pixels of the byte
##    `pix[line, column]`; the picture is shown, as a whole, when the program reads the keyboard with the NMI generator off (which starts the vertical
##    sync). The black-and-white screen is 256 by 192 pixels, as the ROM draws it. The tricks that draw the picture themselves (pseudo high
##    resolution, WRX) are not modelled beyond what falls out of the processor's own timing;
##  - the keyboard: 8 half-rows of 5 keys, selected by the high byte of the port address (a 0 selects), read on port FE with a 0 for a key that is down;
##  - the memory: 1, 16, 32 or 48 KB of RAM, the ROM twice, the lower half seen again above it for fetches (bus.ol); no contention.
## The tape is in tape.ol: the ROM's loading and saving routines are replaced by the machine.

import "../lib/sinclairkeys.ol"
import "bus.ol"
import "../lib/z80.ol"

const CPU_HZ = 3250000
const LINE_T = 207              ## T-states in a line
const FRAME_T = 64584           ## 312 lines: a frame a fiftieth of a second
const PIC_W = 32                ## bytes in a line of the picture: 256 pixels
const PIC_H = 256               ## lines of the picture that are kept: a program may draw more than the 192 of the 24 rows the ROM makes (ZX Chess has 31 rows)
const PIC_NORMAL = 192          ## the lines of the 24 rows of the ROM
const BLANK = [0].repeat(PIC_W * PIC_H)

global nmiOn = false
global vsyncOn = false
global lineT = 0                ## T-states into the current line
global totalCycles = 0
global lastPresent = 0          ## when the last picture was shown
global pix = [0].repeat(PIC_W * PIC_H)      ## the picture being drawn: byte c of line l is pix[l * 32 + c + 1]
global shown = [0].repeat(PIC_W * PIC_H)    ## the last whole picture
global dirtyLines = [true].repeat(PIC_H)   ## line l + 1 of `shown` has changed since whoever draws it last looked (it clears the flag)
global changing = [false].repeat(PIC_H)    ## line l + 1 of the picture being drawn differs from the last whole one: it is only `dirtyLines` once that picture is shown
global shownLines = 0           ## lines the last whole picture had
global curEnds = [0].repeat(PIC_H)      ## how many characters each line of the picture being drawn has, and each line of the last one:
global shownEnds = [0].repeat(PIC_H)    ## a line that is shorter than it was has to be drawn again, its end is no longer there
global curMade = [0].repeat(PIC_H)      ## what each line of the picture being drawn was made of, and each line of the last one: the address of its characters and that of
global shownMade = [0].repeat(PIC_H)    ## its glyphs, in one number, or 0 when it is not known (`displayRun`)
global dispLine = 0             ## passes over the display file so far in this frame
global leadPasses = 0           ## how many of them came before the first line of a character: they are not lines of the picture (`beginPass`)
global syncEnd = 0              ## when the last vertical sync ended
global dispCol = 0              ## characters drawn in this line
global passEnded = true         ## the last display fetch was a HALT: the next one begins a line
global trapTab = [false].repeat(0x500)      ## the addresses in the ROM that the machine does itself: the tape (below 0400), and the wait loop
global fastPaths = true         ## what can be run in one go is (`machineRun`); false runs everything instruction by instruction, which the tests compare with
global waitLoopPc = -1          ## where the ROM waits for a flag with BIT 0,(HL) and JR Z,-4 (see `waitLoopRun`), or -1 when this ROM has no such loop
global romHandlers = false      ## this ROM has the interrupt handlers that `marginLineRun` and `rowLineRun` stand for
global trapHook = nil           ## function(address) -> T-states, or nil when the ROM is to run after all: called at one of the addresses of trapTab

## The video

## The first fetch after a HALT: the next pass begins. The video chip counts the lines from the end of the vertical sync, and the three low bits of that count are the
## line of the characters it draws, so where the first pass falls in it says which passes are not yet the first line of a character. The ROM waits 55 lines and runs the
## NEWLINE the display file begins with, on a line 7: the picture starts at the next. A program with a display routine of its own (ZX Chess) may start on a line 0.
func beginPass()
    if dispLine == 0 then
        leadPasses = -((totalCycles - syncEnd) // LINE_T) & 7
    end
    passEnded = false
    dispLine += 1
    dispCol = 0
end

## The NEWLINE that ends a row was fetched: the line of the picture has the characters drawn so far.
func endPass()
    passEnded = true
    var ended = dispLine - leadPasses
    if ended >= 1 and ended <= PIC_H then
        curEnds[ended] = dispCol
        if shownEnds[ended] > dispCol then
            changing[ended] = true
        end
    end
end

## Called for every opcode fetched from the upper half of the address space. A character code (bit 6 clear) is drawn, and the processor is given a
## NOP; anything else (the NEWLINE that ends a row) is run for real.
func videoFetch(a, op)
    if passEnded then
        beginPass()
    end
    if op == 0x76 then
        endPass()
    end
    if (op & 0x40) <> 0 then
        return op
    end
    var line = dispLine - 1 - leadPasses
    if line >= 0 and line < PIC_H and dispCol < PIC_W then
        var byte = mem[((((regI & 0xFE) << 8) | ((op & 0x3F) << 3) | (line & 7)) & addrMask) + 1]
        if (op & 0x80) <> 0 then
            byte = byte ~ 0xFF
        end
        var at = line * PIC_W + dispCol + 1
        if shown[at] <> byte then
            changing[line + 1] = true
        end
        pix[at] = byte
    end
    dispCol += 1
    return 0
end

## A run of characters of the display file, which the processor takes for NOPs while the video chip draws them, and the NEWLINE that ends it: the same as `step` and
## `videoFetch` do for each one, done for all of them at once, since they are half of the instructions of a picture. It runs only what cannot be told from the
## one-by-one way: it stops before the line ends when that brings an interrupt (taken by the next `step`), before the budget `limitT` is spent, and before R lets the
## maskable interrupt in when the interrupts are allowed (the display routine keeps bit 6 of R set for a row). A line made of the same characters as in the last picture,
## which nothing has written to since, is copied. Returns the T-states it ran, or 0 when the processor is not at the display file.
func displayRun(limitT)
    var a = regPC
    var first = mem[(a & addrMask) + 1]
    if ((first & 0x40) <> 0 and first <> 0x76) or haltedFlag or eiDelay <> 0 then
        return 0
    end
    var n = math.min((limitT + 3) >> 2, 0x10000 - a)
    if nmiOn then
        n = math.min(n, (LINE_T - lineT + 3) >> 2)
    end
    if iff1 == 1 then
        n = math.min(n, 0x80 - (regR & 0x7F))
    end
    if passEnded then
        beginPass()
    end
    var line = dispLine - 1 - leadPasses
    var glyphs = ((regI & 0xFE) << 8) | (line & 7)
    var base = line * PIC_W + 1
    var cols = 0                    ## the columns that are kept: none above the first line of the picture nor below the last
    var made = 0
    if line >= 0 and line < PIC_H then
        cols = PIC_W
        if dispCol == 0 and glyphs < ROM_SIZE then
            made = (a << 16) | glyphs
        end
    end
    var col = dispCol
    var k = 0
    if made <> 0 and shownMade[line + 1] == made then
        var long = shownEnds[line + 1]
        if long < n and lastChange[((a & addrMask) >> 5) + 1] < frameCount - 1 and lastChange[(((a + long) & addrMask) >> 5) + 1] < frameCount - 1 then
            pix.overwrite(base, shown, base, PIC_W)
            col = long
            k = long
        end
    end
    var changed = false
    var op = mem[((a + k) & addrMask) + 1]
    while k < n and (op & 0x40) == 0 do
        if col < cols then
            var byte = mem[((glyphs | ((op & 0x3F) << 3)) & addrMask) + 1]
            if (op & 0x80) <> 0 then
                byte = byte ~ 0xFF
            end
            var at = base + col
            if shown[at] <> byte then
                changed = true
            end
            pix[at] = byte
        end
        col += 1
        k += 1
        op = mem[((a + k) & addrMask) + 1]
    end
    if changed then
        changing[line + 1] = true
    end
    dispCol = col
    if k < n and op == 0x76 then
        if made <> 0 and k <= PIC_W then
            curMade[line + 1] = made
        end
        endPass()
        haltedFlag = true
        k += 1
    end
    regPC = (a + k) & 0xFFFF
    regR = (regR & 0x80) | ((regR + k) & 0x7F)
    regQ = 0
    cpuPfx = 0
    return k << 2
end

## The ROM waits for the end of the picture in a loop of two instructions, BIT 0,(HL) and JR Z back to the BIT, which is most of what it does at the prompt
## (a quarter of the T-states). Nothing but an interrupt changes what it looks at, so, as a HALT is, the loop is run in one go: as many of its instructions as
## begin before the line ends (its interrupt is for the next `step`) and before the budget `limitT` is spent. It starts only where the last jump has brought the
## processor back here (MEMPTR is then the address of the loop) with the interrupts masked, as the ROM has them; every BIT then leaves the same flags.
## Returns the T-states run, or 0 when it is not the loop.
const WAIT_T = 12               ## BIT n,(HL) and the JR that is taken, each
func waitLoopRun(limitT)
    if regWZ <> waitLoopPc or iff1 == 1 or haltedFlag or eiDelay <> 0 or (mem[((rg[5] << 8) | rg[6]) + 1] & 1) <> 0 then
        return 0
    end
    var n = (math.min(limitT, LINE_T - lineT) + WAIT_T - 1) // WAIT_T
    var half = n & 1                    ## the last one is a BIT: its JR is still to run
    rg[7] = (rg[7] & FC) | FH | FP | FZ
    regR = (regR & 0x80) | ((regR + 3 * (n >> 1) + 2 * half) & 0x7F)
    regPC = waitLoopPc + 2 * half
    regQ = half * rg[7]
    return n * WAIT_T
end

## The ROM's two interrupt handlers, each run in one go, the taking of the interrupt included: at a line of the margins (NMI) and at each of the 8 lines of a row (INT).
## They leave what their instructions leave, and are only for a ROM that has these bytes (`romHandlers`). They return the T-states run, or 0 when the processor would
## not go straight through: at the end of a count, or when the budget `limitT` ends before the last instruction.
const NMI_HANDLER = [0x08, 0x3C, 0xFA, 0x6D, 0x00, 0x28, 0x02, 0x08, 0xC9]
const INT_HANDLER = [0x0D, 0xC2, 0x45, 0x00, 0xE1, 0x05, 0xC8, 0xCB, 0xD9, 0xED, 0x4F, 0xFB, 0xE9, 0xD1, 0xC8, 0x18, 0xF8]

## The return address is pushed, and taken off again: it stays under the stack pointer. Returns whether it reads back as it was lastChange: the stack is in the RAM.
func leaveReturn()
    var sp = regSP
    if sp < RAM_START + 2 or sp > 0x8000 then
        return false
    end
    write8(sp - 1, regPC >> 8)
    write8(sp - 2, regPC & 0xFF)
    return true
end

## 0066: EX AF,AF'; INC A; JP M,006D; at 006D EX AF,AF'; RET.
func marginLineRun(limitT)
    var count = (rg2[8] + 1) & 0xFF
    if not romHandlers or count <= 0x80 or limitT <= 33 or not leaveReturn() then
        return 0
    end
    rg2[8] = count
    rg2[7] = (rg2[7] & FC) | SZ53[count + 1] | ((count & 0x0F) == 0 and FH or 0)
    nmiPending = false
    haltedFlag = false
    eiDelay = 0
    iff2 = iff1
    iff1 = 0
    regWZ = regPC
    regR = (regR & 0x80) | ((regR + 6) & 0x7F)
    regQ = 0
    return 43
end

## 0038: DEC C; JP NZ,0045; at 0045 POP DE; RET Z; JR 0041; at 0041 LD R,A; EI; JP (HL), which is the display file again.
func rowLineRun(limitT)
    var left = rg[2] - 1
    if not romHandlers or left < 1 or left > 0x7E or imMode == 2 or nmiOn or limitT <= 67 or not leaveReturn() then
        return 0
    end
    rg[3] = regPC >> 8
    rg[4] = regPC & 0xFF
    rg[2] = left
    rg[7] = (rg[7] & FC) | SZ53[left + 1] | FN | ((left & 0x0F) == 0x0F and FH or 0)
    haltedFlag = false
    iff2 = 1
    regWZ = 0x41
    regPC = (rg[5] << 8) | rg[6]
    regR = (rg[8] & 0x80) | ((rg[8] + 2) & 0x7F)
    regQ = 0
    return 71
end

func romHas(at, bytes)
    for i = 1, #bytes do
        if mem[at + i] <> bytes[i] then
            return false
        end
    end
    return true
end

## Nothing is known of what the lines were made of, nor of when the memory changed: it was replaced as a whole, and the count of the pictures too.
func forgetLines()
    curMade = [0].repeat(PIC_H)
    shownMade = [0].repeat(PIC_H)
    lastChange = [0].repeat(#lastChange)
end

## The picture is whole: it is shown, and the next one starts blank.
func presentFrame()
    if dispLine > 0 then
        var lines = math.clamp(dispLine - leadPasses, 0, PIC_H)
        for l = lines + 1, shownLines do
            dirtyLines[l] = true
        end
        for l = 1, PIC_H do
            if changing[l] then
                dirtyLines[l] = true
                changing[l] = false
            end
        end
        shownLines = lines
        ## The arrays of the last picture are used again for the next one: making new ones costs more than the rest of this function.
        var made = shownMade
        shownMade = curMade
        curMade = made.overwrite(1, BLANK, 1, PIC_H)
        var ends = shownEnds
        shownEnds = curEnds
        curEnds = ends.overwrite(1, BLANK, 1, PIC_H)
        var bytes = shown
        shown = pix
        pix = bytes.overwrite(1, BLANK)
        frameCount += 1
    end
    dispLine = 0
    dispCol = 0
    passEnded = true
    lastPresent = totalCycles
end

## The ports

## IN: any port with bit 0 clear is the keyboard (and starts the vertical sync when the NMI generator is off, which is when the picture is whole).
func ioInZx81(port)
    if (port & 1) == 0 then
        if not nmiOn and not vsyncOn then
            vsyncOn = true
            presentFrame()
        end
        return halfRows(port)
    end
    return 0xFF
end

## OUT: FD turns the NMI generator off, FE on; any output ends the vertical sync.
func ioOutZx81(port, v)
    var low = port & 0xFF
    if low == 0xFD then
        nmiOn = false
    elseif low == 0xFE then
        nmiOn = true
    end
    if vsyncOn then
        vsyncOn = false
        syncEnd = totalCycles
    end
end

## The machine

## The machine as it is at power-on, with the ROM loaded by loadRom. The RAM is cleared.
func machineReset()
    busMapZx81()
    busClearRam()
    ioIn = ioInZx81
    ioOut = ioOutZx81
    fetchHook = videoFetch
    plainReads = true
    burstStop = trapTab
    burstStopBelow = #trapTab
    burstClock = setClock
    burstAlias = ramMirror == 0 and addrMask or ramMirror - 1
    cpuReset()
    clearKeys()
    nmiOn = false
    vsyncOn = false
    lineT = 0
    totalCycles = 0
    lastPresent = 0
    pix = [0].repeat(PIC_W * PIC_H)
    shown = [0].repeat(PIC_W * PIC_H)
    shownLines = 0
    dirtyLines = [true].repeat(PIC_H)
    frameCount = 0
    forgetLines()
    dispLine = 0
    leadPasses = 0
    syncEnd = 0
    dispCol = 0
    passEnded = true
    waitLoopPc = -1
    romHandlers = romHas(0x66, NMI_HANDLER) and romHas(0x38, INT_HANDLER)
    if romHas(0x4CF, [0xCB, 0x46, 0x28, 0xFC]) then
        waitLoopPc = 0x4CF
    end
    trapTab[0x4CF + 1] = waitLoopPc >= 0
end

## The ports look at the clock (when a picture was shown, when the vertical sync ended), which the burst loop does not keep up to date between instructions.
func setClock(t)
    totalCycles = t
end

## The maskable interrupt of the ZX81 is not a line of its own: the video chip pulls it low whenever the refresh address, which the processor puts on the
## bus after each instruction fetch, has its bit 6 low, that is while bit 6 of R is. So it is asked for during half of the 128 values R goes through
## (the ROM keeps it for the display, which is why a program that waits with interrupts allowed is woken so soon).

## The instructions that can be run in one go from here, `limitT` T-states being left: returns the T-states run, or 0 when it is for `step`.
func runTogether(limitT)
    var t = 0
    if nmiPending then
        t = marginLineRun(limitT)
    elseif irqLine and iff1 == 1 and eiDelay == 0 then
        t = rowLineRun(limitT)
    elseif (regPC & 0x8000) <> 0 then
        t = displayRun(limitT)
    elseif regPC == waitLoopPc then
        t = waitLoopRun(limitT)
    end
    if t == 0 and iff1 == 0 and not nmiPending and eiDelay == 0 then
        ## Nothing interrupts the processor before the line ends. The interrupt line is raised so that the burst stops as soon as an instruction allows the
        ## interrupts: whether R asks for one is seen again in `machineRun`. The line bounds it with the NMI generator off too: a program may turn it on in the middle.
        irqLine = true
        t = z80Burst(math.min(limitT, LINE_T - lineT), totalCycles)
    end
    return t
end

## Runs instructions until at least `budget` T-states have gone by; returns the T-states actually run.
func machineRun(budget)
    var start = totalCycles
    var limit = start + budget
    while totalCycles < limit do
        var t = 0
        irqLine = (regR & 0x40) == 0
        if haltedFlag and not nmiPending and not (irqLine and iff1 == 1) then
            ## A HALT goes through 4 T-states and one refresh at a time; nothing changes until the next line (if the NMI generator is on) or
            ## until R reaches the values that ask for the interrupt (if the interrupts are allowed), so that is where the machine goes at once.
            t = limit - totalCycles
            if nmiOn then
                t = math.min(t, LINE_T - lineT)
            end
            if iff1 == 1 then
                t = math.min(t, (0x80 - (regR & 0x7F)) * 4)
            end
            t = z80HaltAdvance(t)
        else
            if regPC < 0x400 and trapTab[regPC + 1] then
                t = trapHook(regPC) or 0
            end
            if t == 0 and fastPaths then
                t = runTogether(limit - totalCycles)
            end
            if t == 0 then
                t = step()
            end
        end
        totalCycles += t
        lineT += t
        while lineT >= LINE_T do
            lineT -= LINE_T
            if nmiOn then
                nmiPending = true
            end
        end
    end
    if dispLine > 0 and totalCycles - lastPresent > 3 * FRAME_T then
        presentFrame()
    end
    return totalCycles - start
end

## The state, for a snapshot of the machine

## The machine as it is: the processor, the RAM that is plugged in, the video's counters and the two pictures (the one being drawn and the last whole one). The ROM is
## not part of it, and neither are the keys, which are read again.
func machineState()
    return {cpu: cpuState(), ramKb: ramKb, ram: blockOf(mem, RAM_START + 1, ramHi - RAM_START + 1), pix: pix.copy(), shown: shown.copy(), nmiOn: nmiOn, vsyncOn: vsyncOn, passEnded: passEnded, lineT: lineT,
            total: totalCycles, lastPresent: lastPresent, frames: frameCount, dispLine: dispLine, dispCol: dispCol, shownLines: shownLines,
            leadPasses: leadPasses, syncEnd: syncEnd}
end

## Whether `s` is what `machineState` gives for the RAM that is plugged in now.
func machineStateValid(s)
    return typeof(s) == "map" and cpuStateValid(s.cpu) and s.ramKb == ramKb and isBytes(s.ram, ramHi - RAM_START + 1) and isBytes(s.pix, PIC_W * PIC_H)
        and isBytes(s.shown, PIC_W * PIC_H)
        and isShaped(s, ["nmiOn", "vsyncOn", "passEnded"], {lineT: [0, 100000], total: [0, 1 << 60], lastPresent: [0, 1 << 60], frames: [0, 1 << 40], dispLine: [0, 100000],
            dispCol: [0, 100000], shownLines: [0, PIC_H]}, {})
        and (s.leadPasses == nil or isWhole(s.leadPasses, 0, 7)) and (s.syncEnd == nil or isWhole(s.syncEnd, 0, 1 << 60))
end

## Puts the machine back as `machineState` gave it (valid: `machineStateValid`), with the ROM it has. What the picture last showed is drawn again.
func machineRestore(s)
    mem.overwrite(RAM_START + 1, s.ram)
    busMirror()
    cpuRestore(s.cpu)
    pix.overwrite(1, s.pix)
    shown.overwrite(1, s.shown)
    nmiOn = s.nmiOn
    vsyncOn = s.vsyncOn
    passEnded = s.passEnded
    lineT = s.lineT
    totalCycles = s.total
    lastPresent = s.lastPresent
    frameCount = s.frames
    forgetLines()
    dispLine = s.dispLine
    dispCol = s.dispCol
    shownLines = s.shownLines
    ## A snapshot kept before these were known: the picture in progress is put right by the next one.
    leadPasses = s.leadPasses or 0
    syncEnd = s.total
    if s.syncEnd <> nil then
        syncEnd = s.syncEnd
    end
    dirtyLines = [true].repeat(PIC_H)
    changing = [true].repeat(PIC_H)
    curEnds = [0].repeat(PIC_H)
    shownEnds = [0].repeat(PIC_H)
    clearKeys()
end
