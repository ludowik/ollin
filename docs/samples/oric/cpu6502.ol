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
global trapHook = nil         ## function(address) -> cycles, or nil when the halting opcode there is not its own: called when one is run (see execute)

## Addressing modes.
enum Mode
    IMP = 0,
    ACC = 1,
    IMM = 2,
    ZP = 3,
    ZPX = 4,
    ZPY = 5,
    ABS = 6,
    ABX = 7,
    ABY = 8,
    IZX = 9,
    IZY = 10,
    IND = 11,
    REL = 12,
end

## Classes: how the cycles of an instruction depend on its mode.
enum Cls
    READ = 0,             ## a page crossing of the indexed address costs a cycle
    STORE = 1,             ## the indexed address always takes its longest time
    RMW = 2,             ## a read, a modify and a write
    OTHER = 3,             ## a fixed time, kept in the table
end

## Operations.
enum Op
    ORA = 1,
    AND = 2,
    EOR = 3,
    ADC = 4,
    STA = 5,
    LDA = 6,
    CMP = 7,
    SBC = 8,
    ASL = 9,
    ROL = 10,
    LSR = 11,
    ROR = 12,
    STX = 13,
    LDX = 14,
    DEC = 15,
    INC = 16,
    BIT = 17,
    JMP = 18,
    STY = 19,
    LDY = 20,
    CPY = 21,
    CPX = 22,
    BRK = 23,
    JSR = 24,
    RTI = 25,
    RTS = 26,
    PHP = 27,
    PLP = 28,
    PHA = 29,
    PLA = 30,
    DEY = 31,
    TAY = 32,
    INY = 33,
    INX = 34,
    BRA = 35,              ## a conditional branch; the condition is in the opcode
    CLC = 36,
    SEC = 37,
    CLI = 38,
    SEI = 39,
    TYA = 40,
    CLV = 41,
    CLD = 42,
    SED = 43,
    TXA = 44,
    TXS = 45,
    TAX = 46,
    TSX = 47,
    DEX = 48,
    NOP = 49,
    SLO = 50,
    RLA = 51,
    SRE = 52,
    RRA = 53,
    SAX = 54,
    LAX = 55,
    DCP = 56,
    ISC = 57,
    ANC = 58,
    ALR = 59,
    ARR = 60,
    XAA = 61,
    LXA = 62,
    AXS = 63,
    SHA = 64,
    SHX = 65,
    SHY = 66,
    TAS = 67,
    LAS = 68,
    JAM = 69,
end

## One word per opcode: the operation (bits 0-7), the mode (8-11), the class (12-13) and the base cycles (16 up): one read per instruction.
global decoded = [0].repeat(256)

const GROUP1 = [Op.ORA, Op.AND, Op.EOR, Op.ADC, Op.STA, Op.LDA, Op.CMP, Op.SBC]
const MODES1 = [Mode.IZX, Mode.ZP, Mode.IMM, Mode.ABS, Mode.IZY, Mode.ZPX, Mode.ABY, Mode.ABX]
const GROUP2 = [Op.ASL, Op.ROL, Op.LSR, Op.ROR, Op.STX, Op.LDX, Op.DEC, Op.INC]
const GROUP3 = [Op.SLO, Op.RLA, Op.SRE, Op.RRA, Op.SAX, Op.LAX, Op.DCP, Op.ISC]

## The operation, the mode and the class of opcode `op`.
func decode(op)
    var aaa = op >> 5
    var bbb = (op >> 2) & 7
    var cc = op & 3
    if cc == 1 then
        if op == 0x89 then
            return Op.NOP, Mode.IMM, Cls.READ
        end
        var o = GROUP1[aaa + 1]
        var cls = Cls.READ
        if o == Op.STA then
            cls = Cls.STORE
        end
        return o, MODES1[bbb + 1], cls
    end
    if cc == 2 then
        switch bbb
        case 0
            if aaa == 5 then
                return Op.LDX, Mode.IMM, Cls.READ
            end
            if aaa >= 4 then
                return Op.NOP, Mode.IMM, Cls.READ
            end
            return Op.JAM, Mode.IMP, Cls.OTHER
        case 2
            var o = [Op.ASL, Op.ROL, Op.LSR, Op.ROR, Op.TXA, Op.TAX, Op.DEX, Op.NOP][aaa + 1]
            if aaa <= 3 then
                return o, Mode.ACC, Cls.OTHER
            end
            return o, Mode.IMP, Cls.OTHER
        case 4
            return Op.JAM, Mode.IMP, Cls.OTHER
        case 6
            if aaa == 4 then
                return Op.TXS, Mode.IMP, Cls.OTHER
            end
            if aaa == 5 then
                return Op.TSX, Mode.IMP, Cls.OTHER
            end
            return Op.NOP, Mode.IMP, Cls.OTHER
        end
        var o = GROUP2[aaa + 1]
        var mode = [Mode.IMM, Mode.ZP, Mode.ACC, Mode.ABS, Mode.IMP, Mode.ZPX, Mode.IMP, Mode.ABX][bbb + 1]
        if bbb == 5 and (aaa == 4 or aaa == 5) then
            mode = Mode.ZPY
        end
        if bbb == 7 and (aaa == 4 or aaa == 5) then
            mode = Mode.ABY
        end
        if o == Op.STX then
            if bbb == 7 then
                return Op.SHX, Mode.ABY, Cls.STORE
            end
            return o, mode, Cls.STORE
        end
        if o == Op.LDX then
            return o, mode, Cls.READ
        end
        return o, mode, Cls.RMW
    end
    if cc == 0 then
        switch bbb
        case 0
            var o = [Op.BRK, Op.JSR, Op.RTI, Op.RTS, Op.NOP, Op.LDY, Op.CPY, Op.CPX][aaa + 1]
            if aaa >= 4 then
                return o, Mode.IMM, Cls.READ
            end
            return o, aaa == 1 and Mode.ABS or Mode.IMP, Cls.OTHER
        case 2
            return [Op.PHP, Op.PLP, Op.PHA, Op.PLA, Op.DEY, Op.TAY, Op.INY, Op.INX][aaa + 1], Mode.IMP, Cls.OTHER
        case 4
            return Op.BRA, Mode.REL, Cls.OTHER
        case 6
            return [Op.CLC, Op.SEC, Op.CLI, Op.SEI, Op.TYA, Op.CLV, Op.CLD, Op.SED][aaa + 1], Mode.IMP, Cls.OTHER
        end
        if bbb == 1 then
            return [Op.NOP, Op.BIT, Op.NOP, Op.NOP, Op.STY, Op.LDY, Op.CPY, Op.CPX][aaa + 1], Mode.ZP, aaa == 4 and Cls.STORE or Cls.READ
        end
        if bbb == 3 then
            if aaa == 2 or aaa == 3 then
                return Op.JMP, aaa == 2 and Mode.ABS or Mode.IND, Cls.OTHER
            end
            return [Op.NOP, Op.BIT, Op.NOP, Op.NOP, Op.STY, Op.LDY, Op.CPY, Op.CPX][aaa + 1], Mode.ABS, aaa == 4 and Cls.STORE or Cls.READ
        end
        if bbb == 5 then
            return [Op.NOP, Op.NOP, Op.NOP, Op.NOP, Op.STY, Op.LDY, Op.NOP, Op.NOP][aaa + 1], Mode.ZPX, aaa == 4 and Cls.STORE or Cls.READ
        end
        if aaa == 4 then
            return Op.SHY, Mode.ABX, Cls.STORE
        end
        return [Op.NOP, Op.NOP, Op.NOP, Op.NOP, Op.NOP, Op.LDY, Op.NOP, Op.NOP][aaa + 1], Mode.ABX, Cls.READ
    end
    if bbb == 2 then
        return [Op.ANC, Op.ANC, Op.ALR, Op.ARR, Op.XAA, Op.LXA, Op.AXS, Op.SBC][aaa + 1], Mode.IMM, Cls.READ
    end
    var o = GROUP3[aaa + 1]
    var mode = [Mode.IZX, Mode.ZP, Mode.IMM, Mode.ABS, Mode.IZY, Mode.ZPX, Mode.ABY, Mode.ABX][bbb + 1]
    if o == Op.SAX then
        if bbb == 4 then
            return Op.SHA, Mode.IZY, Cls.STORE
        end
        if bbb == 6 then
            return Op.TAS, Mode.ABY, Cls.STORE
        end
        if bbb == 7 then
            return Op.SHA, Mode.ABY, Cls.STORE
        end
        if bbb == 5 then
            mode = Mode.ZPY
        end
        return o, mode, Cls.STORE
    end
    if o == Op.LAX then
        if bbb == 5 then
            mode = Mode.ZPY
        end
        if bbb == 6 then
            return Op.LAS, Mode.ABY, Cls.READ
        end
        if bbb == 7 then
            mode = Mode.ABY
        end
        return o, mode, Cls.READ
    end
    return o, mode, Cls.RMW
end

## Cycles of BRK, JSR, RTI, RTS, PHP, PLP, PHA and PLA (operations Op.BRK to Op.PLA); the other instructions that take a fixed time take 2, but
## JMP (3, or 5 through a pointer) and a branch (2, plus what it does).
const STACK_CYCLES = [7, 6, 6, 6, 3, 4, 3, 4]

func cyclesOf(o, mode, cls)
    if cls == Cls.OTHER then
        if mode == Mode.REL then
            return 2
        end
        if mode == Mode.IND then
            return 5
        end
        if o == Op.JMP then
            return 3
        end
        if o >= Op.BRK and o <= Op.PLA then
            return STACK_CYCLES[o - Op.BRK + 1]
        end
        return 2
    end
    if cls == Cls.READ then
        return [0, 0, 2, 3, 4, 4, 4, 4, 4, 6, 5][mode + 1]
    end
    if cls == Cls.STORE then
        return [0, 0, 0, 3, 4, 4, 4, 5, 5, 6, 6][mode + 1]
    end
    return [0, 0, 0, 5, 6, 0, 6, 7, 7, 8, 8][mode + 1]
end

for op = 0, 255 do
    var o, mode, cls = decode(op)
    decoded[op + 1] = o | (mode << 8) | (cls << 12) | (cyclesOf(o, mode, cls) << 16)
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

## What the processor does for an IRQ, an NMI or a BRK: pushes the return address and the flags (B as given), masks IRQ and takes the vector.
func interrupt(vector, returnTo, b)
    push8(returnTo >> 8)
    push8(returnTo & 0xFF)
    push8(packFlags(b))
    fI = 1
    regPC = read16(vector)
    return 7
end

## Runs the next instruction, or services an interrupt, and returns the cycles it took.
func step()
    if nmiPending then
        nmiPending = false
        return interrupt(0xFFFA, regPC, 0)
    end
    if irqLine and fI == 0 then
        return interrupt(0xFFFE, regPC, 0)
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
    var word = decoded[op + 1]
    var o = word & 0xFF
    var mode = (word >> 8) & 0xF
    var cls = (word >> 12) & 3
    var cycles = word >> 16
    var ea = 0
    var base = 0
    var crossed = false
    switch mode
    case Mode.IMM
        ea = pc
        pc = (pc + 1) & 0xFFFF
    case Mode.ZP
        ea = mem[pc + 1]
        pc = (pc + 1) & 0xFFFF
    case Mode.ZPX
        ea = (mem[pc + 1] + regX) & 0xFF
        pc = (pc + 1) & 0xFFFF
    case Mode.ZPY
        ea = (mem[pc + 1] + regY) & 0xFF
        pc = (pc + 1) & 0xFFFF
    case Mode.ABS
        ea = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        pc = (pc + 2) & 0xFFFF
    case Mode.ABX
        base = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        ea = (base + regX) & 0xFFFF
        crossed = (base & 0xFF00) <> (ea & 0xFF00)
        pc = (pc + 2) & 0xFFFF
    case Mode.ABY
        base = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        ea = (base + regY) & 0xFFFF
        crossed = (base & 0xFF00) <> (ea & 0xFF00)
        pc = (pc + 2) & 0xFFFF
    case Mode.IZX
        var ptr = (mem[pc + 1] + regX) & 0xFF
        ea = mem[ptr + 1] | (mem[((ptr + 1) & 0xFF) + 1] << 8)
        pc = (pc + 1) & 0xFFFF
    case Mode.IZY
        var ptr = mem[pc + 1]
        base = mem[ptr + 1] | (mem[((ptr + 1) & 0xFF) + 1] << 8)
        ea = (base + regY) & 0xFFFF
        crossed = (base & 0xFF00) <> (ea & 0xFF00)
        pc = (pc + 1) & 0xFFFF
    case Mode.IND
        var ptr = mem[pc + 1] | (mem[((pc + 1) & 0xFFFF) + 1] << 8)
        ea = read8(ptr) | (read8((ptr & 0xFF00) | ((ptr + 1) & 0xFF)) << 8)
        pc = (pc + 2) & 0xFFFF
    end
    if crossed and cls == Cls.READ then
        cycles += 1
    end
    regPC = pc
    switch o
    case Op.LDA
        regA = read8(ea)
        setNZ(regA)
    case Op.LDX
        regX = read8(ea)
        setNZ(regX)
    case Op.LDY
        regY = read8(ea)
        setNZ(regY)
    case Op.STA
        write8(ea, regA)
    case Op.STX
        write8(ea, regX)
    case Op.STY
        write8(ea, regY)
    case Op.ORA
        regA = regA | read8(ea)
        setNZ(regA)
    case Op.AND
        regA = regA & read8(ea)
        setNZ(regA)
    case Op.EOR
        regA = regA ~ read8(ea)
        setNZ(regA)
    case Op.ADC
        adc(read8(ea))
    case Op.SBC
        sbc(read8(ea))
    case Op.CMP
        compare(regA, read8(ea))
    case Op.CPX
        compare(regX, read8(ea))
    case Op.CPY
        compare(regY, read8(ea))
    case Op.BIT
        var m = read8(ea)
        fN = m >> 7
        fV = (m >> 6) & 1
        fZ = (m & regA) == 0 and 1 or 0
    case Op.ASL, Op.ROL, Op.LSR, Op.ROR, Op.DEC, Op.INC
        var m = regA
        if mode <> Mode.ACC then
            m = read8(ea)
        end
        var r = 0
        switch o
        case Op.ASL
            r = asl(m)
        case Op.ROL
            r = rol(m)
        case Op.LSR
            r = lsr(m)
        case Op.ROR
            r = ror(m)
        case Op.DEC
            r = (m - 1) & 0xFF
            setNZ(r)
        else
            r = (m + 1) & 0xFF
            setNZ(r)
        end
        if mode == Mode.ACC then
            regA = r
        else
            write8(ea, r)
        end
    case Op.BRA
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
    case Op.JMP
        regPC = ea
    case Op.JSR
        var ret = (regPC - 1) & 0xFFFF
        push8(ret >> 8)
        push8(ret & 0xFF)
        regPC = ea
    case Op.RTS
        var lo = pull8()
        var hi = pull8()
        regPC = (((hi << 8) | lo) + 1) & 0xFFFF
    case Op.RTI
        unpackFlags(pull8())
        var lo = pull8()
        var hi = pull8()
        regPC = (hi << 8) | lo
    case Op.BRK
        interrupt(0xFFFE, (regPC + 1) & 0xFFFF, 0x10)
    case Op.PHA
        push8(regA)
    case Op.PHP
        push8(packFlags(0x10))
    case Op.PLA
        regA = pull8()
        setNZ(regA)
    case Op.PLP
        unpackFlags(pull8())
    case Op.TAX
        regX = regA
        setNZ(regX)
    case Op.TAY
        regY = regA
        setNZ(regY)
    case Op.TXA
        regA = regX
        setNZ(regA)
    case Op.TYA
        regA = regY
        setNZ(regA)
    case Op.TSX
        regX = regS
        setNZ(regX)
    case Op.TXS
        regS = regX
    case Op.INX
        regX = (regX + 1) & 0xFF
        setNZ(regX)
    case Op.INY
        regY = (regY + 1) & 0xFF
        setNZ(regY)
    case Op.DEX
        regX = (regX - 1) & 0xFF
        setNZ(regX)
    case Op.DEY
        regY = (regY - 1) & 0xFF
        setNZ(regY)
    case Op.CLC
        fC = 0
    case Op.SEC
        fC = 1
    case Op.CLI
        fI = 0
    case Op.SEI
        fI = 1
    case Op.CLV
        fV = 0
    case Op.CLD
        fD = 0
    case Op.SED
        fD = 1
    case Op.NOP
        if cls == Cls.READ and mode <> Mode.IMM then
            read8(ea)
        end
    case Op.SLO, Op.RLA, Op.SRE, Op.RRA, Op.DCP, Op.ISC
        var m = read8(ea)
        var r = 0
        switch o
        case Op.SLO
            r = asl(m)
            regA = regA | r
            setNZ(regA)
        case Op.RLA
            r = rol(m)
            regA = regA & r
            setNZ(regA)
        case Op.SRE
            r = lsr(m)
            regA = regA ~ r
            setNZ(regA)
        case Op.RRA
            r = ror(m)
            adc(r)
        case Op.DCP
            r = (m - 1) & 0xFF
            compare(regA, r)
        else
            r = (m + 1) & 0xFF
            sbc(r)
        end
        write8(ea, r)
    case Op.SAX
        write8(ea, regA & regX)
    case Op.LAX
        regA = read8(ea)
        regX = regA
        setNZ(regA)
    case Op.ANC
        regA = regA & read8(ea)
        setNZ(regA)
        fC = fN
    case Op.ALR
        regA = lsr(regA & read8(ea))
    case Op.ARR
        var m = read8(ea)
        var t = regA & m
        var r = (t >> 1) | (fC << 7)
        setNZ(r)
        if fD == 0 then
            regA = r
            fC = (r >> 6) & 1
            fV = ((r >> 6) ~ (r >> 5)) & 1
        else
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
    case Op.AXS
        var t = regA & regX
        var m = read8(ea)
        fC = t >= m and 1 or 0
        regX = (t - m) & 0xFF
        setNZ(regX)
    case Op.XAA
        regA = (regA | MAGIC) & regX & read8(ea)
        setNZ(regA)
    case Op.LXA
        regA = (regA | MAGIC) & read8(ea)
        regX = regA
        setNZ(regA)
    case Op.LAS
        var r = read8(ea) & regS
        regA = r
        regX = r
        regS = r
        setNZ(r)
    case Op.SHA, Op.SHX, Op.SHY, Op.TAS
        var index = regY
        if mode == Mode.ABX then
            index = regX
        end
        var hiPlus = (((ea - index) & 0xFFFF) >> 8) + 1
        var v = 0
        switch o
        case Op.SHA
            v = regA & regX
        case Op.SHX
            v = regX
        case Op.SHY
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
    case Op.JAM
        ## A halting opcode stops a real processor. A machine may plant one at an address to stand for a routine it does itself (the tape's):
        ## `trapHook` is then called with the address, does the work, sets the PC and returns the cycles; nil says it is not its own.
        var taken = nil
        if trapHook <> nil then
            taken = trapHook(instrPC)
        end
        if taken == nil then
            throw "illegal opcode {op:02X} at {instrPC:04X}"
        end
        cycles = taken
    end
    return cycles
end
