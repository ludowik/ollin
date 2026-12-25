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
    mem.overwrite(0x101, bytes)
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
    mem.overwrite(1, bytes)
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

## ── The loop that runs a program (z80Burst) gives what `step` gives ──────────────────────────────────────────────────────────────
## The same random machine is run twice for `bound` T-states: instruction by instruction through `step`, and through `z80Burst`. The T-states it took, every register of
## both sets, the stack pointer, the program counter, MEMPTR, Q, R, the flip-flops, the stores it made, the port accesses with the clock they were made at, and
## the memory the program lives in must come out alike. Most of the opcodes are those the loop does itself, the rest go through `step` from inside it.
var seedT = 20250611

func rndT(n)
    seedT = (seedT * 1103515245 + 12345) & 0x7FFFFFFF
    return (seedT >> 8) % n
end

var burstOps = [0x00, 0x01, 0x11, 0x21, 0x31, 0x02, 0x12, 0x0A, 0x1A, 0x03, 0x13, 0x23, 0x33, 0x0B, 0x1B, 0x2B, 0x3B, 0x04, 0x0C, 0x14, 0x1C, 0x24, 0x2C, 0x3C,
    0x05, 0x0D, 0x15, 0x1D, 0x25, 0x2D, 0x3D, 0x34, 0x35, 0x06, 0x0E, 0x16, 0x1E, 0x26, 0x2E, 0x3E, 0x36, 0x09, 0x19, 0x29, 0x39, 0x10, 0x18, 0x20, 0x28, 0x30, 0x38,
    0x22, 0x2A, 0x32, 0x3A, 0xC0, 0xC8, 0xD0, 0xD8, 0xE0, 0xE8, 0xF0, 0xF8, 0xC9, 0xC1, 0xD1, 0xE1, 0xF1, 0xC5, 0xD5, 0xE5, 0xF5, 0xC3, 0xC2, 0xCA, 0xD2, 0xDA,
    0xE2, 0xEA, 0xF2, 0xFA, 0xCD, 0xC4, 0xCC, 0xD4, 0xDC, 0xE4, 0xEC, 0xF4, 0xFC, 0xC6, 0xCE, 0xD6, 0xDE, 0xE6, 0xEE, 0xF6, 0xFE, 0xC7, 0xCF, 0xD7, 0xDF, 0xE7,
    0xEF, 0xF7, 0xFF, 0xD3, 0xDB, 0xE9, 0xEB, 0xF9, 0xF3, 0x37, 0x3F, 0x76, 0xFB, 0xD9, 0x08, 0x07, 0x0F, 0x17, 0x1F, 0xE3, 0x27, 0x2F, 0xED, 0xCB, 0xDD, 0xFD]
var ioStamps = []

func randomBurstMachine(plainFrom)
    mem = [0].repeat(0x10001)
    for i = 1, 0x800 do
        mem[i] = rndT(256)
    end
    for i = 0x101, 0x1FF do
        if rndT(10) < 8 then
            mem[i] = burstOps[rndT(#burstOps) + 1]
        end
        if mem[i - 1] == 0xED and rndT(2) == 0 then
            mem[i] = 0x42 + 8 * rndT(8) + rndT(2)       ## the arithmetic of the pairs and their loads
        end
    end
    for i = 0x201, 0x7FF do
        if rndT(3) == 0 then
            mem[i] = rndT(8)
        end
    end
    mem[0x1FF] = 0x18
    mem[0x200] = 0xFE
    cpuReset()
    for i = 1, 8 do
        rg[i] = rndT(256)
        rg2[i] = rndT(256)
    end
    for i = 1, 5, 2 do
        rg[i] = rndT(8)
    end
    rg[2] = rndT(256)
    xy[1] = rndT(0x800)
    xy[2] = rndT(0x800)
    regSP = 0x400 + rndT(0x300)
    regPC = 0x100
    regWZ = rndT(0x10000)
    regQ = rndT(2) * rndT(256)
    regR = rndT(256)
    iff1 = rndT(2)
    iff2 = rndT(2)
    imMode = 1
    if rndT(8) == 0 then
        rg[1] = 0
        rg[2] = rndT(4)
        rg[3] = 4
        rg[5] = 2
    end
    if rndT(3) == 0 then
        mem[0x101] = 0xED
        mem[0x102] = 0xB0
        rg[1] = 0
        rg[2] = 1 + rndT(60)
        if rndT(4) == 0 then
            mem[0x103] = 0xED
            mem[0x104] = 0xB0
        end
    end
    if rndT(6) == 0 then
        ## what the flags take from MEMPTR and from the flags of the instruction before: LD A,(2828) then BIT 0,(HL), and ADC HL,BC then SCF
        mem.overwrite(0x101, [0x3A, 0x28, 0x28, 0xCB, 0x46, 0xED, 0x4A, 0x37, 0x18, 0xFE])
    end
    if rndT(4) == 0 then
        regPC = 0x2A00
        mem[0x2A01] = 0xED
        mem[0x2A02] = 0xB0
        rg[1] = 0
        rg[2] = 1 + rndT(60)
    end
    plainReads = true
    burstStop = [false].repeat(0x400)
    burstStop[0x150] = true
    burstPlainFrom = plainFrom
end

func burstSignature(acc)
    var parts = ["{acc}", rg.join(","), rg2.join(","), xy.join(","), "{regSP} {regPC} {regWZ} {regQ} {regR} {iff1} {iff2} {haltedFlag} {eiDelay} {nmiPending}"]
    parts.push(ioStamps.join(","))
    var sum = 0
    for i = 1, 0x800 do
        sum = (sum * 31 + mem[i]) & 0xFFFFFFF
    end
    parts.push("{sum}")
    return parts.join(" | ")
end

busMapFlat()
ioIn = func(port)
    return (port * 7 + 3) & 0xFF
end
ioOut = func(port, v)
    ioStamps.push("{port}:{v}@{totalCycles}")
end
var burstTrials = 0
var burstRan = 0

## Runs one trial from the random state `state`; returns the signature of the run through `step`, that of the run through `z80Burst`, and the stores of each.
func burstTrial(state, bound, plainFrom)
    seedT = state
    ioStamps = []
    randomBurstMachine(plainFrom)
    writeLog = []
    var acc = 0
    while acc < bound do
        if burstStop[regPC + 1] then
            break
        end
        totalCycles = acc
        acc += step()
        if haltedFlag or eiDelay <> 0 then
            break
        end
    end
    var stepSig = burstSignature(acc)
    var stepLog = writeLog.join(",")
    seedT = state
    ioStamps = []
    randomBurstMachine(plainFrom)
    writeLog = []
    ## the machine's loop: the burst, and one instruction through `step` where the burst gives none (an instruction near the end of the address space)
    var ran = 0
    var stopped = false
    while ran < bound and not stopped do
        totalCycles = ran
        var did = z80Burst(bound - ran)
        ran += did
        if haltedFlag or eiDelay <> 0 then
            stopped = true
        elseif did == 0 then
            if burstStop[regPC + 1] then
                stopped = true
            else
                totalCycles = ran
                ran += step()
                if haltedFlag or eiDelay <> 0 then
                    stopped = true
                end
            end
        end
    end
    var burstSig = burstSignature(ran)
    var burstLog = writeLog.join(",")
    writeLog = nil
    burstRan += ran
    return [stepSig, burstSig, stepLog, burstLog]
end

for trial = 1, 1500 do
    var plainFrom = 0x10000
    if trial % 3 == 0 then
        plainFrom = 0x300
    end
    var bound = 1 + rndT(300)
    if trial % 5 == 0 then
        bound = 1 + rndT(40000)
    end
    var state = seedT
    var r = burstTrial(state, bound, plainFrom)
    burstTrials += 1
    if r[1] <> r[2] then
        var lo = 1
        var hi = bound
        while lo < hi do
            var mid = (lo + hi) // 2
            var rr = burstTrial(state, mid, plainFrom)
            if rr[1] <> rr[2] then
                hi = mid
            else
                lo = mid + 1
            end
        end
        burstTrial(state, lo - 1, plainFrom)
        var before = "pc {regPC}: {mem[regPC + 1]} {mem[regPC + 2]} {mem[regPC + 3]} {mem[regPC + 4]}"
        r = burstTrial(state, lo, plainFrom)
        assert(false, before + " "+ "the burst loop differs from step (trial {trial}, first at {lo} T-states): {r[1]} against {r[2]}")
    end
    if plainFrom == 0x10000 then
        assert(r[3] == r[4], "the burst loop made other stores than step (trial {trial}): {r[3]} against {r[4]}")
    end
    seedT = (state * 7 + trial) & 0x7FFFFFFF
end
check("the burst loop ran something in the trials", burstRan > 100000, true)
check("and it agreed with step in all of them", burstTrials, 1500)

## The same, one instruction at a time, for what the random programs seldom reach: every opcode alone, after DD and FD and on their CB page, on the bytes where the flags
## turn, with addresses on both sides of the end of the memory.
func oneMachine(code, value, ix, sp)
    cpuReset()
    for i = 1, 8 do
        rg[i] = (value * i + 3 * i) & 0xFF
        rg2[i] = 40 + i
    end
    rg[5] = 0x05
    rg[6] = 0xFF
    xy[1] = ix
    xy[2] = ix
    regSP = sp
    regPC = 0x100
    idxAddr = 0
    regWZ = 0x2828
    regQ = value
    iff1 = 1
    iff2 = 1
    mem.overwrite(0x101, code)
    for at in [0x5FF, ix + 0x12, ix - 0x7B, sp, sp + 1, sp - 1, sp - 2] do
        mem[(at & 0xFFFF) + 1] = value
    end
    ioStamps = []
    writeLog = []
end

func oneSignature(t, ix, sp)
    var cells = []
    for at in [0x5FF, ix + 0x12, ix - 0x7B, sp, sp + 1, sp - 1, sp - 2] do
        cells.push(mem[(at & 0xFFFF) + 1])
    end
    return "{t} {rg.join(",")} {rg2.join(",")} {xy.join(",")} {regSP} {regPC} {regWZ} {regQ} {regR} {iff1} {iff2} {haltedFlag} {eiDelay} {cells.join(",")} {ioStamps.join(",")}"
end

## The stores of a log that are below `limit`: those must go through `write8`, whatever else is stored straight into the memory.
func storesBelow(log, limit)
    return log.filter(func(entry) return entry.split(":")[1].number() < limit end).join(",")
end

func checkOne(code, value, ix, sp, bound = 1, plainFrom = 0x10000)
    burstPlainFrom = plainFrom
    oneMachine(code, value, ix, sp)
    var t = 0
    while t < bound do
        totalCycles = t
        t += step()
    end
    totalCycles = 0
    var want = oneSignature(t, ix, sp)
    var stores = storesBelow(writeLog, plainFrom)
    oneMachine(code, value, ix, sp)
    var got = oneSignature(z80Burst(bound), ix, sp)
    assert(got == want, "the burst loop differs from step on {code}, value {value}, IX {ix}, SP {sp}, {bound} T-states: {got} against {want}")
    assert(storesBelow(writeLog, plainFrom) == stores, "and it stores otherwise on {code}, SP {sp}: {writeLog} against {stores}")
end

burstStop = []
const TURNS = [0, 1, 0x0F, 0x10, 0x7F, 0x80, 0xFF]
for op = 0, 255 do
    for value in TURNS do
        checkOne([op, 0x12, 0x03, 0x37], value, 0x440, 0x700)
        for prefix in [0xDD, 0xFD] do
            for d in [0x12, 0x85] do
                checkOne([prefix, op, d, 0x9A], value, 0x440, 0x700)
                checkOne([prefix, 0xCB, d, op], value, 0x440, 0x700)
            end
        end
    end
    checkOne([0xDD, op, 0x12, 0x9A], 0x80, 0xFFFF, 0x700)
    checkOne([0xFD, op, 0x85, 0x9A], 0x80, 0x0010, 0x700)
    checkOne([0xDD, 0xCB, 0x85, op], 0x80, 0x0010, 0x700)
    checkOne([0xDD, op, 0x12, 0x9A], 0x80, 0, 0x700)
    ## a word pushed across the address from which a store is only a store, and across the end of the memory
    for sp in [0, 1, 2, 0x4FF, 0x500, 0x501, 0x502, 0x503, 0xFFFF] do
        checkOne([op, 0x12, 0x03, 0x37], 0x80, 0x440, sp, 1, 0x500)
    end
end

## A DJNZ that jumps to itself, whatever is left of it when the time is over, and one that jumps to another instruction.
for bound = 1, 80 do
    for value in [0, 1, 2, 3, 0xFD, 0xFE] do
        checkOne([0x10, 0xFE, 0x37, 0x18, 0xFE], value, 0x440, 0x700, bound)
        checkOne([0x00, 0x10, 0xFD, 0x18, 0xFE], value, 0x440, 0x700, bound)
    end
end
checkOne([0x10, 0xFE, 0x18, 0xFE], 0xFE, 0x440, 0x700, 5000)

## The loops in which a program waits for its interrupt, whatever is left of a turn when the time is over: a jump to itself, a byte read again until it is another, two of them, and
## loops that look like these and are not (they count, or test what the load does not set).
const WAITS = [
    [0x18, 0xFE], [0x3A, 0xFF, 0x05, 0xB7, 0x28, 0xFA], [0x3A, 0xFF, 0x05, 0xA7, 0x20, 0xFA], [0x7E, 0xFE, 0x01, 0x20, 0xFB], [0x7E, 0xB8, 0x20, 0xFC], [0x7E, 0xE6, 0x01, 0x28, 0xFB],
    [0x3A, 0xFF, 0x05, 0xB7, 0xC2, 0x00, 0x01, 0x3A, 0xFF, 0x05, 0xB7, 0x28, 0xF3], [0x3A, 0xFF, 0x05, 0xB7, 0xCA, 0x00, 0x01, 0x7E, 0xB7, 0x20, 0xF5], [0x7E, 0xB7, 0x20, 0x02, 0x7E, 0xA7, 0x28, 0xF8],
    [0x7E, 0x2C, 0xB7, 0x28, 0xFB], [0x7E, 0xB7, 0x30, 0xFC], [0x7E, 0x00, 0x00, 0x28, 0xFB]
]
for code in WAITS do
    for value in [0, 1, 2, 0xFF] do
        for bound = 1, 90 do
            checkOne(code, value, 0x440, 0x700, bound)
        end
        checkOne(code, value, 0x440, 0x700, 3000)
    end
end
oneMachine([0x7E, 0xB7, 0x28, 0xFC], 0, 0x440, 0x700)
burstStop = [false].repeat(0x400)
burstStop[0x101] = true
regPC = 0x101
rg[8] = 0
check("a loop that comes back to where the machine must act does not go past it", [z80Burst(3000), regPC].join(","), "16,256")
burstStop = []

## OUTI and OTIR: the last byte, the ones before, and a port that raises the interrupt, which ends the run.
for op in [0xA3, 0xB3] do
    for value in [0, 1, 2, 0x7F, 0x80, 0xFE, 0xFF] do
        for bound in [1, 17, 100, 9000] do
            checkOne([0xED, op, 0x18, 0xFC], value, 0x440, 0x700, bound)
        end
    end
end
var logPort = ioOut
ioOut = func(port, v) nmiPending = true end
oneMachine([0xED, 0xB3], 9, 0x440, 0x700)
check("an OTIR whose port raises the interrupt stops after one byte", z80Burst(3000), 21)
nmiPending = false
ioOut = logPort
writeLog = nil
regPC = 0xFFFC
check("an instruction of four bytes that ends with the memory is run", z80Burst(1) > 0, true)
regPC = 0xFFFD
check("one that might go on past its end is left to step, which wraps", z80Burst(1), 0)

## A port that looks at the clock finds it at its own instruction, one that is left to `step` too, and the clock is back for the machine to add what was run.
mem.overwrite(0x401, [0x00, 0xD3, 0x01, 0xED, 0x79, 0x00])
regPC = 0x400
totalCycles = 1000
ioStamps = []
z80Burst(28)
check("the clock at each port", ioStamps.map(func(s) return s.split("@")[2] end).join(","), "1004,1015")
check("and after the run", totalCycles, 1000)

## ── The state, for a snapshot ────────────────────────────────────────────────────────────────────────────────────────────────────
cpuReset()
rg[1] = 11
rg[8] = 200
rg2[3] = 33
xy[2] = 0xABCD
regSP = 0x7FF0
regPC = 0x1234
regR = 99
iff1 = 1
imMode = 2
haltedFlag = true
var saved = cpuState()
check("a state of the processor is valid", cpuStateValid(saved), true)
cpuReset()
check("a reset forgets it", regPC <> 0x1234, true)
cpuRestore(saved)
check("putting it back restores the registers", "{rg[1]} {rg[8]} {rg2[3]} {xy[2]} {regSP} {regPC} {regR} {iff1} {imMode} {haltedFlag}", "11 200 33 43981 32752 4660 99 1 2 true")
rg[1] = 0
check("the state is a copy: changing the registers afterwards leaves it as it was", saved.rg[1], 11)
var bad = cpuState()
bad.pc = 0x10000
check("a counter out of its range is not valid", cpuStateValid(bad), false)
bad = cpuState()
bad.rg = [1, 2, 3]
check("registers that are not 8 bytes are not valid", cpuStateValid(bad), false)
bad = cpuState()
bad.halted = 1
check("a flag that is not a boolean is not valid", cpuStateValid(bad), false)

print("z80: ALL GREEN")
