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
## The tape is in tape.ol: the ROM's loading and saving routines are replaced by the machine, as an emulator of the Oric does.

import "../lib/keymatrix.ol"
import "bus.ol"
import "../lib/z80.ol"

const CPU_HZ = 3250000
const LINE_T = 207              ## T-states in a line
const FRAME_T = 64584           ## 312 lines: a frame a fiftieth of a second
const PIC_W = 32                ## bytes in a line of the picture: 256 pixels
const PIC_H = 256              ## lines of the picture that are kept: a program may draw more than the 192 of the 24 rows the ROM makes (ZX Chess has 31 rows)
const PIC_NORMAL = 192          ## the lines of the 24 rows of the ROM

global nmiOn = false
global vsyncOn = false
global lineT = 0                ## T-states into the current line
global totalCycles = 0
global lastPresent = 0          ## when the last picture was shown
global pix = [0].repeat(PIC_W * PIC_H)      ## the picture being drawn: byte c of line l is pix[l * 32 + c + 1]
global shown = [0].repeat(PIC_W * PIC_H)    ## the last whole picture
global frameCount = 0           ## how many pictures have been shown
global dirtyLines = [true].repeat(PIC_H)   ## line l + 1 of `shown` has changed since whoever draws it last looked (it clears the flag)
global changing = [false].repeat(PIC_H)    ## line l + 1 of the picture being drawn differs from the last whole one: it is only `dirtyLines` once that picture is shown
global shownLines = 0           ## lines the last whole picture had
global curEnds = [0].repeat(PIC_H)      ## how many characters each line of the picture being drawn has, and each line of the last one:
global shownEnds = [0].repeat(PIC_H)    ## a line that is shorter than it was has to be drawn again, its end is no longer there
global dispLine = 0             ## lines of the picture drawn so far in this frame
global dispCol = 0              ## characters drawn in this line
global passEnded = true         ## the last display fetch was a HALT: the next one begins a line
global trapTab = [false].repeat(0x400)      ## the addresses in the ROM that the machine does itself, for the tape
global fastPaths = true         ## the display and the wait loop are run in one go (`displayRun`, `waitLoopRun`); false runs everything instruction by instruction, which the tests compare with
global waitLoopPc = -1          ## where the ROM waits for a flag with BIT 0,(HL) and JR Z,-4 (see `waitLoopRun`), or -1 when this ROM has no such loop
global trapHook = nil           ## function(address) -> T-states, or nil when it is not its own: called at one of the addresses of trapTab

## ── The characters ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The text of a character code of the ZX81, which is not ASCII: the letters are 26 to 3F, the digits 1C to 25, 0 is a space and the signs are in `ZX_SIGNS`; the inverse-video
## bit (7) is ignored, and a character with no text of its own (a graphic, a keyword) is "?".
const ZX_SIGNS = {[0x0B]: string.fromCode(34), [0x0D]: "$", [0x0E]: ":", [0x0F]: "?", [0x10]: "(", [0x11]: ")", [0x14]: "=", [0x15]: "+", [0x16]: "-", [0x17]: "*", [0x18]: "/", [0x19]: ";", [0x1A]: ",", [0x1B]: "."}

func zxChar(code)
    var v = code & 0x7F
    if v >= 0x26 and v <= 0x3F then
        return string.fromCode(65 + v - 0x26)
    elseif v >= 0x1C and v <= 0x25 then
        return string.fromCode(48 + v - 0x1C)
    elseif v == 0 then
        return " "
    end
    return ZX_SIGNS[v] or "?"
end

## ── The video ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## Called for every opcode fetched from the upper half of the address space. A character code (bit 6 clear) is drawn, and the processor is given a
## NOP; anything else (the NEWLINE that ends a row) is run for real.
func videoFetch(a, op)
    if passEnded then
        passEnded = false
        dispLine += 1
        dispCol = 0
    end
    if op == 0x76 then
        passEnded = true
        var l = dispLine - 1
        if l < PIC_H then
            curEnds[l + 1] = dispCol
            if shownEnds[l + 1] > dispCol then
                changing[l + 1] = true
            end
        end
        return op
    end
    if (op & 0x40) <> 0 then
        return op
    end
    var line = dispLine - 1
    if line < PIC_H and dispCol < PIC_W then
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

## A run of characters of the display file, which the processor takes for NOPs while the video chip draws them: the same as `step` and `videoFetch` do for
## each one, done for all of them at once, which is where half the instructions of a picture go. It runs only what cannot be told from the one-by-one way:
## it stops before the line ends (the interrupt that line brings is taken by the next `step`), before the budget `limitT` is spent, before R lets the
## maskable interrupt in when the interrupts are allowed (the display routine keeps bit 6 of R set for a row), and at the first byte that is not a
## character (the NEWLINE that ends the row). Returns the T-states it ran, or 0 when the processor is not at a character of the display file.
func displayRun(limitT)
    var a = regPC
    if (a & 0x8000) == 0 or nmiPending or haltedFlag or eiDelay <> 0 then
        return 0
    end
    if (mem[(a & addrMask) + 1] & 0x40) <> 0 then
        return 0
    end
    var n = (limitT + 3) >> 2
    var toLine = (LINE_T - lineT + 3) >> 2
    if toLine < n then
        n = toLine
    end
    var r7 = regR & 0x7F
    if iff1 == 1 then
        if (regR & 0x40) == 0 then
            return 0
        end
        if 0x80 - r7 < n then
            n = 0x80 - r7
        end
    end
    if 0x10000 - a < n then
        n = 0x10000 - a
    end
    if passEnded then
        passEnded = false
        dispLine += 1
        dispCol = 0
    end
    var line = dispLine - 1
    var col = dispCol
    var k = 0
    if line < PIC_H then
        var glyphs = ((regI & 0xFE) << 8) | (line & 7)
        var base = line * PIC_W + 1
        var changed = false
        while k < n do
            var op = mem[((a + k) & addrMask) + 1]
            if (op & 0x40) <> 0 then
                break
            end
            if col < PIC_W then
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
        end
        if changed then
            changing[line + 1] = true
        end
    else
        while k < n do
            if (mem[((a + k) & addrMask) + 1] & 0x40) <> 0 then
                break
            end
            col += 1
            k += 1
        end
    end
    dispCol = col
    regPC = (a + k) & 0xFFFF
    regR = (regR & 0x80) | ((regR + k) & 0x7F)
    regQ = 0
    cpuPfx = 0
    return k << 2
end

## The ROM waits for the end of the picture in a loop of two instructions, BIT 0,(HL) and JR Z back to the BIT, which is most of what it does at the prompt
## (a quarter of the T-states). Nothing but an interrupt changes what it looks at, so, as a HALT is, the loop is run in one go: as many of its rounds as
## can be told from running them one by one, that is as many whole rounds as end before the line does (its interrupt is for the next `step`), before the budget
## `limitT` is spent, and before R lets the maskable interrupt in when the interrupts are allowed. It starts only at a steady state, the one where the
## last jump has brought the processor back here (MEMPTR is then the address of the loop, and a round leaves everything but R and the clock as it was).
## Returns the T-states run, or 0 when it is not the loop, not the steady state, or not a whole round.
const WAIT_ROUND_T = 24                 ## BIT n,(HL) takes 12 and the JR that is taken 12
func waitLoopRun(limitT)
    if regWZ <> waitLoopPc or nmiPending or haltedFlag or eiDelay <> 0 then
        return 0
    end
    if (mem[(((rg[5] << 8) | rg[6]) & addrMask) + 1] & 1) <> 0 then
        return 0
    end
    var n = (LINE_T - 1 - lineT) // WAIT_ROUND_T
    var byBudget = (limitT - 1) // WAIT_ROUND_T
    if byBudget < n then
        n = byBudget
    end
    var r7 = regR & 0x7F
    if iff1 == 1 then
        if (regR & 0x40) == 0 or r7 > 0x7D then
            return 0
        end
        var byIrq = (0x7F - r7 - 2) // 3 + 1
        if byIrq < n then
            n = byIrq
        end
    end
    if n < 1 then
        return 0
    end
    regR = (regR & 0x80) | ((r7 + 3 * n) & 0x7F)
    return n * WAIT_ROUND_T
end

## The picture is whole: it is shown, and the next one starts blank.
func presentFrame()
    if dispLine > 0 then
        for l = dispLine + 1, shownLines do
            dirtyLines[l] = true
        end
        for l = 1, PIC_H do
            if changing[l] then
                dirtyLines[l] = true
                changing[l] = false
            end
        end
        shownLines = math.min(dispLine, PIC_H)
        shownEnds = curEnds
        curEnds = [0].repeat(PIC_H)
        shown = pix
        pix = [0].repeat(PIC_W * PIC_H)
        frameCount += 1
    end
    dispLine = 0
    dispCol = 0
    passEnded = true
    lastPresent = totalCycles
end

## ── The ports ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## IN: any port with bit 0 clear is the keyboard (and starts the vertical sync when the NMI generator is off, which is when the picture is whole).
func ioInZx81(port)
    if (port & 1) == 0 then
        if not nmiOn and not vsyncOn then
            vsyncOn = true
            presentFrame()
        end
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

## OUT: FD turns the NMI generator off, FE on; any output ends the vertical sync.
func ioOutZx81(port, v)
    var low = port & 0xFF
    if low == 0xFD then
        nmiOn = false
    elseif low == 0xFE then
        nmiOn = true
    end
    vsyncOn = false
end

## ── The machine ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The machine as it is at power-on, with the ROM loaded by loadRom. The RAM is cleared.
func machineReset()
    busMapZx81()
    busClearRam()
    ioIn = ioInZx81
    ioOut = ioOutZx81
    fetchHook = videoFetch
    cpuReset()
    clearKeys()
    nmiOn = false
    vsyncOn = false
    lineT = 0
    totalCycles = 0
    lastPresent = 0
    pix = [0].repeat(PIC_W * PIC_H)
    shown = [0].repeat(PIC_W * PIC_H)
    frameCount = 0
    dispLine = 0
    dispCol = 0
    passEnded = true
    waitLoopPc = -1
    if fastPaths and mem[0x4CF + 1] == 0xCB and mem[0x4D0 + 1] == 0x46 and mem[0x4D1 + 1] == 0x28 and mem[0x4D2 + 1] == 0xFC then
        waitLoopPc = 0x4CF
    end
end

## The maskable interrupt of the ZX81 is not a line of its own: the video chip pulls it low whenever the refresh address, which the processor puts on the
## bus after each instruction fetch, has its bit 6 low, that is while bit 6 of R is. So it is asked for during half of the 128 values R goes through
## (the ROM keeps it for the display, which is why a program that waits with interrupts allowed is woken so soon).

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
            if nmiOn and LINE_T - lineT < t then
                t = LINE_T - lineT
            end
            if iff1 == 1 then
                var r7 = regR & 0x7F
                var toInt = 4
                if r7 >= 0x40 then
                    toInt = (0x80 - r7) * 4
                end
                if toInt < t then
                    t = toInt
                end
            end
            t = ((t + 3) >> 2) << 2
            regR = (regR & 0x80) | ((regR + (t >> 2)) & 0x7F)
        else
            var taken = nil
            if regPC < 0x400 and trapTab[regPC + 1] and trapHook <> nil then
                taken = trapHook(regPC)
            end
            if taken == nil then
                if (regPC & 0x8000) <> 0 then
                    if fastPaths then
                        t = displayRun(limit - totalCycles)
                    end
                elseif regPC == waitLoopPc then
                    t = waitLoopRun(limit - totalCycles)
                end
                if t == 0 then
                    t = step()
                end
            else
                t = taken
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

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────

## The machine as it is: the processor, the RAM that is plugged in, the video's counters and the two pictures (the one being drawn and the last whole one). The ROM is
## not part of it, and neither are the keys, which are read again.
func machineState()
    var ram = []
    for i = ramLo + 1, ramHi + 1 do
        ram.push(mem[i])
    end
    return {cpu: cpuState(), ramKb: ramKb, ram: ram, pix: pix.copy(), shown: shown.copy(), nmiOn: nmiOn, vsyncOn: vsyncOn, passEnded: passEnded, lineT: lineT,
            total: totalCycles, lastPresent: lastPresent, frames: frameCount, dispLine: dispLine, dispCol: dispCol, shownLines: shownLines}
end

## Whether `s` is what `machineState` gives for the RAM that is plugged in now.
func machineStateValid(s)
    return typeof(s) == "map" and cpuStateValid(s.cpu) and s.ramKb == ramKb and isBytes(s.ram, ramHi - ramLo + 1) and isBytes(s.pix, PIC_W * PIC_H)
        and isBytes(s.shown, PIC_W * PIC_H)
        and isShaped(s, ["nmiOn", "vsyncOn", "passEnded"], {lineT: [0, 100000], total: [0, 1 << 60], lastPresent: [0, 1 << 60], frames: [0, 1 << 40], dispLine: [0, 100000],
            dispCol: [0, 100000], shownLines: [0, PIC_H]}, {})
end

## Puts the machine back as `machineState` gave it (valid: `machineStateValid`), with the ROM it has. What the picture last showed is drawn again.
func machineRestore(s)
    for i = 1, #s.ram do
        mem[ramLo + i] = s.ram[i]
    end
    cpuRestore(s.cpu)
    for i = 1, PIC_W * PIC_H do
        pix[i] = s.pix[i]
        shown[i] = s.shown[i]
    end
    nmiOn = s.nmiOn
    vsyncOn = s.vsyncOn
    passEnded = s.passEnded
    lineT = s.lineT
    totalCycles = s.total
    lastPresent = s.lastPresent
    frameCount = s.frames
    dispLine = s.dispLine
    dispCol = s.dispCol
    shownLines = s.shownLines
    for l = 1, PIC_H do
        dirtyLines[l] = true
        changing[l] = true
        curEnds[l] = 0
        shownEnds[l] = 0
    end
    clearKeys()
end
