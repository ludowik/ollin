## The Z80 (docs/samples/lib/z80.ol), checked against data it did not write: z80_cases.bin holds a few single-instruction cases for every
## opcode (3 for each of the main, CB and ED pages, 2 for each of the DD, FD, DDCB and FDCB pages: 3,796 in all), taken from the SingleStepTests
## project (github.com/SingleStepTests/z80, directory v1: cases made by an independent model of the real chip). A case is the state of the
## processor before (the registers of both sets, I, R, IX, IY, the internal MEMPTR and Q, the flip-flops), the memory it touches, the ports it
## uses, and the same after, plus the number of T-states. The data are random, so the flags that nobody documents (the bits 3 and 5, the half-carry
## of the block instructions, what a repeating INIR does) all turn up; the processor agrees with every one. tools/gen_z80_cases.py builds the file.
## Then the CP/M program `prelim.com`, which the exercisers `zexdoc.cim` and `zexall.cim` start with, and what the cases do not reach: the
## interrupts, HALT, the delay of EI and the fetch hook the video uses.

import "z80_testlib.ol"
import "z80.ol"

import "../lib/emu_testlib.ol"

## ── The cases ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

var data = file.read("z80_cases.bin")
var pos = 1

func u8()
    var v = data[pos]
    pos += 1
    return v
end

func u16()
    var v = data[pos] | (data[pos + 1] << 8)
    pos += 2
    return v
end

func readState()
    var s = {}
    s.a = u8()
    s.f = u8()
    s.b = u8()
    s.c = u8()
    s.d = u8()
    s.e = u8()
    s.h = u8()
    s.l = u8()
    s.i = u8()
    s.r = u8()
    s.pc = u16()
    s.sp = u16()
    s.ix = u16()
    s.iy = u16()
    s.af2 = u16()
    s.bc2 = u16()
    s.de2 = u16()
    s.hl2 = u16()
    s.wz = u16()
    s.iff1 = u8()
    s.iff2 = u8()
    s.im = u8()
    s.ei = u8()
    s.q = u8()
    return s
end

func readRam()
    var list = []
    for k = 1, u8() do
        var a = u16()
        list.push([a, u8()])
    end
    return list
end

busMapFlat()
var portsIn = []
var portsOut = []
ioIn = func(port)
    if #portsIn == 0 then
        return 0xFF
    end
    return portsIn.dequeue()
end
ioOut = func(port, v)
    portsOut.push([port, v])
end

var cases = 0
while pos <= #data do
    var ini = readState()
    var ram0 = readRam()
    var fin = readState()
    var ram1 = readRam()
    portsIn = []
    portsOut = []
    var expectOut = []
    for k = 1, u8() do
        var a = u16()
        var v = u8()
        if u8() == 0 then
            portsIn.push(v)
        else
            expectOut.push([a, v])
        end
    end
    var cycles = u8()
    for p in ram0 do
        mem[p[1] + 1] = p[2]
    end
    rg[1] = ini.b
    rg[2] = ini.c
    rg[3] = ini.d
    rg[4] = ini.e
    rg[5] = ini.h
    rg[6] = ini.l
    rg[7] = ini.f
    rg[8] = ini.a
    rg2[8] = ini.af2 >> 8
    rg2[7] = ini.af2 & 0xFF
    rg2[1] = ini.bc2 >> 8
    rg2[2] = ini.bc2 & 0xFF
    rg2[3] = ini.de2 >> 8
    rg2[4] = ini.de2 & 0xFF
    rg2[5] = ini.hl2 >> 8
    rg2[6] = ini.hl2 & 0xFF
    regI = ini.i
    regR = ini.r
    regPC = ini.pc
    regSP = ini.sp
    xy[1] = ini.ix
    xy[2] = ini.iy
    regWZ = ini.wz
    regQ = ini.q
    iff1 = ini.iff1
    iff2 = ini.iff2
    imMode = ini.im
    eiDelay = ini.ei
    haltedFlag = false
    irqLine = false
    nmiPending = false
    var name = "{mem[ini.pc + 1]:02X} {mem[ini.pc + 2]:02X} {mem[ini.pc + 3]:02X} {mem[ini.pc + 4]:02X}"
    check(name + " T-states", step(), cycles)
    checkHex(name + " A", rg[8], fin.a)
    checkHex(name + " F", rg[7], fin.f)
    checkHex(name + " B", rg[1], fin.b)
    checkHex(name + " C", rg[2], fin.c)
    checkHex(name + " D", rg[3], fin.d)
    checkHex(name + " E", rg[4], fin.e)
    checkHex(name + " H", rg[5], fin.h)
    checkHex(name + " L", rg[6], fin.l)
    checkHex(name + " PC", regPC, fin.pc)
    checkHex(name + " SP", regSP, fin.sp)
    checkHex(name + " IX", xy[1], fin.ix)
    checkHex(name + " IY", xy[2], fin.iy)
    checkHex(name + " I", regI, fin.i)
    checkHex(name + " R", regR, fin.r)
    checkHex(name + " MEMPTR", regWZ, fin.wz)
    checkHex(name + " Q", regQ, fin.q)
    checkHex(name + " AF'", (rg2[8] << 8) | rg2[7], fin.af2)
    checkHex(name + " BC'", (rg2[1] << 8) | rg2[2], fin.bc2)
    checkHex(name + " DE'", (rg2[3] << 8) | rg2[4], fin.de2)
    checkHex(name + " HL'", (rg2[5] << 8) | rg2[6], fin.hl2)
    check(name + " IFF1", iff1, fin.iff1)
    check(name + " IFF2", iff2, fin.iff2)
    check(name + " IM", imMode, fin.im)
    for p in ram1 do
        checkHex(name + " memory at {p[1]:X}", mem[p[1] + 1], p[2])
    end
    check(name + " writes to ports", portsOut.len(), expectOut.len())
    for k = 1, #expectOut do
        checkHex(name + " port address", portsOut[k][1], expectOut[k][1])
        checkHex(name + " port value", portsOut[k][2], expectOut[k][2])
    end
    for p in ram0 do
        mem[p[1] + 1] = 0
    end
    for p in ram1 do
        mem[p[1] + 1] = 0
    end
    cases += 1
end
check("every case was run", cases, 3796)
ioIn = nil
ioOut = nil

## ── A program: the preliminary test of the exercisers ────────────────────────────────────────────────────────────────────────

## Runs a CP/M program (loaded at 0100, the BDOS at 0005 with the two calls these programs use: print a character, print a string) until it
## jumps to 0000; returns what it printed.
func runCpm(file_name, limit)
    busMapFlat()
    for i = 1, 0x10000 do
        mem[i] = 0
    end
    var bytes = file.read(file_name)
    for i = 1, #bytes do
        mem[0x100 + i] = bytes[i]
    end
    mem[6] = 0xC9
    cpuReset()
    regPC = 0x100
    regSP = 0xF000
    var out = ""
    var steps = 0
    while steps < limit and regPC <> 0 do
        if regPC == 5 then
            if rg[2] == 2 then
                out += string.fromCode(rg[4])
            elseif rg[2] == 9 then
                var a = (rg[3] << 8) | rg[4]
                while mem[a + 1] <> 0x24 do
                    out += string.fromCode(mem[a + 1])
                    a += 1
                end
            end
        end
        step()
        steps += 1
    end
    return out, steps
end

var printed, steps = runCpm("prelim.com", 10000)
check("the preliminary test of the exercisers passes", printed.find("Preliminary tests complete") <> nil, true)
check("it runs to its end", steps < 10000, true)

## ── What the cases do not reach ──────────────────────────────────────────────────────────────────────────────────────────────

func boot(bytes)
    busMapFlat()
    for i = 1, 0x10000 do
        mem[i] = 0
    end
    for i = 1, #bytes do
        mem[i] = bytes[i]
    end
    cpuReset()
    regSP = 0x8000
end

## A non-maskable interrupt: 11 T-states, a call of 0066, the maskable ones off; taken once.
boot([0x00, 0x00])
iff1 = 1
iff2 = 1
nmiPending = true
check("an NMI takes 11 T-states", step(), 11)
checkHex("an NMI goes to 0066", regPC, 0x66)
check("and masks the maskable interrupts", iff1, 0)
check("but remembers them in IFF2", iff2, 1)
check("an NMI is taken once", nmiPending, false)
checkHex("it pushed the address it interrupted", read16(regSP), 0)

## A maskable interrupt in mode 1: a restart to 0038, 13 T-states; none while masked.
boot([0x00, 0x00, 0x00])
irqLine = true
imMode = 1
check("an interrupt is not taken while masked", step(), 4)
iff1 = 1
check("and is taken once the mask is lifted", step(), 13)
checkHex("in mode 1 it goes to 0038", regPC, 0x38)
check("it masks the interrupts", iff1, 0)
irqLine = false

## In mode 2 the vector is read from the table that I points to, at the byte the device puts on the bus (FF here).
boot([0x00])
mem[0x12FF + 1] = 0x78
mem[0x1300 + 1] = 0x56
regI = 0x12
imMode = 2
iff1 = 1
irqLine = true
check("an interrupt of mode 2 takes 19 T-states", step(), 19)
checkHex("and goes where the table says", regPC, 0x5678)
irqLine = false

## EI lets one more instruction run before an interrupt is taken.
boot([0xFB, 0x00, 0x00])
imMode = 1
irqLine = true
step()
check("the instruction after an EI runs first", step(), 4)
checkHex("it was the NOP", regPC, 2)
check("then the interrupt is taken", step(), 13)
irqLine = false

## HALT waits for an interrupt, and the interrupt returns to the instruction after it.
boot([0x76, 0x00])
step()
check("HALT halts", haltedFlag, true)
check("and goes on taking 4 T-states a cycle", step(), 4)
checkHex("without moving", regPC, 1)
iff1 = 1
imMode = 1
irqLine = true
step()
check("an interrupt ends it", haltedFlag, false)
checkHex("and pushes the address after the HALT", read16(regSP), 1)
irqLine = false

## The fetch hook sees the opcodes fetched from the upper half of the address space, which the video chip takes for characters.
busMapFlat()
for i = 1, 0x10000 do
    mem[i] = 0
end
cpuReset()
mem[0x8000 + 1] = 0x3C
regPC = 0x8000
var seen = []
fetchHook = func(a, op)
    seen.push([a, op])
    return 0
end
check("an instruction from the upper half is fetched through the hook", step(), 4)
check("which saw the address and the opcode", seen[1][1] == 0x8000 and seen[1][2] == 0x3C, true)
check("and replaced the instruction (a NOP: A did not change)", rg[8], 0xFF)
fetchHook = nil

print("z80: ALL GREEN")
