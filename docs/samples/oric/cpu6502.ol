## The MOS 6502 of the Oric, one instruction at a time, with the number of cycles each takes: the documented opcodes and the usual
## undocumented ones. The decoding is a table built once from the structure of the opcode map (aaabbbcc), so that an opcode, its addressing
## mode and its class (read, store, read-modify-write) are in one place; `step` fetches an opcode, finds its operand and runs it.
##
## Conventions. A byte is an integer 0..255 and a word 0..65535, kept so by masking. `0` is FALSE in Ollin, so every flag is a 0 or a 1 that is
## compared, never tested. The flags are separate globals (fN fV fD fI fZ fC) and are packed into a byte only when the processor pushes them.
##
## What is not modelled: the dummy bus accesses (the read of the wrong page of an indexed address, the extra write of a read-modify-write), which
## only matter on a chip whose registers react to a read or a write; the delay by which a CLI, SEI or PLP takes effect on the interrupt lines;
## the analog instability of XAA and LXA (a fixed constant is used) .

import "bus.ol"

global regA = 0
global regX = 0
global regY = 0
global regS = 0xFD
global regPC = 0
global fN = 0
global fV = 0
global fD = 0
global fI = 1
global fZ = 0
global fC = 0

global irqLine = false        ## the lines the outside world raises and lowers: IRQ is level, NMI an edge taken once
global nmiPending = false
global instrPC = 0            ## where the instruction being run began, for the error messages
global trapHook = nil         ## function(address) -> cycles, called when a halting opcode is run (see execute), or nil

## Addressing modes.
const M_IMP = 0
const M_ACC = 1
const M_IMM = 2
const M_ZP  = 3
const M_ZPX = 4
const M_ZPY = 5
const M_ABS = 6
const M_ABX = 7
const M_ABY = 8
const M_IZX = 9
const M_IZY = 10
const M_IND = 11
const M_REL = 12

## Classes: how the cycles of an instruction depend on its mode.
const C_READ  = 0             ## a page crossing of the indexed address costs a cycle
const C_STORE = 1             ## the indexed address always takes its longest time
const C_RMW   = 2             ## a read, a modify and a write
const C_OTHER = 3             ## a fixed time, kept in the table

## Operations.
const O_ORA = 1
const O_AND = 2
const O_EOR = 3
const O_ADC = 4
const O_STA = 5
const O_LDA = 6
const O_CMP = 7
const O_SBC = 8
const O_ASL = 9
const O_ROL = 10
const O_LSR = 11
const O_ROR = 12
const O_STX = 13
const O_LDX = 14
const O_DEC = 15
const O_INC = 16
const O_BIT = 17
const O_JMP = 18
const O_STY = 19
const O_LDY = 20
const O_CPY = 21
const O_CPX = 22
const O_BRK = 23
const O_JSR = 24
const O_RTI = 25
const O_RTS = 26
const O_PHP = 27
const O_PLP = 28
const O_PHA = 29
const O_PLA = 30
const O_DEY = 31
const O_TAY = 32
const O_INY = 33
const O_INX = 34
const O_BRA = 35              ## a conditional branch; the condition is in the opcode
const O_CLC = 36
const O_SEC = 37
const O_CLI = 38
const O_SEI = 39
const O_TYA = 40
const O_CLV = 41
const O_CLD = 42
const O_SED = 43
const O_TXA = 44
const O_TXS = 45
const O_TAX = 46
const O_TSX = 47
const O_DEX = 48
const O_NOP = 49
const O_SLO = 50
const O_RLA = 51
const O_SRE = 52
const O_RRA = 53
const O_SAX = 54
const O_LAX = 55
const O_DCP = 56
const O_ISC = 57
const O_ANC = 58
const O_ALR = 59
const O_ARR = 60
const O_XAA = 61
const O_LXA = 62
const O_AXS = 63
const O_SHA = 64
const O_SHX = 65
const O_SHY = 66
const O_TAS = 67
const O_LAS = 68
const O_JAM = 69

global opOf = [0].repeat(256)
global modeOf = [0].repeat(256)
global classOf = [0].repeat(256)
global baseCycles = [0].repeat(256)

const GROUP1 = [O_ORA, O_AND, O_EOR, O_ADC, O_STA, O_LDA, O_CMP, O_SBC]
const MODES1 = [M_IZX, M_ZP, M_IMM, M_ABS, M_IZY, M_ZPX, M_ABY, M_ABX]
const GROUP2 = [O_ASL, O_ROL, O_LSR, O_ROR, O_STX, O_LDX, O_DEC, O_INC]
const GROUP3 = [O_SLO, O_RLA, O_SRE, O_RRA, O_SAX, O_LAX, O_DCP, O_ISC]

## The operation, the mode and the class of opcode `op`.
func decode(op)
    var aaa = op >> 5
    var bbb = (op >> 2) & 7
    var cc = op & 3
    if cc == 1 then
        if op == 0x89 then
            return O_NOP, M_IMM, C_READ
        end
        var o = GROUP1[aaa + 1]
        var cls = C_READ
        if o == O_STA then
            cls = C_STORE
        end
        return o, MODES1[bbb + 1], cls
    end
    if cc == 2 then
        switch bbb
        case 0
            if aaa == 5 then
                return O_LDX, M_IMM, C_READ
            end
            if aaa >= 4 then
                return O_NOP, M_IMM, C_READ
            end
            return O_JAM, M_IMP, C_OTHER
        case 2
            var o = [O_ASL, O_ROL, O_LSR, O_ROR, O_TXA, O_TAX, O_DEX, O_NOP][aaa + 1]
            if aaa <= 3 then
                return o, M_ACC, C_OTHER
            end
            return o, M_IMP, C_OTHER
        case 4
            return O_JAM, M_IMP, C_OTHER
        case 6
            if aaa == 4 then
                return O_TXS, M_IMP, C_OTHER
            end
            if aaa == 5 then
                return O_TSX, M_IMP, C_OTHER
            end
            return O_NOP, M_IMP, C_OTHER
        end
        var o = GROUP2[aaa + 1]
        var mode = [M_IMM, M_ZP, M_ACC, M_ABS, M_IMP, M_ZPX, M_IMP, M_ABX][bbb + 1]
        if bbb == 5 and (aaa == 4 or aaa == 5) then
            mode = M_ZPY
        end
        if bbb == 7 and (aaa == 4 or aaa == 5) then
            mode = M_ABY
        end
        if o == O_STX then
            if bbb == 7 then
                return O_SHX, M_ABY, C_STORE
            end
            return o, mode, C_STORE
        end
        if o == O_LDX then
            return o, mode, C_READ
        end
        return o, mode, C_RMW
    end
    if cc == 0 then
        switch bbb
        case 0
            return [O_BRK, O_JSR, O_RTI, O_RTS, O_NOP, O_LDY, O_CPY, O_CPX][aaa + 1], aaa >= 4 and M_IMM or (aaa == 1 and M_ABS or M_IMP), aaa >= 4 and C_READ or C_OTHER
        case 2
            return [O_PHP, O_PLP, O_PHA, O_PLA, O_DEY, O_TAY, O_INY, O_INX][aaa + 1], M_IMP, C_OTHER
        case 4
            return O_BRA, M_REL, C_OTHER
        case 6
            return [O_CLC, O_SEC, O_CLI, O_SEI, O_TYA, O_CLV, O_CLD, O_SED][aaa + 1], M_IMP, C_OTHER
        end
        if bbb == 1 then
            return [O_NOP, O_BIT, O_NOP, O_NOP, O_STY, O_LDY, O_CPY, O_CPX][aaa + 1], M_ZP, aaa == 4 and C_STORE or C_READ
        end
        if bbb == 3 then
            if aaa == 2 or aaa == 3 then
                return O_JMP, aaa == 2 and M_ABS or M_IND, C_OTHER
            end
            return [O_NOP, O_BIT, O_NOP, O_NOP, O_STY, O_LDY, O_CPY, O_CPX][aaa + 1], M_ABS, aaa == 4 and C_STORE or C_READ
        end
        if bbb == 5 then
            return [O_NOP, O_NOP, O_NOP, O_NOP, O_STY, O_LDY, O_NOP, O_NOP][aaa + 1], M_ZPX, aaa == 4 and C_STORE or C_READ
        end
        if aaa == 4 then
            return O_SHY, M_ABX, C_STORE
        end
        return [O_NOP, O_NOP, O_NOP, O_NOP, O_NOP, O_LDY, O_NOP, O_NOP][aaa + 1], M_ABX, C_READ
    end
    if bbb == 2 then
        return [O_ANC, O_ANC, O_ALR, O_ARR, O_XAA, O_LXA, O_AXS, O_SBC][aaa + 1], M_IMM, C_READ
    end
    var o = GROUP3[aaa + 1]
    var mode = [M_IZX, M_ZP, M_IMM, M_ABS, M_IZY, M_ZPX, M_ABY, M_ABX][bbb + 1]
    if o == O_SAX then
        if bbb == 4 then
            return O_SHA, M_IZY, C_STORE
        end
        if bbb == 6 then
            return O_TAS, M_ABY, C_STORE
        end
        if bbb == 7 then
            return O_SHA, M_ABY, C_STORE
        end
        if bbb == 5 then
            mode = M_ZPY
        end
        return o, mode, C_STORE
    end
    if o == O_LAX then
        if bbb == 5 then
            mode = M_ZPY
        end
        if bbb == 6 then
            return O_LAS, M_ABY, C_READ
        end
        if bbb == 7 then
            mode = M_ABY
        end
        return o, mode, C_READ
    end
    return o, mode, C_RMW
end

## Cycles of BRK, JSR, RTI, RTS, PHP, PLP, PHA and PLA (operations O_BRK to O_PLA); the other instructions that take a fixed time take 2, but
## JMP (3, or 5 through a pointer) and a branch (2, plus what it does).
const STACK_CYCLES = [7, 6, 6, 6, 3, 4, 3, 4]

func cyclesOf(o, mode, cls)
    if cls == C_OTHER then
        if mode == M_REL then
            return 2
        end
        if mode == M_IND then
            return 5
        end
        if o == O_JMP then
            return 3
        end
        if o >= O_BRK and o <= O_PLA then
            return STACK_CYCLES[o - O_BRK + 1]
        end
        return 2
    end
    var m = mode
    if cls == C_READ then
        return [0, 0, 2, 3, 4, 4, 4, 4, 4, 6, 5][m + 1]
    end
    if cls == C_STORE then
        return [0, 0, 0, 3, 4, 4, 4, 5, 5, 6, 6][m + 1]
    end
    return [0, 0, 0, 5, 6, 0, 6, 7, 7, 8, 8][m + 1]
end

for op = 0, 255 do
    var o, mode, cls = decode(op)
    opOf[op + 1] = o
    modeOf[op + 1] = mode
    classOf[op + 1] = cls
    baseCycles[op + 1] = cyclesOf(o, mode, cls)
end

## ── Registers and flags ──────────────────────────────────────────────────────────────────────────────────────────────────────

func cpuReset()
    regA = 0
    regX = 0
    regY = 0
    regS = 0xFD
    fN = 0
    fV = 0
    fD = 0
    fI = 1
    fZ = 0
    fC = 0
    irqLine = false
    nmiPending = false
    regPC = read16(0xFFFC)
end

## The flags as the byte the processor pushes: bit 5 always set, bit 4 (B) as the caller says.
func packFlags(b)
    return (fN << 7) | (fV << 6) | 0x20 | b | (fD << 3) | (fI << 2) | (fZ << 1) | fC
end

func unpackFlags(p)
    fN = (p >> 7) & 1
    fV = (p >> 6) & 1
    fD = (p >> 3) & 1
    fI = (p >> 2) & 1
    fZ = (p >> 1) & 1
    fC = p & 1
end

func push8(v)
    mem[0x100 + regS + 1] = v
    regS = (regS - 1) & 0xFF
end

func pull8()
    regS = (regS + 1) & 0xFF
    return mem[0x100 + regS + 1]
end

func setNZ(v)
    fN = v >> 7
    fZ = v == 0 and 1 or 0
end

## ── Arithmetic ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

func adc(m)
    var a = regA
    var sum = a + m + fC
    if fD == 1 then
        var lo = (a & 0x0F) + (m & 0x0F) + fC
        if lo >= 0x0A then
            lo = ((lo + 6) & 0x0F) + 0x10
        end
        var s = (a & 0xF0) + (m & 0xF0) + lo
        fZ = (sum & 0xFF) == 0 and 1 or 0
        fN = (s >> 7) & 1
        fV = ((~(a ~ m) & (a ~ s) & 0x80) <> 0) and 1 or 0
        if s >= 0xA0 then
            s += 0x60
        end
        fC = s >= 0x100 and 1 or 0
        regA = s & 0xFF
        return
    end
    fV = ((~(a ~ m) & (a ~ sum) & 0x80) <> 0) and 1 or 0
    fC = sum > 0xFF and 1 or 0
    regA = sum & 0xFF
    setNZ(regA)
end

func sbc(m)
    var a = regA
    var borrow = 1 - fC
    var diff = a - m - borrow
    var bin = diff & 0xFF
    fV = (((a ~ m) & (a ~ bin) & 0x80) <> 0) and 1 or 0
    fC = diff >= 0 and 1 or 0
    setNZ(bin)
    if fD == 1 then
        var lo = (a & 0x0F) - (m & 0x0F) - borrow
        if lo < 0 then
            lo = ((lo - 6) & 0x0F) - 0x10
        end
        var r = (a & 0xF0) - (m & 0xF0) + lo
        if r < 0 then
            r -= 0x60
        end
        regA = r & 0xFF
        return
    end
    regA = bin
end

func compare(r, m)
    var d = r - m
    fC = d >= 0 and 1 or 0
    setNZ(d & 0xFF)
end

func asl(v)
    fC = v >> 7
    var r = (v << 1) & 0xFF
    setNZ(r)
    return r
end

func lsr(v)
    fC = v & 1
    var r = v >> 1
    setNZ(r)
    return r
end

func rol(v)
    var r = ((v << 1) | fC) & 0xFF
    fC = v >> 7
    setNZ(r)
    return r
end

func ror(v)
    var r = (v >> 1) | (fC << 7)
    fC = v & 1
    setNZ(r)
    return r
end

## ── An instruction ───────────────────────────────────────────────────────────────────────────────────────────────────────────

func interrupt(vector)
    push8(regPC >> 8)
    push8(regPC & 0xFF)
    push8(packFlags(0))
    fI = 1
    regPC = read16(vector)
    return 7
end

## Runs the next instruction, or services an interrupt, and returns the cycles it took.
func step()
    if nmiPending then
        nmiPending = false
        return interrupt(0xFFFA)
    end
    if irqLine and fI == 0 then
        return interrupt(0xFFFE)
    end
    return execute()
end

## The value an instruction of a "magic" kind (XAA, LXA) mixes in: unstable on a real chip.
const MAGIC = 0xEE

func execute()
    var pc = regPC
    instrPC = pc
    var op = mem[pc + 1]
    pc = (pc + 1) & 0xFFFF
    var o = opOf[op + 1]
    var mode = modeOf[op + 1]
    var cls = classOf[op + 1]
    var cycles = baseCycles[op + 1]
    var ea = 0
    var base = 0
    var crossed = false
    switch mode
    case M_IMM
        ea = pc
        pc = (pc + 1) & 0xFFFF
    case M_ZP
        ea = mem[pc + 1]
        pc = (pc + 1) & 0xFFFF
    case M_ZPX
        ea = (mem[pc + 1] + regX) & 0xFF
        pc = (pc + 1) & 0xFFFF
    case M_ZPY
        ea = (mem[pc + 1] + regY) & 0xFF
        pc = (pc + 1) & 0xFFFF
    case M_ABS
        ea = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        pc = (pc + 2) & 0xFFFF
    case M_ABX
        base = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        ea = (base + regX) & 0xFFFF
        crossed = (base & 0xFF00) <> (ea & 0xFF00)
        pc = (pc + 2) & 0xFFFF
    case M_ABY
        base = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        ea = (base + regY) & 0xFFFF
        crossed = (base & 0xFF00) <> (ea & 0xFF00)
        pc = (pc + 2) & 0xFFFF
    case M_IZX
        var ptr = (mem[pc + 1] + regX) & 0xFF
        ea = mem[ptr + 1] | (mem[((ptr + 1) & 0xFF) + 1] << 8)
        pc = (pc + 1) & 0xFFFF
    case M_IZY
        var ptr = mem[pc + 1]
        base = mem[ptr + 1] | (mem[((ptr + 1) & 0xFF) + 1] << 8)
        ea = (base + regY) & 0xFFFF
        crossed = (base & 0xFF00) <> (ea & 0xFF00)
        pc = (pc + 1) & 0xFFFF
    case M_IND
        var ptr = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        ea = read8(ptr) | (read8((ptr & 0xFF00) | ((ptr + 1) & 0xFF)) << 8)
        pc = (pc + 2) & 0xFFFF
    end
    if crossed and cls == C_READ then
        cycles += 1
    end
    regPC = pc
    switch o
    case O_LDA
        regA = read8(ea)
        setNZ(regA)
    case O_LDX
        regX = read8(ea)
        setNZ(regX)
    case O_LDY
        regY = read8(ea)
        setNZ(regY)
    case O_STA
        write8(ea, regA)
    case O_STX
        write8(ea, regX)
    case O_STY
        write8(ea, regY)
    case O_ORA
        regA = regA | read8(ea)
        setNZ(regA)
    case O_AND
        regA = regA & read8(ea)
        setNZ(regA)
    case O_EOR
        regA = regA ~ read8(ea)
        setNZ(regA)
    case O_ADC
        adc(read8(ea))
    case O_SBC
        sbc(read8(ea))
    case O_CMP
        compare(regA, read8(ea))
    case O_CPX
        compare(regX, read8(ea))
    case O_CPY
        compare(regY, read8(ea))
    case O_BIT
        var m = read8(ea)
        fN = m >> 7
        fV = (m >> 6) & 1
        fZ = (m & regA) == 0 and 1 or 0
    case O_ASL, O_ROL, O_LSR, O_ROR, O_DEC, O_INC
        var m = mode == M_ACC and regA or read8(ea)
        var r = 0
        switch o
        case O_ASL
            r = asl(m)
        case O_ROL
            r = rol(m)
        case O_LSR
            r = lsr(m)
        case O_ROR
            r = ror(m)
        case O_DEC
            r = (m - 1) & 0xFF
            setNZ(r)
        else
            r = (m + 1) & 0xFF
            setNZ(r)
        end
        if mode == M_ACC then
            regA = r
        else
            write8(ea, r)
        end
    case O_BRA
        var off = mem[regPC + 1]
        regPC = (regPC + 1) & 0xFFFF
        var aaa = op >> 5
        var flag = 0
        switch aaa >> 1
        case 0
            flag = fN
        case 1
            flag = fV
        case 2
            flag = fC
        else
            flag = fZ
        end
        if flag == (aaa & 1) then
            if off >= 0x80 then
                off -= 0x100
            end
            var target = (regPC + off) & 0xFFFF
            cycles += 1
            if (target & 0xFF00) <> (regPC & 0xFF00) then
                cycles += 1
            end
            regPC = target
        end
    case O_JMP
        regPC = ea
    case O_JSR
        var ret = (regPC - 1) & 0xFFFF
        push8(ret >> 8)
        push8(ret & 0xFF)
        regPC = ea
    case O_RTS
        var lo = pull8()
        var hi = pull8()
        regPC = (((hi << 8) | lo) + 1) & 0xFFFF
    case O_RTI
        unpackFlags(pull8())
        var lo = pull8()
        var hi = pull8()
        regPC = (hi << 8) | lo
    case O_BRK
        var ret = (regPC + 1) & 0xFFFF
        push8(ret >> 8)
        push8(ret & 0xFF)
        push8(packFlags(0x10))
        fI = 1
        regPC = read16(0xFFFE)
    case O_PHA
        push8(regA)
    case O_PHP
        push8(packFlags(0x10))
    case O_PLA
        regA = pull8()
        setNZ(regA)
    case O_PLP
        unpackFlags(pull8())
    case O_TAX
        regX = regA
        setNZ(regX)
    case O_TAY
        regY = regA
        setNZ(regY)
    case O_TXA
        regA = regX
        setNZ(regA)
    case O_TYA
        regA = regY
        setNZ(regA)
    case O_TSX
        regX = regS
        setNZ(regX)
    case O_TXS
        regS = regX
    case O_INX
        regX = (regX + 1) & 0xFF
        setNZ(regX)
    case O_INY
        regY = (regY + 1) & 0xFF
        setNZ(regY)
    case O_DEX
        regX = (regX - 1) & 0xFF
        setNZ(regX)
    case O_DEY
        regY = (regY - 1) & 0xFF
        setNZ(regY)
    case O_CLC
        fC = 0
    case O_SEC
        fC = 1
    case O_CLI
        fI = 0
    case O_SEI
        fI = 1
    case O_CLV
        fV = 0
    case O_CLD
        fD = 0
    case O_SED
        fD = 1
    case O_NOP
        if cls == C_READ and mode <> M_IMM then
            read8(ea)
        end
    case O_SLO, O_RLA, O_SRE, O_RRA, O_DCP, O_ISC
        var m = read8(ea)
        var r = 0
        switch o
        case O_SLO
            r = asl(m)
            regA = regA | r
            setNZ(regA)
        case O_RLA
            r = rol(m)
            regA = regA & r
            setNZ(regA)
        case O_SRE
            r = lsr(m)
            regA = regA ~ r
            setNZ(regA)
        case O_RRA
            r = ror(m)
            adc(r)
        case O_DCP
            r = (m - 1) & 0xFF
            compare(regA, r)
        else
            r = (m + 1) & 0xFF
            sbc(r)
        end
        write8(ea, r)
    case O_SAX
        write8(ea, regA & regX)
    case O_LAX
        regA = read8(ea)
        regX = regA
        setNZ(regA)
    case O_ANC
        regA = regA & read8(ea)
        setNZ(regA)
        fC = fN
    case O_ALR
        regA = lsr(regA & read8(ea))
    case O_ARR
        var m = read8(ea)
        var t = regA & m
        if fD == 0 then
            var r = (t >> 1) | (fC << 7)
            regA = r
            setNZ(r)
            fC = (r >> 6) & 1
            fV = ((r >> 6) ~ (r >> 5)) & 1
        else
            var r = (t >> 1) | (fC << 7)
            setNZ(r)
            fV = ((t ~ r) & 0x40) <> 0 and 1 or 0
            var lo = t & 0x0F
            var hi = t >> 4
            var rr = r
            if lo + (lo & 1) > 5 then
                rr = (rr & 0xF0) | ((rr + 6) & 0x0F)
            end
            if hi + (hi & 1) > 5 then
                rr = (rr + 0x60) & 0xFF
                fC = 1
            else
                fC = 0
            end
            regA = rr
        end
    case O_AXS
        var t = regA & regX
        var m = read8(ea)
        fC = t >= m and 1 or 0
        regX = (t - m) & 0xFF
        setNZ(regX)
    case O_XAA
        regA = (regA | MAGIC) & regX & read8(ea)
        setNZ(regA)
    case O_LXA
        regA = (regA | MAGIC) & read8(ea)
        regX = regA
        setNZ(regA)
    case O_LAS
        var r = read8(ea) & regS
        regA = r
        regX = r
        regS = r
        setNZ(r)
    case O_SHA, O_SHX, O_SHY, O_TAS
        var index = regY
        if mode == M_ABX then
            index = regX
        end
        var hiPlus = (((ea - index) & 0xFFFF) >> 8) + 1
        var v = 0
        switch o
        case O_SHA
            v = regA & regX
        case O_SHX
            v = regX
        case O_SHY
            v = regY
        else
            regS = regA & regX
            v = regS
        end
        var addr = ea
        v = v & (hiPlus & 0xFF)
        if crossed then
            addr = (v << 8) | (ea & 0xFF)
        end
        write8(addr, v)
    case O_JAM
        ## A halting opcode stops a real processor. A machine may plant one at an address to stand for a routine it does itself (the tape's):
        ## `trapHook` is then called with the address, does the work, sets the PC and returns the cycles.
        if trapHook == nil then
            throw "illegal opcode {op:02X} at {instrPC:04X}"
        end
        cycles = trapHook(instrPC)
    else
        throw "illegal opcode {op:02X} at {instrPC:04X}"
    end
    return cycles
end
