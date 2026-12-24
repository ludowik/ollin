## The SM83 (docs/samples/lib/sm83.ol), checked against data it did not write: sm83_cases.bin holds a few single-instruction cases for every opcode
## (3 for each of the 244 opcodes of the main page and the 256 of the CB page: 1,500 in all), taken from the SingleStepTests project
## (github.com/SingleStepTests/sm83, directory v1: cases made by an independent model of the real chip). A case is the state of the processor before, the
## memory it touches, the same after, and what the bus did in each machine cycle: the data are random, so the flags and the edge cases all turn up.
## The processor agrees with every one, down to the cycle in which each read and each write is made. tools/gen_sm83_cases.py builds the file.
## Then what the cases do not reach: the interrupts, HALT and its bug, the delay of EI, the opcodes that do not exist.

import "sm83_testlib.ol"
import "sm83.ol"

import "../lib/emu_testlib.ol"

## ── The cases ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

var data = file.read("sm83_cases.bin")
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
    s.pc = u16()
    s.sp = u16()
    s.ime = u8()
    s.extra = u8()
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

var cases = 0
while pos <= #data do
    var ini = readState()
    var ram0 = readRam()
    var fin = readState()
    var ram1 = readRam()
    var expected = []
    var count = u8()
    for k = 1, count do
        var a = u16()
        var v = u8()
        var kind = u8()
        if kind <> 0 then
            expected.push([k, a, v, kind])
        end
    end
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
    regPC = ini.pc
    regSP = ini.sp
    ime = ini.ime
    regIE = ini.extra
    regIF = 0
    eiDelay = 0
    haltedFlag = false
    haltBug = false
    crashed = false
    accessLog = []
    var opcode = mem[ini.pc + 1]
    var name = "{mem[ini.pc + 1]:02X} {mem[ini.pc + 2]:02X} {mem[ini.pc + 3]:02X}"
    var t = step()
    if opcode <> 0x76 and opcode <> 0x10 then
        check(name + " T-states", t, count * 4)
        check(name + " bus accesses", accessLog.len(), expected.len())
        for k = 1, #expected do
            for j = 1, 4 do
                check(name + " access {k}", accessLog[k][j], expected[k][j])
            end
        end
    end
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
    check(name + " IME", ime, fin.ime)
    check(name + " EI", eiDelay, fin.extra)
    for p in ram1 do
        checkHex(name + " memory at {p[1]:X}", mem[p[1] + 1], p[2])
    end
    for p in ram0 do
        mem[p[1] + 1] = 0
    end
    for p in ram1 do
        mem[p[1] + 1] = 0
    end
    cases += 1
end
check("every case was run", cases, 1500)

## ── What the cases do not reach ──────────────────────────────────────────────────────────────────────────────────────────────

## Starts a program at 0100 on a cleared memory, with the registers the boot ROM leaves.
func boot(bytes)
    for i = 1, 0x10000 do
        mem[i] = 0
    end
    for i = 1, #bytes do
        mem[0x100 + i] = bytes[i]
    end
    cpuReset()
    accessLog = []
end

## An interrupt takes 20 T-states, stacks the return address, jumps to its vector and clears its request.
boot([0x00])
regPC = 0x1234
regSP = 0xC010
ime = 1
regIE = 0x1F
regIF = 0x01
check("interrupt: T-states", step(), 20)
checkHex("interrupt: vector", regPC, 0x40)
checkHex("interrupt: SP", regSP, 0xC00E)
checkHex("interrupt: high byte", mem[0xC00F + 1], 0x12)
checkHex("interrupt: low byte", mem[0xC00E + 1], 0x34)
check("interrupt: request cleared", regIF, 0)
check("interrupt: switch off", ime, 0)

## The lowest bit has the priority, and each has its own vector.
boot([0x00])
ime = 1
regIE = 0x1F
regIF = 0x14
step()
checkHex("priority: timer before joypad", regPC, 0x50)
check("priority: only that request cleared", regIF, 0x10)
ime = 1
step()
checkHex("priority: then the joypad", regPC, 0x60)

## With the switch off a request is not taken and the instruction runs.
boot([0x3C])
regIE = 0x01
regIF = 0x01
check("no switch: the instruction runs", step(), 4)
checkHex("no switch: PC", regPC, 0x101)
checkHex("no switch: A", rg[8], 0x02)

## An interrupt that is not allowed is not taken.
boot([0x00])
ime = 1
regIE = 0x00
regIF = 0x01
step()
checkHex("not allowed: PC", regPC, 0x101)

## EI takes effect after the instruction that follows it.
boot([0xFB, 0x3C, 0x3C])
regIE = 0x01
regIF = 0x01
step()
check("EI: the switch is not yet on", ime, 0)
step()
check("EI: on after the next instruction", ime, 1)
checkHex("EI: that instruction ran", rg[8], 0x02)
check("EI: then the interrupt is taken", step(), 20)
checkHex("EI: it returns after the instruction that followed", mem[0xFFFC + 1], 0x02)
checkHex("EI: the high byte", mem[0xFFFD + 1], 0x01)

## DI right after EI cancels it.
boot([0xFB, 0xF3, 0x00])
step()
step()
step()
check("EI then DI: the switch stays off", ime, 0)

## RETI turns the switch on at once, and returns.
boot([0xD9])
regSP = 0xC000
mem[0xC000 + 1] = 0x34
mem[0xC001 + 1] = 0x12
check("RETI: T-states", step(), 16)
checkHex("RETI: PC", regPC, 0x1234)
check("RETI: switch on", ime, 1)

## HALT waits (4 T-states a step) until a request that is allowed is raised, then goes on.
boot([0x76, 0x3C])
regIE = 0x01
check("HALT: T-states", step(), 4)
check("HALT: waiting", step(), 4)
checkHex("HALT: PC stays after it", regPC, 0x101)
checkHex("HALT: nothing ran", rg[8], 0x01)
regIF = 0x01
step()
checkHex("HALT: woken without the switch, the next instruction runs", rg[8], 0x02)
checkHex("HALT: the request stays", regIF, 0x01)

## HALT with the switch on: the interrupt is taken, and returns after the HALT.
boot([0x76, 0x3C])
ime = 1
regIE = 0x04
step()
regIF = 0x04
check("HALT, switch on: the interrupt", step(), 20)
checkHex("HALT, switch on: vector", regPC, 0x50)
checkHex("HALT, switch on: return address", mem[0xFFFC + 1], 0x01)

## The HALT bug: a request already pending with the switch off, and HALT does not halt; the byte after it is read twice.
boot([0x76, 0x3C, 0x00])
regIE = 0x01
regIF = 0x01
step()
step()
step()
checkHex("HALT bug: the instruction after it ran twice", rg[8], 0x03)
checkHex("HALT bug: PC", regPC, 0x102)

## EI then HALT with a request pending: the interrupt is taken at once and returns to the HALT.
boot([0xFB, 0x76, 0x3C])
regIE = 0x01
regIF = 0x01
step()
step()
checkHex("EI, HALT: it did not halt", haltedFlag and 1 or 0, 0)
checkHex("EI, HALT: PC is back on the HALT", regPC, 0x101)
check("EI, HALT: the interrupt", step(), 20)
checkHex("EI, HALT: it returns to the HALT", mem[0xFFFC + 1], 0x01)
check("EI, HALT: no bug is left", haltBug, false)

## An opcode that does not exist locks the processor.
boot([0xD3, 0x3C])
step()
check("undefined opcode: locked", crashed, true)
step()
checkHex("undefined opcode: nothing runs after it", rg[8], 0x01)
checkHex("undefined opcode: PC", regPC, 0x101)

## An ordinary instruction before each of them: `step` then no longer looks for what is out of the ordinary, and has to be told.
boot([0x00, 0xFB, 0x3C])
step()
step()
check("NOP, EI: the switch is not yet on", ime, 0)
step()
check("NOP, EI: on after the next instruction", ime, 1)

boot([0x00, 0x76, 0x3C])
step()
step()
check("NOP, HALT: waiting", step(), 4)
checkHex("NOP, HALT: nothing runs after it", rg[8], 0x01)
var halted = cpuState()

boot([0x00, 0xD3, 0x3C])
for i = 1, 4 do
    step()
end
checkHex("NOP, undefined opcode: nothing runs after it", rg[8], 0x01)

boot([0x00, 0x00, 0x3C])
step()
cpuRestore(halted)
step()
checkHex("a halted processor put back is halted", rg[8], 0x01)

boot([0xFB, 0xFB, 0xF3, 0x00])
for i = 1, 3 do
    step()
end
regIE = 0x01
regIF = 0x01
step()
check("EI, EI, DI: no delay is left", ime, 0)

boot([0x76, 0x3C, 0x00])
regIE = 0x01
regIF = 0x01
step()
regIF = 0
step()
step()
checkHex("HALT bug, the request gone: the instruction after it runs twice all the same", rg[8], 0x03)

## Writing IE during the push of the interrupt takes the request away: the jump goes to 0000.
boot([0x00])
regPC = 0x0000
regSP = 0x0000
ime = 1
regIE = 0x01
regIF = 0x01
step()
checkHex("IE push: no vector", regPC, 0x0000)
check("IE push: the request stays", regIF, 0x01)

## DAA after a BCD addition and subtraction.
boot([0x80, 0x27])
rg[8] = 0x45
rg[1] = 0x38
step()
step()
checkHex("DAA: 45 + 38", rg[8], 0x83)
boot([0x90, 0x27])
rg[8] = 0x83
rg[1] = 0x38
step()
step()
checkHex("DAA: 83 - 38", rg[8], 0x45)

## The state is kept and put back.
boot([0x00])
rg[3] = 0x77
ime = 1
var kept = cpuState()
rg[3] = 0
ime = 0
check("the state is valid", cpuStateValid(kept), true)
cpuRestore(kept)
checkHex("restored: D", rg[3], 0x77)
check("restored: the switch", ime, 1)

## A state that is not one is refused: a snapshot is a store that anyone can edit.
var bad = cpuState()
bad.rg[3] = 300
check("a register out of range is refused", cpuStateValid(bad), false)
bad = cpuState()
bad.pc = "x"
check("a program counter that is a text is refused", cpuStateValid(bad), false)
bad = cpuState()
bad.halted = 1
check("a flag that is not a boolean is refused", cpuStateValid(bad), false)
bad = cpuState()
bad.rg[7] = 0x0F
check("a flag register with its low nibble set is refused", cpuStateValid(bad), false)
check("a text is refused", cpuStateValid("state"), false)
