## The 6502 (docs/samples/oric/cpu6502.ol), checked against data it did not write: cpu6502_cases.bin holds 8 single-instruction cases for every
## opcode but the twelve that halt the processor, taken from the SingleStepTests project (github.com/SingleStepTests/65x02, the 6502 set, a
## sample of 10,000 per opcode that a reference implementation produced). A case is the registers and the memory it touches before, the same
## after, and the number of cycles: the data are random, flags and decimal mode included, so the page crossings, the wrap of the zero page
## and the decimal arithmetic all turn up. The same 6502 passed 400 cases for each opcode (97,600 in all) and Klaus Dormann's functional test
## (a program of 64 KB that runs 96 million cycles, GPL, not kept here); README.md says how far that goes.
## After that, the parts the cases do not reach: the interrupts, BRK, the reset, and the opcodes that halt.

import "cpu6502.ol"

import "../lib/emu_testlib.ol"

## ── The cases ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

var data = file.read("cpu6502_cases.bin")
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

busMapFlat()
var cases = 0
var written = []
for pass = 1, 2 do
    fastCpu = pass == 1
    pos = 1
    for op = 0, 255 do
        var n = u16()
        for t = 1, n do
            var ipc = u16()
            var is = u8()
            var ia = u8()
            var ix = u8()
            var iy = u8()
            var ip = u8()
            for k = 1, u8() do
                var addr = u16()
                mem[addr + 1] = u8()
                written.push(addr)
            end
            var fpc = u16()
            var fs = u8()
            var fa = u8()
            var fx = u8()
            var fy = u8()
            var fp = u8()
            var fram = []
            for k = 1, u8() do
                var addr = u16()
                fram.push([addr, u8()])
            end
            var cycles = u8()
            regPC = ipc
            regS = is
            regA = ia
            regX = ix
            regY = iy
            unpackFlags(ip)
            irqLine = false
            nmiPending = false
            var name = "opcode {op:02X} case {t}"
        if not fastCpu then
            name += " (every instruction by `execute`)"
        end
            check(name + " cycles", step(), cycles)
            checkHex(name + " PC", regPC, fpc)
            checkHex(name + " S", regS, fs)
            checkHex(name + " A", regA, fa)
            checkHex(name + " X", regX, fx)
            checkHex(name + " Y", regY, fy)
            checkHex(name + " flags", packFlags(0) & 0xCF, fp & 0xCF)
            for pair in fram do
                checkHex(name + " memory at {pair[1]:X}", mem[pair[1] + 1], pair[2])
            end
            for a in written do
                mem[a + 1] = 0
            end
            for pair in fram do
                mem[pair[1] + 1] = 0
            end
            written = []
            cases += 1
        end
    end
end
fastCpu = true
check("every opcode but the twelve that halt was run, by `cpuRun` and by `execute`", cases, 2 * 244 * 8)

## ── The two ways of running agree ────────────────────────────────────────────────────────────────────────────────────────────

## `cpuRun` does the common instructions itself and `execute` does all of them: from the same random state, with operands chosen to touch the edges (zero, the
## sign, the carry of a sum, the equal operands of a subtraction, the decimal mode), they must end in the same registers, flags, memory and cycles. The cases
## above have too few of each opcode to reach the edges. The pointer modes are left out, since their address can fall anywhere in the 64 KB, outside what is compared.
var seed = 1

func rnd(n)
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
    return (seed >> 8) % n
end

const EDGES = [0, 1, 0x7F, 0x80, 0xFF, 0x0F, 0xF0, 0x40, 0xC0]
const COMPARED = 0x400

func edgeByte()
    if rnd(3) == 0 then
        return rnd(256)
    end
    return EDGES[rnd(#EDGES) + 1]
end

func randomState(op, caseSeed)
    seed = caseSeed
    busMapFlat()
    for i = 1, COMPARED do
        mem[i] = edgeByte()
    end
    mem[0x600 + 1] = op
    mem[0x601 + 1] = edgeByte()
    mem[0x602 + 1] = rnd(3)
    regPC = 0x600
    regA = edgeByte()
    regX = edgeByte()
    regY = edgeByte()
    regS = rnd(256)
    unpackFlags(rnd(256))
    irqLine = false
    nmiPending = false
    totalCycles = 0
end

func finalState()
    var h = 0
    for i = 1, COMPARED do
        h = (h * 31 + mem[i]) & 0xFFFFFFF
    end
    return "{regA} {regX} {regY} {regS} {regPC} {packFlags(0)} {h}"
end

func runOne(op, caseSeed, fast)
    randomState(op, caseSeed)
    fastCpu = fast
    var cycles = nil
    try
        cycles = step()
    catch e
        cycles = e
    end
    fastCpu = true
    return "{cycles} {finalState()}"
end

var compared = 0
for op = 0, 255 do
    var mode = (decoded[op + 1] >> 8) & 0xF
    if mode <> Mode.IZX and mode <> Mode.IZY then
        for k = 1, 30 do
            var caseSeed = op * 1000 + k
            check("opcode {op:02X} state {k}: `cpuRun` does what `execute` does", runOne(op, caseSeed, true), runOne(op, caseSeed, false))
            compared += 1
        end
    end
end
check("every opcode without a pointer mode (32 of them) was compared", compared, (256 - 32) * 30)

## ── What the cases do not reach ──────────────────────────────────────────────────────────────────────────────────────────────

func boot(at, bytes)
    busMapFlat()
    for i = 0, 0xFFFF do
        mem[i + 1] = 0
    end
    for i = 1, #bytes do
        mem[at + i] = bytes[i]
    end
    mem[0xFFFC + 1] = at & 0xFF
    mem[0xFFFD + 1] = at >> 8
    mem[0xFFFE + 1] = 0x00
    mem[0xFFFF + 1] = 0x90
    mem[0xFFFA + 1] = 0x00
    mem[0xFFFB + 1] = 0xA0
    cpuReset()
end

boot(0x0200, [0xEA])
checkHex("reset takes the PC from the vector", regPC, 0x0200)
checkHex("reset puts the stack pointer at FD", regS, 0xFD)
check("reset masks the interrupts", fI, 1)

## An interrupt pushes the PC and the flags (B clear), masks IRQ and takes 7 cycles.
boot(0x0200, [0xEA, 0xEA])
fI = 0
fC = 1
irqLine = true
check("an IRQ takes 7 cycles", step(), 7)
checkHex("an IRQ goes to its vector", regPC, 0x9000)
check("and masks IRQ", fI, 1)
checkHex("the pushed flags have B clear and bit 5 set", mem[0x100 + 0xFB + 1], 0x21)
checkHex("the pushed PC is the next instruction", mem[0x100 + 0xFC + 1] | (mem[0x100 + 0xFD + 1] << 8), 0x0200)
irqLine = false

## A masked IRQ waits; the level is still there when the mask is lifted.
boot(0x0200, [0x58, 0xEA])
irqLine = true
check("an IRQ is not taken while masked", step(), 2)
checkHex("the CLI ran", regPC, 0x0201)
check("and is taken once the mask is lifted", step(), 7)
irqLine = false

## An NMI is taken whatever the mask says, and only once.
boot(0x0200, [0xEA, 0xEA])
nmiPending = true
check("an NMI takes 7 cycles", step(), 7)
checkHex("and goes to its own vector", regPC, 0xA000)
check("an NMI is taken once", nmiPending, false)

## BRK pushes the address after its padding byte, with B set, and RTI brings the flags and the PC back.
boot(0x0200, [0x00, 0xFF, 0xEA])
mem[0x9000 + 1] = 0x40
fI = 0
fC = 1
check("BRK takes 7 cycles", step(), 7)
checkHex("BRK goes through the IRQ vector", regPC, 0x9000)
checkHex("BRK pushes the flags with B set", mem[0x100 + 0xFB + 1], 0x31)
checkHex("and the address after the padding byte", mem[0x100 + 0xFC + 1] | (mem[0x100 + 0xFD + 1] << 8), 0x0202)
check("RTI takes 6 cycles", step(), 6)
checkHex("RTI returns after the padding byte", regPC, 0x0202)
check("and restores the carry", fC, 1)

## A JAM opcode halts a real processor: here it stops with an error that names the address.
boot(0x0200, [0x02])
check("a halting opcode is refused with its address", failure(func() step() end), "illegal opcode 02 at 0200")

## The accumulator forms of the shifts work on A, a zero included (zero is false in Ollin: an `A or memory` would read the memory instead).
for op in [0x0A, 0x4A, 0x2A, 0x6A] do
    boot(0x0200, [op])
    mem[0x0000 + 1] = 0x4C
    mem[0x0200 + 1] = op
    regA = 0
    fC = 0
    step()
    checkHex("opcode {op:02X} on A = 0 leaves A at 0", regA, 0)
    check("opcode {op:02X} on A = 0 sets Z", fZ, 1)
end

print("oric cpu6502: ALL GREEN")
