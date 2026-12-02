## The Motorola 6809 of the Vectrex, one instruction at a time, with the number of cycles each takes.
##
## Written from the author's knowledge of the processor: the opcode map, the flags and the cycle counts have NOT been checked against
## the Motorola manual or against another emulator (no source could be read when this was written). README.md says what is verified.
##
## Conventions. A byte is an integer 0..255 and a word 0..65535, kept so by masking: nothing here relies on a negative number. `0` is
## FALSE in Ollin, so every flag is compared, never tested. The condition-code byte is E F H I N Z V C, bit 7 down to bit 0.

import "bus.ol"

const CC_C = 0x01
const CC_V = 0x02
const CC_Z = 0x04
const CC_N = 0x08
const CC_I = 0x10
const CC_H = 0x20
const CC_F = 0x40
const CC_E = 0x80

## The index registers X, Y, U and S are kept in one array because the post-byte of an indexed address names one of them by number.
const RX, RY, RU, RS = 1, 2, 3, 4

global regA = 0
global regB = 0
global regDP = 0
global regCC = 0
global regPC = 0
global rg = [0, 0, 0, 0]

global irqLine = false       ## the lines the outside world raises and lowers
global firqLine = false
global nmiPending = false    ## an edge: taken once
global syncing = false       ## SYNC: waiting for any interrupt line
global waitingCwai = false   ## CWAI: the state is already stacked, waiting for an interrupt
global extraCycles = 0       ## what an indexed address adds, set by indexedEA

func cpuReset()
    regA = 0
    regB = 0
    regDP = 0
    regCC = CC_F | CC_I
    rg = [0, 0, 0, 0]
    irqLine = false
    firqLine = false
    nmiPending = false
    syncing = false
    waitingCwai = false
    totalCycles = 0
    viaReset()
    regPC = read16(0xFFFE)
end

## ── The pieces every instruction is made of ──────────────────────────────────────────────────────────────────────────────────

## The byte at the PC, and the PC on. A byte of the cartridge or of the system ROM, which is nearly every one, is read from memory
## directly instead of through the bus.
func fetch8()
    var a = regPC
    regPC = (a + 1) & 0xFFFF
    if a < CART_END or a >= BIOS_BASE then
        return mem[a + 1]
    end
    return read8(a)
end

func fetch16()
    var v = read16(regPC)
    regPC = (regPC + 2) & 0xFFFF
    return v
end

func sx8(v)
    if v >= 0x80 then
        return v - 0x100
    end
    return v
end

func regD()
    return (regA << 8) | regB
end

func setD(v)
    regA = (v >> 8) & 0xFF
    regB = v & 0xFF
end

## A stack grows downwards and a word goes in low byte first, so the high byte ends at the lower address.
func push8(stack, v)
    rg[stack] = (rg[stack] - 1) & 0xFFFF
    write8(rg[stack], v)
end

func push16(stack, v)
    push8(stack, v & 0xFF)
    push8(stack, (v >> 8) & 0xFF)
end

func pull8(stack)
    var v = read8(rg[stack])
    rg[stack] = (rg[stack] + 1) & 0xFFFF
    return v
end

func pull16(stack)
    var hi = pull8(stack)
    return (hi << 8) | pull8(stack)
end

## ── Flags ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func setNZ8(v)
    regCC = regCC & 0xF3
    if v == 0 then
        regCC = regCC | CC_Z
    end
    if v >= 0x80 then
        regCC = regCC | CC_N
    end
end

func setNZ16(v)
    regCC = regCC & 0xF3
    if v == 0 then
        regCC = regCC | CC_Z
    end
    if v >= 0x8000 then
        regCC = regCC | CC_N
    end
end

## C, V and N, Z, H of an 8-bit addition, the carry-in being 0 or 1.
func add8(a, b, carry)
    var r = a + b + carry
    var res = r & 0xFF
    var cc = regCC & 0xD0
    cc = cc | (((a ~ b ~ r) << 1) & CC_H) | (((a ~ r) & (b ~ r) & 0x80) >> 6) | ((r >> 8) & 1)
    if res == 0 then
        cc = cc | CC_Z
    end
    if res >= 0x80 then
        cc = cc | CC_N
    end
    regCC = cc
    return res
end

## A subtraction, which a compare shares: H is left alone, the carry is the borrow.
func sub8(a, b, carry)
    var r = (a - b - carry) & 0x1FF
    var res = r & 0xFF
    var cc = regCC & 0xF0
    cc = cc | (((a ~ b) & (a ~ r) & 0x80) >> 6) | ((r >> 8) & 1)
    if res == 0 then
        cc = cc | CC_Z
    end
    if res >= 0x80 then
        cc = cc | CC_N
    end
    regCC = cc
    return res
end

func add16(a, b)
    var r = a + b
    var res = r & 0xFFFF
    var cc = regCC & 0xF0
    cc = cc | (((a ~ r) & (b ~ r) & 0x8000) >> 14) | ((r >> 16) & 1)
    if res == 0 then
        cc = cc | CC_Z
    end
    if res >= 0x8000 then
        cc = cc | CC_N
    end
    regCC = cc
    return res
end

func sub16(a, b)
    var r = (a - b) & 0x1FFFF
    var res = r & 0xFFFF
    var cc = regCC & 0xF0
    cc = cc | (((a ~ b) & (a ~ r) & 0x8000) >> 14) | ((r >> 16) & 1)
    if res == 0 then
        cc = cc | CC_Z
    end
    if res >= 0x8000 then
        cc = cc | CC_N
    end
    regCC = cc
    return res
end

## N and Z of a result, V cleared, C kept: what a load, a store, AND, OR, EOR and BIT do.
func logicFlags8(v)
    var cc = regCC & 0xF1
    if v == 0 then
        cc = cc | CC_Z
    elseif v >= 0x80 then
        cc = cc | CC_N
    end
    regCC = cc
    return v
end

func logicFlags16(v)
    var cc = regCC & 0xF1
    if v == 0 then
        cc = cc | CC_Z
    elseif v >= 0x8000 then
        cc = cc | CC_N
    end
    regCC = cc
    return v
end

## ── The effective address ────────────────────────────────────────────────────────────────────────────────────────────────

func indexedReg(pb)
    return ((pb >> 5) & 3) + 1
end

## The address an indexed post-byte names, and in extraCycles the cycles it adds to the instruction.
func indexedEA()
    var pb = fetch8()
    var r = indexedReg(pb)
    if pb < 0x80 then
        var off = pb & 0x1F
        if off >= 0x10 then
            off -= 0x20
        end
        extraCycles = 1
        return (rg[r] + off) & 0xFFFF
    end
    var mode = pb & 0x0F
    var indirect = (pb & 0x10) <> 0
    var ea = 0
    var extra = 0
    switch mode
    case 0                      ## ,R+
        ea = rg[r]
        rg[r] = (ea + 1) & 0xFFFF
        extra = 2
    case 1                      ## ,R++
        ea = rg[r]
        rg[r] = (ea + 2) & 0xFFFF
        extra = 3
    case 2                      ## ,-R
        rg[r] = (rg[r] - 1) & 0xFFFF
        ea = rg[r]
        extra = 2
    case 3                      ## ,--R
        rg[r] = (rg[r] - 2) & 0xFFFF
        ea = rg[r]
        extra = 3
    case 4                      ## ,R
        ea = rg[r]
    case 5                      ## B,R
        ea = (rg[r] + sx8(regB)) & 0xFFFF
        extra = 1
    case 6                      ## A,R
        ea = (rg[r] + sx8(regA)) & 0xFFFF
        extra = 1
    case 8                      ## n,R with an 8-bit offset
        ea = (rg[r] + sx8(fetch8())) & 0xFFFF
        extra = 1
    case 9                      ## n,R with a 16-bit offset
        ea = (rg[r] + fetch16()) & 0xFFFF
        extra = 4
    case 0xB                    ## D,R
        ea = (rg[r] + regD()) & 0xFFFF
        extra = 4
    case 0xC                    ## n,PC with an 8-bit offset, from the PC after the offset
        var off8 = sx8(fetch8())
        ea = (regPC + off8) & 0xFFFF
        extra = 1
    case 0xD                    ## n,PC with a 16-bit offset
        var off16 = fetch16()
        ea = (regPC + off16) & 0xFFFF
        extra = 5
    case 0xF                    ## [n]: only indirect exists
        if not indirect then
            throw "illegal indexed post-byte 0x{pb:02X} at 0x{regPC:04X}"
        end
        ea = fetch16()
        extra = 5
    else
        throw "illegal indexed post-byte 0x{pb:02X} at 0x{regPC:04X}"
    end
    if indirect then
        if mode == 0 or mode == 2 then
            throw "illegal indexed post-byte 0x{pb:02X} at 0x{regPC:04X}"
        end
        ea = read16(ea)
        if mode <> 0xF then
            extra += 3
        end
    end
    extraCycles = extra
    return ea
end

## The address of an operand by addressing mode: 0 immediate (the operand is in the instruction), 1 direct, 2 indexed, 3 extended.
## An indexed one leaves in extraCycles what it adds to the instruction (`execute` has cleared it).
func eaFor(mode, size)
    if mode == 0 then
        var ea = regPC
        regPC = (regPC + size) & 0xFFFF
        return ea
    end
    if mode == 1 then
        return (regDP << 8) | fetch8()
    end
    if mode == 2 then
        return indexedEA()
    end
    return fetch16()
end

## ── Conditions and branches ──────────────────────────────────────────────────────────────────────────────────────────────

func flag(bit)
    return (regCC & bit) <> 0
end

## The sixteen conditions, by the low nibble of the branch opcode.
func condition(n)
    var cc = regCC
    switch n
    case 0
        return true
    case 1
        return false
    case 2                      ## BHI: neither C nor Z
        return (cc & (CC_C | CC_Z)) == 0
    case 3                      ## BLS
        return (cc & (CC_C | CC_Z)) <> 0
    case 4
        return (cc & CC_C) == 0
    case 5
        return (cc & CC_C) <> 0
    case 6
        return (cc & CC_Z) == 0
    case 7
        return (cc & CC_Z) <> 0
    case 8
        return (cc & CC_V) == 0
    case 9
        return (cc & CC_V) <> 0
    case 0xA
        return (cc & CC_N) == 0
    case 0xB
        return (cc & CC_N) <> 0
    case 0xC                    ## BGE: N equals V
        return (((cc >> 3) ~ (cc >> 1)) & 1) == 0
    case 0xD
        return (((cc >> 3) ~ (cc >> 1)) & 1) <> 0
    case 0xE                    ## BGT: Z clear and N equals V
        return (cc & CC_Z) == 0 and (((cc >> 3) ~ (cc >> 1)) & 1) == 0
    else                        ## BLE
        return (cc & CC_Z) <> 0 or (((cc >> 3) ~ (cc >> 1)) & 1) <> 0
    end
end

## ── The one-operand operations (NEG, COM, LSR, ROR, ASR, ASL, ROL, DEC, INC, TST, CLR) ────────────────────────────────────────

global instrPC = 0     ## where the instruction being run began, for the messages

func illegal(op, prefix)
    var shown = prefix == 0 and "0x{op:02X}" or "0x{prefix:02X}{op:02X}"
    throw "illegal opcode {shown} at 0x{instrPC:04X}"
end

## `low` is the low nibble of the opcode: the same nibble means the same operation in the direct, indexed, extended and register forms.
## Returns the new value; TST gives the value back, and its caller does not store it.
func unary8(low, v, op)
    switch low
    case 0                      ## NEG: 0 - v, so C is "v was not zero" and V "v was 0x80"
        return sub8(0, v, 0)
    case 3                      ## COM
        var r = (~v) & 0xFF
        setNZ8(r)
        regCC = (regCC & 0xFD) | CC_C
        return r
    case 4                      ## LSR: N is cleared and V is left alone
        var lsr = v >> 1
        regCC = (regCC & 0xFE) | (v & 1)
        setNZ8(lsr)
        return lsr
    case 6                      ## ROR: V left alone
        var ror = ((regCC & 1) << 7) | (v >> 1)
        regCC = (regCC & 0xFE) | (v & 1)
        setNZ8(ror)
        return ror
    case 7                      ## ASR: the sign stays, V left alone
        var asr = (v & 0x80) | (v >> 1)
        regCC = (regCC & 0xFE) | (v & 1)
        setNZ8(asr)
        return asr
    case 8                      ## ASL: V is bit 7 xor bit 6 of the old value
        var asl = (v << 1) & 0xFF
        regCC = (regCC & 0xFC) | (v >> 7) | ((((v >> 7) ~ (v >> 6)) & 1) << 1)
        setNZ8(asl)
        return asl
    case 9                      ## ROL
        var rol = ((v << 1) | (regCC & 1)) & 0xFF
        regCC = (regCC & 0xFC) | (v >> 7) | ((((v >> 7) ~ (v >> 6)) & 1) << 1)
        setNZ8(rol)
        return rol
    case 0xA                    ## DEC: V when 0x80 goes to 0x7F, C left alone
        var dec = (v - 1) & 0xFF
        setNZ8(dec)
        regCC = regCC & 0xFD
        if v == 0x80 then
            regCC = regCC | CC_V
        end
        return dec
    case 0xC                    ## INC: V when 0x7F goes to 0x80
        var inc = (v + 1) & 0xFF
        setNZ8(inc)
        regCC = regCC & 0xFD
        if v == 0x7F then
            regCC = regCC | CC_V
        end
        return inc
    case 0xD                    ## TST
        return logicFlags8(v)
    case 0xF                    ## CLR
        regCC = (regCC & 0xF0) | CC_Z
        return 0
    else
        illegal(op, 0)
    end
end

## 0x00-0x0F (direct), 0x60-0x6F (indexed) and 0x70-0x7F (extended): a byte of memory in, a byte out; and JMP.
func memoryOp(op)
    var mode = 1
    if op >= 0x70 then
        mode = 3
    elseif op >= 0x60 then
        mode = 2
    end
    var low = op & 0xF
    if low == 0xE then
        regPC = eaFor(mode, 0)
        return (mode == 3 and 4 or 3) + extraCycles
    end
    var ea = eaFor(mode, 0)
    var r = unary8(low, read8(ea), op)
    if low <> 0xD then
        write8(ea, r)
    end
    return (mode == 3 and 7 or 6) + extraCycles
end

## 0x40-0x4F on A and 0x50-0x5F on B.
func registerOp(op)
    var low = op & 0xF
    if op < 0x50 then
        var r = unary8(low, regA, op)
        if low <> 0xD then
            regA = r
        end
    else
        var r = unary8(low, regB, op)
        if low <> 0xD then
            regB = r
        end
    end
    return 2
end

## ── The two-operand operations, 0x80-0xFF: immediate, direct, indexed, extended ──────────────────────────────────────────────

## Cycles by mode (immediate, direct, indexed, extended), before what an indexed address adds.
const T8    = [2, 4, 4, 5]    ## SUB CMP SBC AND BIT LD EOR ADC OR ADD, 8 bits
const T8S   = [0, 4, 4, 5]    ## ST, 8 bits (no immediate form)
const T16A  = [4, 6, 6, 7]    ## ADDD SUBD CMPX and the other 16-bit compares
const T16L  = [3, 5, 5, 6]    ## LDD LDX LDU
const T16S  = [0, 5, 5, 6]    ## STD STX STU (no immediate form)
const TJSR  = [7, 7, 7, 8]

## 0x80-0xBF: the operations on A, and the 16-bit ones on D (SUBD), X, Y, U and S that sit in the same columns.
func aluA(op, prefix)
    var mode = (op >> 4) & 3
    var low = op & 0xF
    var cost = 0
    if prefix <> 0 and low <> 3 and low <> 0xC and low <> 0xE and low <> 0xF then
        illegal(op, prefix)
    end
    switch low
    case 0                      ## SUBA
        regA = sub8(regA, read8(eaFor(mode, 1)), 0)
        cost = T8[mode + 1]
    case 1                      ## CMPA
        sub8(regA, read8(eaFor(mode, 1)), 0)
        cost = T8[mode + 1]
    case 2                      ## SBCA
        regA = sub8(regA, read8(eaFor(mode, 1)), regCC & 1)
        cost = T8[mode + 1]
    case 3                      ## SUBD, CMPD (page 1), CMPU (page 2)
        var v3 = read16(eaFor(mode, 2))
        if prefix == 0 then
            setD(sub16(regD(), v3))
        elseif prefix == 0x10 then
            sub16(regD(), v3)
        else
            sub16(rg[RU], v3)
        end
        cost = T16A[mode + 1]
    case 4                      ## ANDA
        regA = logicFlags8(regA & read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 5                      ## BITA
        logicFlags8(regA & read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 6                      ## LDA
        regA = logicFlags8(read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 7                      ## STA
        if mode == 0 then
            illegal(op, prefix)
        end
        write8(eaFor(mode, 1), logicFlags8(regA))
        cost = T8S[mode + 1]
    case 8                      ## EORA
        regA = logicFlags8(regA ~ read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 9                      ## ADCA
        regA = add8(regA, read8(eaFor(mode, 1)), regCC & 1)
        cost = T8[mode + 1]
    case 0xA                    ## ORA
        regA = logicFlags8(regA | read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 0xB                    ## ADDA
        regA = add8(regA, read8(eaFor(mode, 1)), 0)
        cost = T8[mode + 1]
    case 0xC                    ## CMPX, CMPY (page 1), CMPS (page 2)
        var vc = read16(eaFor(mode, 2))
        if prefix == 0 then
            sub16(rg[RX], vc)
        elseif prefix == 0x10 then
            sub16(rg[RY], vc)
        else
            sub16(rg[RS], vc)
        end
        cost = T16A[mode + 1]
    case 0xD                    ## BSR (0x8D) and JSR
        if mode == 0 then
            var off = sx8(fetch8())
            push16(RS, regPC)
            regPC = (regPC + off) & 0xFFFF
        else
            var target = eaFor(mode, 0)
            push16(RS, regPC)
            regPC = target
        end
        cost = TJSR[mode + 1]
    case 0xE                    ## LDX, LDY (page 1)
        var ve = logicFlags16(read16(eaFor(mode, 2)))
        if prefix == 0 then
            rg[RX] = ve
        elseif prefix == 0x10 then
            rg[RY] = ve
        else
            illegal(op, prefix)
        end
        cost = T16L[mode + 1]
    else                        ## 0xF: STX, STY (page 1)
        if mode == 0 or prefix == 0x11 then
            illegal(op, prefix)
        end
        var ea = eaFor(mode, 2)
        if prefix == 0 then
            write16(ea, logicFlags16(rg[RX]))
        else
            write16(ea, logicFlags16(rg[RY]))
        end
        cost = T16S[mode + 1]
    end
    if prefix <> 0 then
        cost += 1             ## the prefix byte is read
    end
    return cost + extraCycles
end

## 0xC0-0xFF: the operations on B, ADDD, and LDD, STD, LDU, STU (LDS, STS on page 1).
func aluB(op, prefix)
    var mode = (op >> 4) & 3
    var low = op & 0xF
    var cost = 0
    if (prefix <> 0 and low <> 0xE and low <> 0xF) or prefix == 0x11 then
        illegal(op, prefix)
    end
    switch low
    case 0                      ## SUBB
        regB = sub8(regB, read8(eaFor(mode, 1)), 0)
        cost = T8[mode + 1]
    case 1                      ## CMPB
        sub8(regB, read8(eaFor(mode, 1)), 0)
        cost = T8[mode + 1]
    case 2                      ## SBCB
        regB = sub8(regB, read8(eaFor(mode, 1)), regCC & 1)
        cost = T8[mode + 1]
    case 3                      ## ADDD
        setD(add16(regD(), read16(eaFor(mode, 2))))
        cost = T16A[mode + 1]
    case 4                      ## ANDB
        regB = logicFlags8(regB & read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 5                      ## BITB
        logicFlags8(regB & read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 6                      ## LDB
        regB = logicFlags8(read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 7                      ## STB
        if mode == 0 then
            illegal(op, prefix)
        end
        write8(eaFor(mode, 1), logicFlags8(regB))
        cost = T8S[mode + 1]
    case 8                      ## EORB
        regB = logicFlags8(regB ~ read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 9                      ## ADCB
        regB = add8(regB, read8(eaFor(mode, 1)), regCC & 1)
        cost = T8[mode + 1]
    case 0xA                    ## ORB
        regB = logicFlags8(regB | read8(eaFor(mode, 1)))
        cost = T8[mode + 1]
    case 0xB                    ## ADDB
        regB = add8(regB, read8(eaFor(mode, 1)), 0)
        cost = T8[mode + 1]
    case 0xC                    ## LDD
        setD(logicFlags16(read16(eaFor(mode, 2))))
        cost = T16L[mode + 1]
    case 0xD                    ## STD
        if mode == 0 then
            illegal(op, prefix)
        end
        write16(eaFor(mode, 2), logicFlags16(regD()))
        cost = T16S[mode + 1]
    case 0xE                    ## LDU, LDS (page 1)
        var ve = logicFlags16(read16(eaFor(mode, 2)))
        if prefix == 0 then
            rg[RU] = ve
        else
            rg[RS] = ve
        end
        cost = T16L[mode + 1]
    else                        ## 0xF: STU, STS (page 1)
        if mode == 0 then
            illegal(op, prefix)
        end
        var ea = eaFor(mode, 2)
        if prefix == 0 then
            write16(ea, logicFlags16(rg[RU]))
        else
            write16(ea, logicFlags16(rg[RS]))
        end
        cost = T16S[mode + 1]
    end
    if prefix <> 0 then
        cost += 1             ## the prefix byte is read
    end
    return cost + extraCycles
end

## ── Registers by their number in EXG and TFR ─────────────────────────────────────────────────────────────────────────────────

func regIs16(n)
    return n <= 5
end

func regGet(n)
    switch n
    case 0
        return regD()
    case 1
        return rg[RX]
    case 2
        return rg[RY]
    case 3
        return rg[RU]
    case 4
        return rg[RS]
    case 5
        return regPC
    case 8
        return regA
    case 9
        return regB
    case 0xA
        return regCC
    case 0xB
        return regDP
    else
        throw "illegal register number {n} in EXG/TFR at 0x{instrPC:04X}"
    end
end

func regSet(n, v)
    switch n
    case 0
        setD(v)
    case 1
        rg[RX] = v
    case 2
        rg[RY] = v
    case 3
        rg[RU] = v
    case 4
        rg[RS] = v
    case 5
        regPC = v
    case 8
        regA = v
    case 9
        regB = v
    case 0xA
        regCC = v
    case 0xB
        regDP = v
    else
        throw "illegal register number {n} in EXG/TFR at 0x{instrPC:04X}"
    end
end

## EXG and TFR between registers of different widths are not defined by the processor, so they are refused rather than guessed.
func transfer(exchange)
    var pb = fetch8()
    var src = pb >> 4
    var dst = pb & 0xF
    var a = regGet(src)
    var b = regGet(dst)
    if regIs16(src) <> regIs16(dst) then
        throw "EXG/TFR between an 8-bit and a 16-bit register at 0x{instrPC:04X}"
    end
    regSet(dst, a)
    if exchange then
        regSet(src, b)
    end
end

## ── The stack: PSHS, PULS, PSHU, PULU, and the state an interrupt saves ──────────────────────────────────────────────────────

## The registers a post-byte names, bit 7 down to bit 0 in the order they are pushed. `other` is the stack whose pointer bit 6 names.
func pushRegs(stack, other, pb)
    var n = 0
    if (pb & 0x80) <> 0 then
        push16(stack, regPC)
        n += 2
    end
    if (pb & 0x40) <> 0 then
        push16(stack, rg[other])
        n += 2
    end
    if (pb & 0x20) <> 0 then
        push16(stack, rg[RY])
        n += 2
    end
    if (pb & 0x10) <> 0 then
        push16(stack, rg[RX])
        n += 2
    end
    if (pb & 0x08) <> 0 then
        push8(stack, regDP)
        n += 1
    end
    if (pb & 0x04) <> 0 then
        push8(stack, regB)
        n += 1
    end
    if (pb & 0x02) <> 0 then
        push8(stack, regA)
        n += 1
    end
    if (pb & 0x01) <> 0 then
        push8(stack, regCC)
        n += 1
    end
    return n
end

func pullRegs(stack, other, pb)
    var n = 0
    if (pb & 0x01) <> 0 then
        regCC = pull8(stack)
        n += 1
    end
    if (pb & 0x02) <> 0 then
        regA = pull8(stack)
        n += 1
    end
    if (pb & 0x04) <> 0 then
        regB = pull8(stack)
        n += 1
    end
    if (pb & 0x08) <> 0 then
        regDP = pull8(stack)
        n += 1
    end
    if (pb & 0x10) <> 0 then
        rg[RX] = pull16(stack)
        n += 2
    end
    if (pb & 0x20) <> 0 then
        rg[RY] = pull16(stack)
        n += 2
    end
    if (pb & 0x40) <> 0 then
        rg[other] = pull16(stack)
        n += 2
    end
    if (pb & 0x80) <> 0 then
        regPC = pull16(stack)
        n += 2
    end
    return n
end

## ── Interrupts ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

const VEC_SWI3 = 0xFFF2
const VEC_SWI2 = 0xFFF4
const VEC_FIRQ = 0xFFF6
const VEC_IRQ  = 0xFFF8
const VEC_SWI  = 0xFFFA
const VEC_NMI  = 0xFFFC

## Saves the whole state (E set) and jumps through `vector`, masking what `masks` names. Returns the cycles taken.
func enterFull(vector, masks, cycles)
    regCC = regCC | CC_E
    pushRegs(RS, RU, 0xFF)
    regCC = regCC | masks
    regPC = read16(vector)
    return cycles
end

## FIRQ saves only the return address and the condition codes, with E clear: RTI sees that and pulls no more.
func enterFast()
    regCC = regCC & 0x7F
    pushRegs(RS, RU, 0x81)
    regCC = regCC | CC_I | CC_F
    regPC = read16(VEC_FIRQ)
    return 10
end

## After CWAI the state is already stacked: the interrupt only has to name its vector.
func resumeFromCwai(vector, masks)
    regCC = regCC | masks
    regPC = read16(vector)
    waitingCwai = false
    return 4
end

## The interrupt to take now, as 0 (none), 1 NMI, 2 FIRQ or 3 IRQ. NMI cannot be masked.
func pendingInterrupt()
    if nmiPending then
        return 1
    end
    if firqLine and (regCC & CC_F) == 0 then
        return 2
    end
    if (irqLine or viaIrq()) and (regCC & CC_I) == 0 then
        return 3
    end
    return 0
end

func takeInterrupt(kind)
    if kind == 1 then
        nmiPending = false
        if waitingCwai then
            return resumeFromCwai(VEC_NMI, CC_I | CC_F)
        end
        return enterFull(VEC_NMI, CC_I | CC_F, 19)
    end
    if kind == 2 then
        if waitingCwai then
            return resumeFromCwai(VEC_FIRQ, CC_I | CC_F)
        end
        return enterFast()
    end
    if waitingCwai then
        return resumeFromCwai(VEC_IRQ, CC_I)
    end
    return enterFull(VEC_IRQ, CC_I, 19)
end

## ── The rest of the instruction set ──────────────────────────────────────────────────────────────────────────────────────────

## The register LEAX, LEAY, LEAS and LEAU load, by the low two bits of the opcode.
const LEA_TARGET = [RX, RY, RS, RU]

func daa()
    var lo = regA & 0x0F
    var fix = 0
    if lo > 9 or (regCC & CC_H) <> 0 then
        fix = 0x06
    end
    if regA > 0x99 or (regCC & CC_C) <> 0 then
        fix = fix | 0x60
    end
    var r = regA + fix
    regA = r & 0xFF
    setNZ8(regA)
    if fix >= 0x60 then
        regCC = regCC | CC_C
    end
end

func mul()
    var r = regA * regB
    setD(r)
    regCC = regCC & 0xFA
    if r == 0 then
        regCC = regCC | CC_Z
    end
    if (r & 0x80) <> 0 then
        regCC = regCC | CC_C
    end
end

## 0x10-0x3F, but for the two prefixes.
func miscOp(op)
    switch op
    case 0x12                   ## NOP
        return 2
    case 0x13                   ## SYNC
        syncing = true
        return 2
    case 0x16                   ## LBRA
        var off = fetch16()
        regPC = (regPC + off) & 0xFFFF
        return 5
    case 0x17                   ## LBSR
        var offs = fetch16()
        push16(RS, regPC)
        regPC = (regPC + offs) & 0xFFFF
        return 9
    case 0x19                   ## DAA
        daa()
        return 2
    case 0x1A                   ## ORCC
        regCC = regCC | fetch8()
        return 3
    case 0x1C                   ## ANDCC
        regCC = regCC & fetch8()
        return 3
    case 0x1D                   ## SEX
        regA = (regB & 0x80) <> 0 and 0xFF or 0
        setNZ16(regD())
        return 2
    case 0x1E                   ## EXG
        transfer(true)
        return 8
    case 0x1F                   ## TFR
        transfer(false)
        return 6
    case 0x30, 0x31, 0x32, 0x33  ## LEAX, LEAY, LEAS, LEAU: Z follows X and Y only
        var ea = indexedEA()
        rg[LEA_TARGET[(op & 3) + 1]] = ea
        if op < 0x32 then
            regCC = regCC & 0xFB
            if ea == 0 then
                regCC = regCC | CC_Z
            end
        end
        return 4 + extraCycles
    case 0x34                   ## PSHS
        return 5 + pushRegs(RS, RU, fetch8())
    case 0x35                   ## PULS
        return 5 + pullRegs(RS, RU, fetch8())
    case 0x36                   ## PSHU
        return 5 + pushRegs(RU, RS, fetch8())
    case 0x37                   ## PULU
        return 5 + pullRegs(RU, RS, fetch8())
    case 0x39                   ## RTS
        regPC = pull16(RS)
        return 5
    case 0x3A                   ## ABX: B counts as unsigned, no flags
        rg[RX] = (rg[RX] + regB) & 0xFFFF
        return 3
    case 0x3B                   ## RTI
        regCC = pull8(RS)
        if (regCC & CC_E) <> 0 then
            pullRegs(RS, RU, 0xFE)
            return 15
        end
        regPC = pull16(RS)
        return 6
    case 0x3C                   ## CWAI: AND the mask in, stack everything, and wait
        var mask = fetch8()
        regCC = regCC & mask
        regCC = regCC | CC_E
        pushRegs(RS, RU, 0xFF)
        waitingCwai = true
        return 20
    case 0x3D                   ## MUL
        mul()
        return 11
    case 0x3F                   ## SWI
        return enterFull(VEC_SWI, CC_I | CC_F, 19)
    else
        if op >= 0x20 and op < 0x30 then
            var rel = sx8(fetch8())
            if condition(op & 0xF) then
                regPC = (regPC + rel) & 0xFFFF
                if rel < 0 and rel >= -8 then
                    if op == 0x26 then
                        skipDelayLoop()
                    end
                    skipIdleLoop()
                end
            end
            return 3
        end
        illegal(op, 0)
    end
end

## The opcodes behind the 0x10 and 0x11 prefixes: long branches, SWI2, SWI3, and the 16-bit operations of the other registers.
func prefixedOp(prefix)
    var op = fetch8()
    if prefix == 0x10 and op >= 0x21 and op < 0x30 then
        var rel = fetch16()
        if condition(op & 0xF) then
            regPC = (regPC + rel) & 0xFFFF
            return 6
        end
        return 5
    end
    if op == 0x3F then
        if prefix == 0x10 then
            return enterFull(VEC_SWI2, 0, 20)
        end
        return enterFull(VEC_SWI3, 0, 20)
    end
    if op >= 0x80 and op < 0xC0 then
        return aluA(op, prefix)
    end
    if op >= 0xC0 then
        return aluB(op, prefix)
    end
    illegal(op, prefix)
end

## ── Waiting loops ────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A program spends much of its time in a short loop that polls the VIA for a flag (`BITA flags; BEQ`). When one trip round such a loop
## leaves every register and all of memory as it found them, the next trip is the same, and so is every trip until something
## outside changes what the loop reads: the VIA, which only changes at an event (viaDue) or through a register access. So the clock is
## moved on over whole trips, up to one trip short of the event or of the end of the run, and the loop goes on from there as if it had
## done the work: the cycles are counted as the loop would have counted them. The loop is recognised at a taken short backward branch
## whose registers, memory-write count and next VIA event are the same as at the previous visit of the same branch (an event in between may have
## changed what the loop reads, so the trip that follows it is not known to repeat).
global skippedCycles = 0       ## the cycles moved over without running them, for the tests and for curiosity
global runLimit = 0            ## the clock value at which cpuRun stops; 0 outside cpuRun, which forbids skipping
global idleBranch = -1
global idleRegs1 = 0
global idleRegs2 = 0
global idleWrites = 0
global idleDue = 0
global idleTime = 0

## A delay loop counts a register down to zero and does nothing else: `NOP`s and one DECA or DECB, closed by a BNE. Its trips are all
## alike but for the register, so they are skipped the same way, the register being set to what it would hold: the last trips are
## left to run, so the flags and the exit are the loop's own. The branch has just been taken, with the register already decremented.
func skipDelayLoop()
    var cost = 3                ## a trip: the branch, and 2 cycles for each NOP and the DEC
    var decs = 0
    var counter = 0
    for a = regPC, instrPC - 1 do
        var b = read8(a)
        if b == 0x12 then
            cost += 2
        elseif b == 0x4A or b == 0x5A then
            cost += 2
            decs += 1
            counter = b
        else
            return
        end
    end
    if decs <> 1 then
        return
    end
    var value = counter == 0x4A and regA or regB
    var room = math.min(viaDue, runLimit) - totalCycles - 3 - cost
    var trips = math.min(value - 1, room // cost)
    if trips < 1 then
        return
    end
    value -= trips
    totalCycles += trips * cost
    skippedCycles += trips * cost
    if counter == 0x4A then
        regA = value
    else
        regB = value
    end
    regCC = regCC & 0xF1
    if value >= 0x80 then
        regCC = regCC | CC_N
    end
    if value == 0x7F then
        regCC = regCC | CC_V
    end
end

## The registers of the visit, packed in two integers: cheap to compare, but not to build, so they are only built once the cheaper tests
## say a loop may be idle (the same branch, no write, no VIA event since the last visit).
func packedRegs1()
    return regA | (regB << 8) | (regDP << 16) | (regCC << 24) | (rg[RX] << 32)
end

func packedRegs2()
    return rg[RY] | (rg[RU] << 16) | (rg[RS] << 32)
end

global idleArmed = false       ## the registers of the previous visit are kept in idleRegs1/2

func skipIdleLoop()
    if instrPC == idleBranch and busWrites == idleWrites and viaDue == idleDue then
        var regs1 = packedRegs1()
        var regs2 = packedRegs2()
        if idleArmed and regs1 == idleRegs1 and regs2 == idleRegs2 then
            var period = totalCycles - idleTime
            var room = math.min(viaDue, runLimit) - totalCycles - period
            if period > 0 and room >= period then
                totalCycles += (room // period) * period
                skippedCycles += (room // period) * period
            end
        end
        idleArmed = true
        idleRegs1 = regs1
        idleRegs2 = regs2
    else
        idleArmed = false
        idleBranch = instrPC
        idleWrites = busWrites
        idleDue = viaDue
    end
    idleTime = totalCycles
end

## Runs the next instruction, or services an interrupt, and returns the cycles it took. The VIA is brought up to date when it has something due.
func step()
    var cycles = 0
    if irqLine or firqLine or nmiPending or syncing or waitingCwai or (viaIfr & viaIer & 0x7F) <> 0 then
        cycles = stepWithInterrupts()
    else
        cycles = execute()
    end
    totalCycles += cycles
    if totalCycles >= viaDue then
        viaSync()
    end
    return cycles
end

## What a step does when something may need the processor's attention: an interrupt line is up, or SYNC or CWAI is waiting.
func stepWithInterrupts()
    var kind = pendingInterrupt()
    if syncing then
        if kind == 0 and not nmiPending and not firqLine and not irqLine and not viaIrq() then
            return 2
        end
        syncing = false
    end
    if waitingCwai and kind == 0 then
        return 2
    end
    if kind <> 0 then
        return takeInterrupt(kind)
    end
    return execute()
end

## Fetches the instruction at the PC and runs it; returns its cycles.
func execute()
    instrPC = regPC
    extraCycles = 0
    var op = fetch8()
    if op == 0x10 or op == 0x11 then
        return prefixedOp(op)
    elseif op < 0x10 then
        return memoryOp(op)
    elseif op < 0x40 then
        return miscOp(op)
    elseif op < 0x60 then
        return registerOp(op)
    elseif op < 0x80 then
        return memoryOp(op)
    elseif op < 0xC0 then
        return aluA(op, 0)
    end
    return aluB(op, 0)
end

## Runs instructions until at least `budget` cycles have gone by; returns the cycles actually run.
func cpuRun(budget)
    var start = totalCycles
    runLimit = start + budget
    try
        while totalCycles < runLimit do
            step()
        end
    catch e
        runLimit = 0
        throw e
    end
    runLimit = 0
    viaCatchUp()
    return totalCycles - start
end
