## The Motorola 6809 of the Vectrex, one instruction at a time, with the number of cycles each takes; the scheduler that runs it against the
## console's clock (step, cpuRun); and the skipping of waiting loops, which is the only thing here that is not the processor's own behaviour.
##
## The cycle counts, the interrupt entries and the flags of the arithmetic and shift instructions were compared with MAME's 6809 core and
## the Motorola manual's text (README.md says what, and where this file differs). The rest was written from the author's knowledge.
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

global irqLine = false       ## the lines the outside world raises and lowers (the VIA's IRQ is not one: pendingInterrupt reads its flags)
global firqLine = false
global nmiPending = false    ## an edge: taken once
global syncing = false       ## SYNC: waiting for any interrupt line
global waitingCwai = false   ## CWAI: the state is already stacked, waiting for an interrupt
global attention = false     ## cpuRun's one-test summary of irqLine, firqLine, nmiPending, syncing and waitingCwai: set when SYNC or CWAI starts
                             ## waiting, recomputed by cpuRun after each interrupt step. A hook that raised a line during cpuRun would not be seen
                             ## before the next cpuRun; none does, the VIA's own line being read through viaIfr and viaIer.
global extraCycles = 0       ## what an indexed address adds, set by indexedEA and cleared by every instruction
global instrPC = 0           ## where the instruction being run began: for the error messages and for recognising a loop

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
    idleBranch = -1
    idleRegs1 = -1
    skippedCycles = 0
    regPC = read16(0xFFFE)
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────

## The processor as it is: its registers and the lines it is waiting on. What it has learnt about a loop it is in (the idle loops below) is not part of it.
func cpuState()
    return {a: regA, b: regB, dp: regDP, cc: regCC, pc: regPC, rg: rg.copy(), irq: irqLine, firq: firqLine, nmi: nmiPending, sync: syncing, cwai: waitingCwai,
            attention: attention}
end

## Whether `s` is what `cpuState` gives, as far as a program can tell.
func cpuStateValid(s)
    return isShaped(s, ["irq", "firq", "nmi", "sync", "cwai", "attention"], {a: [0, 255], b: [0, 255], dp: [0, 255], cc: [0, 255], pc: [0, 0xFFFF]}, {})
        and isWholes(s.rg, 4, 0, 0xFFFF)
end

## Puts the processor back as `cpuState` gave it (valid: `cpuStateValid`).
func cpuRestore(s)
    regA = s.a
    regB = s.b
    regDP = s.dp
    regCC = s.cc
    regPC = s.pc
    rg = s.rg.copy()
    irqLine = s.irq
    firqLine = s.firq
    nmiPending = s.nmi
    syncing = s.sync
    waitingCwai = s.cwai
    attention = s.attention
    extraCycles = 0
    idleBranch = -1
    idleRegs1 = -1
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
    var a = regPC
    regPC = (a + 2) & 0xFFFF
    if a < CART_END - 1 or (a >= BIOS_BASE and a < 0xFFFF) then
        return (mem[a + 1] << 8) | mem[a + 2]
    end
    return read16(a)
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
    var sp = (rg[stack] - 2) & 0xFFFF
    rg[stack] = sp
    write16(sp, v)
end

func pull8(stack)
    var v = read8(rg[stack])
    rg[stack] = (rg[stack] + 1) & 0xFFFF
    return v
end

func pull16(stack)
    var sp = rg[stack]
    rg[stack] = (sp + 2) & 0xFFFF
    return read16(sp)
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

func illegalIndexed(pb)
    throw "illegal indexed post-byte 0x{pb:02X} at 0x{instrPC:04X}"
end

## The address an indexed post-byte names, and in extraCycles the cycles it adds to the instruction.
func indexedEAFrom(pb)
    var r = ((pb >> 5) & 3) + 1      ## X, Y, U or S, numbered as in rg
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
    if indirect and (mode == 0 or mode == 2) then       ## ,R+ and ,-R have no indirect form
        illegalIndexed(pb)
    end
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
        ea = (rg[r] + signed8(regB)) & 0xFFFF
        extra = 1
    case 6                      ## A,R
        ea = (rg[r] + signed8(regA)) & 0xFFFF
        extra = 1
    case 8                      ## n,R with an 8-bit offset
        ea = (rg[r] + signed8(fetch8())) & 0xFFFF
        extra = 1
    case 9                      ## n,R with a 16-bit offset
        ea = (rg[r] + fetch16()) & 0xFFFF
        extra = 4
    case 0xB                    ## D,R
        ea = (rg[r] + regD()) & 0xFFFF
        extra = 4
    case 0xC                    ## n,PC with an 8-bit offset, from the PC after the offset
        var off8 = signed8(fetch8())
        ea = (regPC + off8) & 0xFFFF
        extra = 1
    case 0xD                    ## n,PC with a 16-bit offset
        var off16 = fetch16()
        ea = (regPC + off16) & 0xFFFF
        extra = 5
    case 0xF                    ## [n]: only indirect exists
        if not indirect then
            illegalIndexed(pb)
        end
        ea = fetch16()
        extra = 5
    else
        illegalIndexed(pb)
    end
    if indirect then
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
        var pc = regPC
        regPC = (pc + 1) & 0xFFFF
        if pc < CART_END or pc >= BIOS_BASE then
            return (regDP << 8) | mem[pc + 1]
        end
        return (regDP << 8) | read8(pc)
    end
    if mode == 2 then
        return indexedEAFrom(fetch8())
    end
    return fetch16()
end

## ── Conditions and branches ──────────────────────────────────────────────────────────────────────────────────────────────

## The sixteen conditions, by the low nibble of the branch opcode: eight tests, each followed by its opposite.
func condition(n)
    var cc = regCC
    var holds = false
    switch n >> 1
    case 0                      ## BRA / BRN
        holds = true
    case 1                      ## BHI / BLS: neither C nor Z
        holds = (cc & (CC_C | CC_Z)) == 0
    case 2                      ## BCC / BCS
        holds = (cc & CC_C) == 0
    case 3                      ## BNE / BEQ
        holds = (cc & CC_Z) == 0
    case 4                      ## BVC / BVS
        holds = (cc & CC_V) == 0
    case 5                      ## BPL / BMI
        holds = (cc & CC_N) == 0
    case 6                      ## BGE / BLT: N equals V
        holds = (((cc >> 3) ~ (cc >> 1)) & 1) == 0
    else                        ## BGT / BLE: Z clear and N equals V
        holds = (cc & CC_Z) == 0 and (((cc >> 3) ~ (cc >> 1)) & 1) == 0
    end
    return holds == ((n & 1) == 0)
end

## ── The one-operand operations (NEG, COM, LSR, ROR, ASR, ASL, ROL, DEC, INC, TST, CLR) ────────────────────────────────────────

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
    case 8, 9                   ## ASL, ROL: V is bit 7 xor bit 6 of the old value
        var shifted = ((v << 1) | (low == 9 and (regCC & 1) or 0)) & 0xFF
        regCC = (regCC & 0xFC) | (v >> 7) | ((((v >> 7) ~ (v >> 6)) & 1) << 1)
        setNZ8(shifted)
        return shifted
    case 0xA, 0xC               ## DEC, INC: V when 0x80 goes to 0x7F, or 0x7F to 0x80; C left alone
        var stepped = (v + (low == 0xA and 0xFF or 1)) & 0xFF
        setNZ8(stepped)
        regCC = regCC & 0xFD
        if v == (low == 0xA and 0x80 or 0x7F) then
            regCC = regCC | CC_V
        end
        return stepped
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
        regA = unary8(low, regA, op)
    else
        regB = unary8(low, regB, op)
    end
    return 2
end

## ── The two-operand operations, 0x80-0xFF: immediate, direct, indexed, extended ──────────────────────────────────────────────

## Cycles by mode (immediate, direct, indexed, extended), before what an indexed address adds. The 16-bit operations cost 2 more
## (ADDD, SUBD, the compares), or 1 more (the loads and stores), and JSR 3 more; BSR is 7.
const T8    = [2, 4, 4, 5]    ## SUB CMP SBC AND BIT LD EOR ADC OR ADD, 8 bits; ST too, its immediate entry never being read

## 0x80-0xFF: the operations on A (0x80-0xBF) and on B (0xC0-0xFF) share their 8-bit columns. The 16-bit columns hold, for A, the compares
## and the subtract (SUBD, CMPX, CMPY, CMPS, CMPU, CMPD) and BSR and JSR and the loads and stores of X and Y; for B, ADDD and the loads and
## stores of D, U and S. The prefix 0x10 selects Y and S where there is no prefix X and U, the prefix 0x11 the compares of U and S.
func alu(op, prefix)
    var mode = (op >> 4) & 3
    var low = op & 0xF
    var useB = op >= 0xC0
    if prefix <> 0 then
        var valid = low == 0xE or low == 0xF
        if not useB then
            valid = valid or low == 3 or low == 0xC
        end
        if not valid or (prefix == 0x11 and (useB or low == 0xE or low == 0xF)) then
            illegal(op, prefix)
        end
    end
    var acc = regA
    if useB then
        acc = regB
    end
    var writes = false          ## the result goes back to the accumulator
    var cost = T8[mode + 1]
    switch low
    case 0                      ## SUB
        acc = sub8(acc, read8(eaFor(mode, 1)), 0)
        writes = true
    case 1                      ## CMP
        sub8(acc, read8(eaFor(mode, 1)), 0)
    case 2                      ## SBC
        acc = sub8(acc, read8(eaFor(mode, 1)), regCC & 1)
        writes = true
    case 3                      ## A: SUBD, CMPD (page 1), CMPU (page 2). B: ADDD
        var v3 = read16(eaFor(mode, 2))
        if useB then
            setD(add16(regD(), v3))
        elseif prefix == 0 then
            setD(sub16(regD(), v3))
        elseif prefix == 0x10 then
            sub16(regD(), v3)
        else
            sub16(rg[RU], v3)
        end
        cost += 2
    case 4                      ## AND
        acc = logicFlags8(acc & read8(eaFor(mode, 1)))
        writes = true
    case 5                      ## BIT
        logicFlags8(acc & read8(eaFor(mode, 1)))
    case 6                      ## LD
        acc = logicFlags8(read8(eaFor(mode, 1)))
        writes = true
    case 7                      ## ST
        if mode == 0 then
            illegal(op, prefix)
        end
        write8(eaFor(mode, 1), logicFlags8(acc))
    case 8                      ## EOR
        acc = logicFlags8(acc ~ read8(eaFor(mode, 1)))
        writes = true
    case 9                      ## ADC
        acc = add8(acc, read8(eaFor(mode, 1)), regCC & 1)
        writes = true
    case 0xA                    ## OR
        acc = logicFlags8(acc | read8(eaFor(mode, 1)))
        writes = true
    case 0xB                    ## ADD
        acc = add8(acc, read8(eaFor(mode, 1)), 0)
        writes = true
    case 0xC                    ## A: CMPX, CMPY (page 1), CMPS (page 2). B: LDD
        var vc = read16(eaFor(mode, 2))
        if useB then
            setD(logicFlags16(vc))
            cost += 1
        else
            sub16(rg[prefix == 0 and RX or (prefix == 0x10 and RY or RS)], vc)
            cost += 2
        end
    case 0xD                    ## A: BSR (0x8D) and JSR. B: STD
        if useB then
            if mode == 0 then
                illegal(op, prefix)
            end
            write16(eaFor(mode, 2), logicFlags16(regD()))
            cost += 1
        else
            if mode == 0 then
                var off = signed8(fetch8())
                push16(RS, regPC)
                regPC = (regPC + off) & 0xFFFF
                cost = 7
            else
                var target = eaFor(mode, 0)
                push16(RS, regPC)
                regPC = target
                cost += 3
            end
        end
    case 0xE                    ## A: LDX, LDY (page 1). B: LDU, LDS (page 1)
        rg[(useB and RU or RX) + (prefix <> 0 and 1 or 0)] = logicFlags16(read16(eaFor(mode, 2)))      ## X, Y or U, S: the numbers follow
        cost += 1
    else                        ## 0xF: A: STX, STY (page 1). B: STU, STS (page 1)
        if mode == 0 then
            illegal(op, prefix)
        end
        var ea = eaFor(mode, 2)
        write16(ea, logicFlags16(rg[(useB and RU or RX) + (prefix <> 0 and 1 or 0)]))
        cost += 1
    end
    if writes then
        if useB then
            regB = acc
        else
            regA = acc
        end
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

## The register numbers of EXG and TFR: 0 D, 1 to 4 X Y U S (the numbers of rg), 5 PC, 8 A, 9 B, 10 CC, 11 DP.
func regGet(n)
    if n >= 1 and n <= 4 then
        return rg[n]
    end
    switch n
    case 0
        return regD()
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
    if n >= 1 and n <= 4 then
        rg[n] = v
        return
    end
    switch n
    case 0
        setD(v)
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
    if (pb & 0x80) <> 0 then
        push16(stack, regPC)
    end
    if (pb & 0x40) <> 0 then
        push16(stack, rg[other])
    end
    if (pb & 0x20) <> 0 then
        push16(stack, rg[RY])
    end
    if (pb & 0x10) <> 0 then
        push16(stack, rg[RX])
    end
    if (pb & 0x08) <> 0 then
        push8(stack, regDP)
    end
    if (pb & 0x04) <> 0 then
        push8(stack, regB)
    end
    if (pb & 0x02) <> 0 then
        push8(stack, regA)
    end
    if (pb & 0x01) <> 0 then
        push8(stack, regCC)
    end
end

func pullRegs(stack, other, pb)
    if (pb & 0x01) <> 0 then
        regCC = pull8(stack)
    end
    if (pb & 0x02) <> 0 then
        regA = pull8(stack)
    end
    if (pb & 0x04) <> 0 then
        regB = pull8(stack)
    end
    if (pb & 0x08) <> 0 then
        regDP = pull8(stack)
    end
    if (pb & 0x10) <> 0 then
        rg[RX] = pull16(stack)
    end
    if (pb & 0x20) <> 0 then
        rg[RY] = pull16(stack)
    end
    if (pb & 0x40) <> 0 then
        rg[other] = pull16(stack)
    end
    if (pb & 0x80) <> 0 then
        regPC = pull16(stack)
    end
end

## The bytes a post-byte of PSH or PUL moves: one for each of CC, A, B and DP, two for each of X, Y, U or S, and PC. Indexed by a nibble + 1.
const NIBBLE_BITS = [0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4]

func pushedBytes(pb)
    return NIBBLE_BITS[(pb & 0xF) + 1] + 2 * NIBBLE_BITS[(pb >> 4) + 1]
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
    return 7
end

const INT_NONE = 0
const INT_NMI  = 1
const INT_FIRQ = 2
const INT_IRQ  = 3

## The interrupt to take now. NMI cannot be masked.
func pendingInterrupt()
    if nmiPending then
        return INT_NMI
    end
    if firqLine and (regCC & CC_F) == 0 then
        return INT_FIRQ
    end
    if (irqLine or viaIrq()) and (regCC & CC_I) == 0 then
        return INT_IRQ
    end
    return INT_NONE
end

func takeInterrupt(kind)
    var vector = VEC_IRQ
    var masks = CC_I
    if kind == INT_NMI then
        nmiPending = false
        vector = VEC_NMI
        masks = CC_I | CC_F
    elseif kind == INT_FIRQ then
        vector = VEC_FIRQ
        masks = CC_I | CC_F
    end
    if waitingCwai then
        return resumeFromCwai(vector, masks)
    end
    if kind == INT_FIRQ then
        return enterFast()
    end
    return enterFull(vector, masks, 19)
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
    regCC = regCC & ~CC_V & 0xFF           ## undefined in the manual; MAME and vecx both clear it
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
        attention = true
        return 4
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
        var ea = indexedEAFrom(fetch8())
        rg[LEA_TARGET[(op & 3) + 1]] = ea
        if op < 0x32 then
            regCC = regCC & 0xFB
            if ea == 0 then
                regCC = regCC | CC_Z
            end
        end
        return 4 + extraCycles
    case 0x34, 0x35, 0x36, 0x37  ## PSHS, PULS, PSHU, PULU
        var pb = fetch8()
        var moved = op < 0x36 and RS or RU        ## the stack, and the other one that bit 6 names
        var other = op < 0x36 and RU or RS
        if (op & 1) == 0 then
            pushRegs(moved, other, pb)
        else
            pullRegs(moved, other, pb)
        end
        return 5 + pushedBytes(pb)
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
        attention = true
        return 20
    case 0x3D                   ## MUL
        mul()
        return 11
    case 0x3F                   ## SWI
        return enterFull(VEC_SWI, CC_I | CC_F, 19)
    else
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
    if op >= 0x80 then
        return alu(op, prefix)
    end
    illegal(op, prefix)
end

## ── Waiting loops ────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A program spends much of its time in a short loop that polls the VIA for a flag (`BITA flags; BEQ`). When one trip round such a loop
## leaves every register and all of memory as it found them, the next trip is the same, and so is every trip until something
## outside changes what the loop reads: the VIA, which only changes at an event (viaDue) or through a register access, except for its counters,
## which move with every cycle: a loop that reads one is never skipped. So the clock is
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
global idleReads = 0
global idleDue = 0
global idleTime = 0

## A delay loop counts a register down to zero and does nothing else: `NOP`s and one DECA or DECB, closed by a BNE. Its trips are all
## alike but for the register, so they are skipped the same way, the register being set to what it would hold: the last trips are
## left to run, so the flags and the exit are the loop's own. The branch has just been taken, with the register already decremented.
func skipDelayLoop()
    var decs = 0
    var onA = false
    for a = regPC, instrPC - 1 do
        var b = read8(a)
        if b == 0x4A or b == 0x5A then
            decs += 1
            onA = b == 0x4A
        elseif b <> 0x12 then
            return
        end
    end
    if decs <> 1 then
        return
    end
    var cost = 3 + 2 * (instrPC - regPC)        ## a trip: the branch, and 2 cycles for each NOP and for the DEC
    var value = regB
    if onA then
        value = regA
    end
    var room = math.min(viaDue, runLimit) - totalCycles - 3 - cost
    var trips = math.min(value - 1, room // cost)
    if trips < 1 then
        return
    end
    totalCycles += trips * cost
    skippedCycles += trips * cost
    value = unary8(0xA, value - trips + 1, 0)   ## the DEC that leaves `value - trips`, with its flags
    if onA then
        regA = value
    else
        regB = value
    end
end

## The registers of the visit, packed in two integers: cheap to compare, but not to build, so they are only built once the cheaper tests
## say a loop may be idle (the same branch, no write, no read of a counter, no VIA event since the last visit). idleRegs1 is -1 while there is no visit to compare to.
func packedRegs1()
    return regA | (regB << 8) | (regDP << 16) | (regCC << 24) | (rg[RX] << 32)
end

func packedRegs2()
    return rg[RY] | (rg[RU] << 16) | (rg[RS] << 32)
end

func skipIdleLoop()
    if instrPC == idleBranch and busWrites == idleWrites and viaTimedReads == idleReads and viaDue == idleDue then
        var regs1 = packedRegs1()
        var regs2 = packedRegs2()
        if regs1 == idleRegs1 and regs2 == idleRegs2 then
            var period = totalCycles - idleTime
            var room = math.min(viaDue, runLimit) - totalCycles - period
            if room >= period then
                var skipped = (room // period) * period
                totalCycles += skipped
                skippedCycles += skipped
            end
        end
        idleRegs1 = regs1
        idleRegs2 = regs2
    else
        idleBranch = instrPC
        idleRegs1 = -1
        idleWrites = busWrites
        idleReads = viaTimedReads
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
        if kind == INT_NONE and not firqLine and not irqLine and not viaIrq() then
            return 2
        end
        syncing = false
    end
    if waitingCwai and kind == INT_NONE then
        return 2
    end
    if kind <> INT_NONE then
        return takeInterrupt(kind)
    end
    return execute()
end

## Fetches the instruction at the PC and runs it; returns its cycles. The fetch is fetch8 written out, as in eaFor and miscOp. The switch
## writes out the opcodes that make most of what a program runs (NOP, the short branches, LDA, LDB, LDD immediate, STA and STB direct, LDA
## indexed and extended, BITB direct, DECB). Except for the short branches, which live only here, each repeats what alu, miscOp or unary8
## does for it, one call and a dozen global reads cheaper, and must stay equal to it (cpu_test.ol runs both on random machines).
## Everything else goes through the general path below.
func execute()
    var pc = regPC
    instrPC = pc
    extraCycles = 0
    regPC = (pc + 1) & 0xFFFF
    var op = 0
    if pc < CART_END or pc >= BIOS_BASE then
        op = mem[pc + 1]
    else
        op = read8(pc)
    end
    switch op
    case 0x12                   ## NOP
        return 2
    case 0x20, 0x21, 0x22, 0x23, 0x24, 0x25, 0x26, 0x27, 0x28, 0x29, 0x2A, 0x2B, 0x2C, 0x2D, 0x2E, 0x2F
        var p = regPC
        regPC = (p + 1) & 0xFFFF
        var rel = 0
        if p < CART_END or p >= BIOS_BASE then
            rel = mem[p + 1]
        else
            rel = read8(p)
        end
        if rel >= 0x80 then
            rel -= 0x100
        end
        var holds = false
        if op == 0x26 then
            holds = (regCC & CC_Z) == 0
        elseif op == 0x27 then
            holds = (regCC & CC_Z) <> 0
        elseif op == 0x2A then
            holds = (regCC & CC_N) == 0
        else
            holds = condition(op & 0xF)
        end
        if holds then
            regPC = (regPC + rel) & 0xFFFF
            if rel < 0 and rel >= -8 then
                if op == 0x26 then
                    skipDelayLoop()
                end
                skipIdleLoop()
            end
        end
        return 3
    case 0x86                   ## LDA immediate
        var pa = regPC
        regPC = (pa + 1) & 0xFFFF
        var va = 0
        if pa < CART_END or pa >= BIOS_BASE then
            va = mem[pa + 1]
        else
            va = read8(pa)
        end
        var cca = regCC & 0xF1
        if va == 0 then
            cca = cca | CC_Z
        elseif va >= 0x80 then
            cca = cca | CC_N
        end
        regCC = cca
        regA = va
        return 2
    case 0xC6                   ## LDB immediate
        var pb = regPC
        regPC = (pb + 1) & 0xFFFF
        var vb = 0
        if pb < CART_END or pb >= BIOS_BASE then
            vb = mem[pb + 1]
        else
            vb = read8(pb)
        end
        var ccb = regCC & 0xF1
        if vb == 0 then
            ccb = ccb | CC_Z
        elseif vb >= 0x80 then
            ccb = ccb | CC_N
        end
        regCC = ccb
        regB = vb
        return 2
    case 0x97, 0xD7             ## STA, STB direct
        var ps = regPC
        regPC = (ps + 1) & 0xFFFF
        var lo = 0
        if ps < CART_END or ps >= BIOS_BASE then
            lo = mem[ps + 1]
        else
            lo = read8(ps)
        end
        var vs = regA
        if op == 0xD7 then
            vs = regB
        end
        var ccs = regCC & 0xF1
        if vs == 0 then
            ccs = ccs | CC_Z
        elseif vs >= 0x80 then
            ccs = ccs | CC_N
        end
        regCC = ccs
        var eas = (regDP << 8) | lo
        if eas >= VIA_BASE and eas < VIA_END then
            busWrites += 1
            viaWrite(eas & 0xF, vs)
        else
            write8(eas, vs)
        end
        return 4
    case 0xA6                   ## LDA indexed
        var ea6 = 0
        var pbx = regPC
        regPC = (pbx + 1) & 0xFFFF
        var pbyte = 0
        if pbx < CART_END or pbx >= BIOS_BASE then
            pbyte = mem[pbx + 1]
        else
            pbyte = read8(pbx)
        end
        if pbyte == 0xC0 then       ## ,U+
            ea6 = rg[RU]
            rg[RU] = (ea6 + 1) & 0xFFFF
            extraCycles = 2
        elseif pbyte == 0x86 then   ## A,X
            var sa = regA
            if sa >= 0x80 then
                sa -= 0x100
            end
            ea6 = (rg[RX] + sa) & 0xFFFF
            extraCycles = 1
        else
            ea6 = indexedEAFrom(pbyte)
        end
        var v6 = 0
        if ea6 < CART_END or ea6 >= BIOS_BASE then
            v6 = mem[ea6 + 1]
        else
            v6 = read8(ea6)
        end
        var cc6 = regCC & 0xF1
        if v6 == 0 then
            cc6 = cc6 | CC_Z
        elseif v6 >= 0x80 then
            cc6 = cc6 | CC_N
        end
        regCC = cc6
        regA = v6
        return 4 + extraCycles
    case 0xD5                   ## BITB direct
        var pt = regPC
        regPC = (pt + 1) & 0xFFFF
        var lot = 0
        if pt < CART_END or pt >= BIOS_BASE then
            lot = mem[pt + 1]
        else
            lot = read8(pt)
        end
        var eat = (regDP << 8) | lot
        var vt = 0
        if eat >= VIA_BASE and eat < VIA_END then
            vt = viaRead(eat & 0xF)
        else
            vt = read8(eat)
        end
        vt = regB & vt
        var cct = regCC & 0xF1
        if vt == 0 then
            cct = cct | CC_Z
        elseif vt >= 0x80 then
            cct = cct | CC_N
        end
        regCC = cct
        return 4
    case 0xB6                   ## LDA extended
        var pe = regPC
        regPC = (pe + 2) & 0xFFFF
        var eae = 0
        if pe < CART_END - 1 or (pe >= BIOS_BASE and pe < 0xFFFF) then
            eae = (mem[pe + 1] << 8) | mem[pe + 2]
        else
            eae = read16(pe)
        end
        var ve = 0
        if eae < CART_END or eae >= BIOS_BASE then
            ve = mem[eae + 1]
        else
            ve = read8(eae)
        end
        var cce = regCC & 0xF1
        if ve == 0 then
            cce = cce | CC_Z
        elseif ve >= 0x80 then
            cce = cce | CC_N
        end
        regCC = cce
        regA = ve
        return 5
    case 0xCC                   ## LDD immediate
        var pl = regPC
        regPC = (pl + 2) & 0xFFFF
        var vl = 0
        if pl < CART_END - 1 or (pl >= BIOS_BASE and pl < 0xFFFF) then
            vl = (mem[pl + 1] << 8) | mem[pl + 2]
        else
            vl = read16(pl)
        end
        var ccl = regCC & 0xF1
        if vl == 0 then
            ccl = ccl | CC_Z
        elseif vl >= 0x8000 then
            ccl = ccl | CC_N
        end
        regCC = ccl
        regA = vl >> 8
        regB = vl & 0xFF
        return 3
    case 0x5A                   ## DECB
        var vd = regB
        var rd = (vd - 1) & 0xFF
        var ccd = regCC & 0xF1
        if rd == 0 then
            ccd = ccd | CC_Z
        elseif rd >= 0x80 then
            ccd = ccd | CC_N
        elseif vd == 0x80 then
            ccd = ccd | CC_V
        end
        regCC = ccd
        regB = rd
        return 2
    else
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
        end
        return alu(op, 0)
    end
end


## ── The loop that runs the program ───────────────────────────────────────────────────────────────────────────────────────────
## What costs time in Ollin is a call, a global variable and every copy of a value, so `cpuFast` keeps the registers, the clock and the
## tables in local variables and does the instructions that make most of a run itself, from a decoded table (`FAST`); every other
## instruction, and every interrupt, is handed to `execute` and `stepWithInterrupts` with the registers written back to the globals first
## and read again after. `fastCpu` false runs everything through them, which the tests compare.
## The most frequent opcodes have a case of their own in the loop; the table (`FAST`) also lists them, which is what the test walks, and is the
## decoding of all the others.
global fastCpu = true

enum Fm
    NONE,
    IMM8,
    IMM16,
    DIR,
    EXT,
    IDX,
    REL,
end

enum Fk
    NOP = 1,
    BRANCH,
    LD,
    ST,
    BIT,
    AND,
    OR,
    EOR,
    CMP,
    SUB,
    ADD,
    DEC,
    INC,
    CLR,
    TST,
    DECM,
    INCM,
    CLRM,
    TSTM,
    LDD,
    LDX,
    LDU,
    SUBD,
    ADDD,
    CMPX,
    LEA,
    RTS,
    JSR,
    JMP,
    NEGM,
    ASL,
end

## The word of an opcode the fast loop does: its addressing mode (bits 0-2), whether it reads memory (bit 3), its cycles before what an
## indexed address adds (bits 4-7), what it does (bits 8-15) and whether it works on B (bit 16). Zero is an opcode it leaves to `execute`.
const READS = 8
const ON_B = 0x10000
const WIDE = 0x20000                ## the operand is a word
global FAST = [0].repeat(256)
global NZ = [0].repeat(256)     ## the N and Z bits of an 8-bit result
global IDX_OK = [0].repeat(256) ## the post-bytes of an indexed address the fast loop computes: a 5-bit offset, `,R`, `A,X` and `,U+`

func fastDef(op, mode, cycles, kind, flags)
    FAST[op + 1] = mode | (cycles << 4) | (kind << 8) | flags
end

for v = 0, 255 do
    if v == 0 then
        NZ[v + 1] = CC_Z
    elseif v >= 0x80 then
        NZ[v + 1] = CC_N
    end
    if v < 0x80 or (v & 0x9F) == 0x84 or v == 0x86 or v == 0xC0 then
        IDX_OK[v + 1] = 1
    end
end

fastDef(0x12, Fm.NONE, 2, Fk.NOP, 0)
for op = 0x20, 0x2F do
    fastDef(op, Fm.REL, 3, Fk.BRANCH, 0)
end
for op = 0x80, 0xFF do
    var low = op & 0xF
    var mode = [Fm.IMM8, Fm.DIR, Fm.IDX, Fm.EXT][((op >> 4) & 3) + 1]
    var cycles = T8[((op >> 4) & 3) + 1]
    var side = op >= 0xC0 and ON_B or 0
    var reads = READS
    if mode == Fm.IMM8 then
        reads = 0               ## an immediate operand is read by the decoding
    end
    switch low
    case 0
        fastDef(op, mode, cycles, Fk.SUB, side | reads)
    case 1
        fastDef(op, mode, cycles, Fk.CMP, side | reads)
    case 4
        fastDef(op, mode, cycles, Fk.AND, side | reads)
    case 5
        fastDef(op, mode, cycles, Fk.BIT, side | reads)
    case 6
        fastDef(op, mode, cycles, Fk.LD, side | reads)
    case 7
        if mode <> Fm.IMM8 then
            fastDef(op, mode, cycles, Fk.ST, side)
        end
    case 8
        fastDef(op, mode, cycles, Fk.EOR, side | reads)
    case 0xA
        fastDef(op, mode, cycles, Fk.OR, side | reads)
    case 0xB
        fastDef(op, mode, cycles, Fk.ADD, side | reads)
    end
end
## The word operations: LDD, LDX, LDU, SUBD, ADDD and CMPX, in their four modes from `base` (0x80 for the A column, 0xC0 for the B one).
func fastDef16(base, kind, extra)
    for m = 0, 3 do
        var mode = [Fm.IMM16, Fm.DIR, Fm.IDX, Fm.EXT][m + 1]
        var flags = WIDE
        if m > 0 then
            flags = flags | READS
        end
        fastDef(base + (m << 4), mode, T8[m + 1] + extra, kind, flags)
    end
end

fastDef16(0xCC, Fk.LDD, 1)
fastDef16(0x8E, Fk.LDX, 1)
fastDef16(0xCE, Fk.LDU, 1)
fastDef16(0x83, Fk.SUBD, 2)
fastDef16(0xC3, Fk.ADDD, 2)
fastDef16(0x8C, Fk.CMPX, 2)
for op = 0x30, 0x33 do
    fastDef(op, Fm.IDX, 4, Fk.LEA, 0)
end
fastDef(0x39, Fm.NONE, 5, Fk.RTS, 0)
fastDef(0x9D, Fm.DIR, 7, Fk.JSR, 0)
fastDef(0xAD, Fm.IDX, 7, Fk.JSR, 0)
fastDef(0xBD, Fm.EXT, 8, Fk.JSR, 0)
fastDef(0x0E, Fm.DIR, 3, Fk.JMP, 0)
fastDef(0x6E, Fm.IDX, 3, Fk.JMP, 0)
fastDef(0x7E, Fm.EXT, 4, Fk.JMP, 0)
fastDef(0x00, Fm.DIR, 6, Fk.NEGM, READS)
fastDef(0x60, Fm.IDX, 6, Fk.NEGM, READS)
fastDef(0x70, Fm.EXT, 7, Fk.NEGM, READS)
fastDef(0x48, Fm.NONE, 2, Fk.ASL, 0)
fastDef(0x58, Fm.NONE, 2, Fk.ASL, ON_B)

for side = 0, 1 do
    var base = side == 0 and 0x40 or 0x50
    var flag = 0
    if side == 1 then
        flag = ON_B
    end
    fastDef(base | 0xA, Fm.NONE, 2, Fk.DEC, flag)
    fastDef(base | 0xC, Fm.NONE, 2, Fk.INC, flag)
    fastDef(base | 0xD, Fm.NONE, 2, Fk.TST, flag)
    fastDef(base | 0xF, Fm.NONE, 2, Fk.CLR, flag)
end
for mode = 0, 2 do
    var high = [0x00, 0x60, 0x70][mode + 1]
    var fm = [Fm.DIR, Fm.IDX, Fm.EXT][mode + 1]
    var cycles = mode == 2 and 7 or 6
    fastDef(high | 0xA, fm, cycles, Fk.DECM, READS)
    fastDef(high | 0xC, fm, cycles, Fk.INCM, READS)
    fastDef(high | 0xD, fm, cycles, Fk.TSTM, READS)
    fastDef(high | 0xF, fm, cycles, Fk.CLRM, READS)
end

func cpuFast()
    var ram = mem
    var xs = rg
    var ft = FAST
    var nz = NZ
    var okx = IDX_OK
    var limit = runLimit
    var cartEnd = CART_END
    var biosBase = BIOS_BASE
    var ramBase = RAM_BASE
    var ramEnd = RAM_END
    var viaBase = VIA_BASE
    var viaEnd = VIA_END
    var romLow = CART_END - 3        ## below it and from BIOS_BASE to romHigh, an instruction and its operand bytes are all in ROM
    var romHigh = 0xFFFD
    var wideEnd = CART_END - 1
    var m3 = 3
    var m7 = 7
    var mF = 0xF
    var m8 = 0xFF
    var m16 = 0xFFFF
    var m1FF = 0x1FF
    var mRam = RAM_SIZE - 1
    var mNZV = 0xF1
    var m1FFFF = 0x1FFFF
    var h8000 = 0x8000
    var rs = RS
    var leaTarget = LEA_TARGET
    var s4 = 4
    var s7 = 7
    var s8 = 8
    var h80 = 0x80
    var k1 = 1
    var k2 = 2
    var rx = RX
    var ru = RU
    var a = regA
    var b = regB
    var dp = regDP
    var cc = regCC
    var pc = regPC
    var t = totalCycles
    var due = viaDue
    var bw = busWrites
    var pend = attention or (viaIfr & viaIer & 0x7F) <> 0
    var lim = 0
    while t < limit do
        if t >= due then
            totalCycles = t
            viaSync()
            due = viaDue
            pend = attention or (viaIfr & viaIer & 0x7F) <> 0
        end
        lim = limit
        if pend then
            lim = 0
        elseif due < lim then
            lim = due
        end
        if pend and t < limit then
            totalCycles = t
            regA = a
            regB = b
            regDP = dp
            regCC = cc
            regPC = pc
            busWrites = bw
            var taken = stepWithInterrupts()
            attention = irqLine or firqLine or nmiPending or syncing or waitingCwai
            a = regA
            b = regB
            dp = regDP
            cc = regCC
            pc = regPC
            t = totalCycles + taken
            bw = busWrites
            due = viaDue
            pend = attention or (viaIfr & viaIer & 0x7F) <> 0
            continue
        end
        while t < lim do
            var slow = false
            var cycles = 0
            var op = ram[pc + 1]
            if pc < romLow or (pc >= biosBase and pc < romHigh) then
                switch op
                case 0x12
                    pc += 1
                    cycles = 2
                case 0x86
                    a = ram[pc + 2]
                    cc = (cc & mNZV) | nz[a + 1]
                    pc += 2
                    cycles = 2
                case 0xC6
                    b = ram[pc + 2]
                    cc = (cc & mNZV) | nz[b + 1]
                    pc += 2
                    cycles = 2
                case 0x97, 0xD7
                    var v = a
                    if op == 0xD7 then
                        v = b
                    end
                    cc = (cc & mNZV) | nz[v + 1]
                    var ea = (dp << s8) | ram[pc + 2]
                    pc += 2
                    cycles = 4
                    bw += 1
                    if ea >= ramBase and ea < ramEnd then
                        ram[ramBase + (ea & mRam) + 1] = v
                    elseif ea >= viaBase and ea < viaEnd then
                        totalCycles = t
                        viaWrite(ea & mF, v)
                        lim = 0
                    end
                case 0x5A
                    var res = (b - 1) & m8
                    cc = (cc & mNZV) | nz[res + 1] | (b == h80 and k2 or 0)
                    b = res
                    pc += 1
                    cycles = 2
                case 0x26, 0x27, 0x2A, 0x20
                    var holds = true
                    if op == 0x26 then
                        holds = (cc & s4) == 0
                    elseif op == 0x27 then
                        holds = (cc & s4) <> 0
                    elseif op == 0x2A then
                        holds = (cc & s8) == 0
                    end
                    cycles = 3
                    var rel = ram[pc + 2]
                    var ip = pc
                    pc += 2
                    if holds then
                        if rel >= h80 then
                            rel -= 0x100
                            pc = (pc + rel) & m16
                            if rel >= -8 then
                                totalCycles = t
                                regA = a
                                regB = b
                                regDP = dp
                                regCC = cc
                                regPC = pc
                                busWrites = bw
                                instrPC = ip
                                if op == 0x26 then
                                    skipDelayLoop()
                                end
                                skipIdleLoop()
                                a = regA
                                b = regB
                                cc = regCC
                                t = totalCycles
                            end
                        else
                            pc = (pc + rel) & m16
                        end
                    end
                else
                    var w = ft[op + 1]
                    if w == 0 or ((w & m7) == Fm.IDX and okx[ram[pc + 2] + 1] == 0) then
                        slow = true
                    else
                        cycles = (w >> s4) & mF
                        var kind = (w >> s8) & m8
                        var ip = pc
                        var ea = 0
                        var m = 0
                        switch w & m7
                        case Fm.NONE
                            pc += 1
                        case Fm.IMM8
                            m = ram[pc + 2]
                            pc += 2
                        case Fm.IMM16
                            m = (ram[pc + 2] << s8) | ram[pc + 3]
                            pc += 3
                        case Fm.DIR
                            ea = (dp << s8) | ram[pc + 2]
                            pc += 2
                        case Fm.EXT
                            ea = (ram[pc + 2] << s8) | ram[pc + 3]
                            pc += 3
                        case Fm.IDX
                            var pb = ram[pc + 2]
                            var rn = ((pb >> 5) & m3) + 1
                            pc += 2
                            if pb < h80 then
                                var off = pb & 0x1F
                                if off >= 0x10 then
                                    off -= 0x20
                                end
                                ea = (xs[rn] + off) & m16
                                cycles += 1
                            elseif pb == 0xC0 then
                                ea = xs[ru]
                                xs[ru] = (ea + 1) & m16
                                cycles += 2
                            elseif pb == 0x86 then
                                var sa = a
                                if sa >= h80 then
                                    sa -= 0x100
                                end
                                ea = (xs[rx] + sa) & m16
                                cycles += 1
                            else
                                ea = xs[rn]
                            end
                        case Fm.REL
                            m = ram[pc + 2]
                            pc += 2
                        end
                        if (w & WIDE) <> 0 and (w & READS) <> 0 then
                            if ea < wideEnd or (ea >= biosBase and ea < 0xFFFF) then
                                m = (ram[ea + 1] << s8) | ram[ea + 2]
                            elseif ea >= ramBase and ea < ramEnd - 1 then
                                m = (ram[ramBase + (ea & mRam) + 1] << s8) | ram[ramBase + ((ea + 1) & mRam) + 1]
                            else
                                totalCycles = t
                                m = read16(ea)
                                lim = 0
                            end
                        elseif (w & READS) <> 0 then
                            if ea < cartEnd or ea >= biosBase then
                                m = ram[ea + 1]
                            elseif ea >= ramBase and ea < ramEnd then
                                m = ram[ramBase + (ea & mRam) + 1]
                            elseif ea >= viaBase and ea < viaEnd then
                                totalCycles = t
                                m = viaRead(ea & mF)
                                lim = 0
                            else
                                m = 0xFF
                            end
                        end
                        var acc = a
                        if (w & ON_B) <> 0 then
                            acc = b
                        end
                        var out = -1                    ## the byte to write back to `ea`
                        var store = false               ## the result goes back to the accumulator
                        switch kind
                        case Fk.NOP
                        case Fk.BRANCH
                            var holds = false
                            switch op
                            case 0x21
                                holds = false
                            case 0x22
                                holds = (cc & 5) == 0
                            case 0x23
                                holds = (cc & 5) <> 0
                            case 0x24
                                holds = (cc & k1) == 0
                            case 0x25
                                holds = (cc & k1) <> 0
                            case 0x28
                                holds = (cc & k2) == 0
                            case 0x29
                                holds = (cc & k2) <> 0
                            case 0x2B
                                holds = (cc & s8) <> 0
                            case 0x2C
                                holds = (((cc >> 3) ~ (cc >> 1)) & k1) == 0
                            case 0x2D
                                holds = (((cc >> 3) ~ (cc >> 1)) & k1) <> 0
                            case 0x2E
                                holds = (cc & s4) == 0 and (((cc >> 3) ~ (cc >> 1)) & k1) == 0
                            case 0x2F
                                holds = (cc & s4) <> 0 or (((cc >> 3) ~ (cc >> 1)) & k1) <> 0
                            end
                            if holds then
                                var rel = m
                                if rel >= h80 then
                                    rel -= 0x100
                                end
                                pc = (pc + rel) & m16
                                if rel < 0 and rel >= -8 then
                                    totalCycles = t
                                    regA = a
                                    regB = b
                                    regDP = dp
                                    regCC = cc
                                    regPC = pc
                                    busWrites = bw
                                    instrPC = ip
                                    skipIdleLoop()
                                    a = regA
                                    b = regB
                                    cc = regCC
                                    t = totalCycles
                                end
                            end
                        case Fk.LD
                            acc = m
                            cc = (cc & mNZV) | nz[m + 1]
                            store = true
                        case Fk.ST
                            out = acc
                            cc = (cc & mNZV) | nz[acc + 1]
                        case Fk.BIT
                            cc = (cc & mNZV) | nz[(acc & m) + 1]
                        case Fk.AND
                            acc = acc & m
                            cc = (cc & mNZV) | nz[acc + 1]
                            store = true
                        case Fk.OR
                            acc = acc | m
                            cc = (cc & mNZV) | nz[acc + 1]
                            store = true
                        case Fk.EOR
                            acc = acc ~ m
                            cc = (cc & mNZV) | nz[acc + 1]
                            store = true
                        case Fk.CMP, Fk.SUB
                            var diff = (acc - m) & m1FF
                            var res = diff & m8
                            cc = (cc & 0xF0) | (((acc ~ m) & (acc ~ diff) & h80) >> 6) | ((diff >> s8) & k1) | nz[res + 1]
                            if kind == Fk.SUB then
                                acc = res
                                store = true
                            end
                        case Fk.ADD
                            var sum = acc + m
                            var res = sum & m8
                            cc = (cc & 0xD0) | (((acc ~ m ~ sum) << 1) & 0x20) | (((acc ~ sum) & (m ~ sum) & h80) >> 6) | ((sum >> s8) & k1) | nz[res + 1]
                            acc = res
                            store = true
                        case Fk.DEC
                            var res = (acc - 1) & m8
                            cc = (cc & mNZV) | nz[res + 1] | (acc == h80 and k2 or 0)
                            acc = res
                            store = true
                        case Fk.INC
                            var res = (acc + 1) & m8
                            cc = (cc & mNZV) | nz[res + 1] | (acc == 0x7F and k2 or 0)
                            acc = res
                            store = true
                        case Fk.CLR
                            cc = (cc & 0xF0) | CC_Z
                            acc = 0
                            store = true
                        case Fk.TST
                            cc = (cc & mNZV) | nz[acc + 1]
                        case Fk.DECM
                            out = (m - 1) & m8
                            cc = (cc & mNZV) | nz[out + 1] | (m == h80 and k2 or 0)
                        case Fk.INCM
                            out = (m + 1) & m8
                            cc = (cc & mNZV) | nz[out + 1] | (m == 0x7F and k2 or 0)
                        case Fk.CLRM
                            cc = (cc & 0xF0) | CC_Z
                            out = 0
                        case Fk.TSTM
                            cc = (cc & mNZV) | nz[m + 1]
                        case Fk.LDD, Fk.LDX, Fk.LDU
                            var flag16 = 0
                            if m == 0 then
                                flag16 = CC_Z
                            elseif m >= h8000 then
                                flag16 = CC_N
                            end
                            cc = (cc & mNZV) | flag16
                            if kind == Fk.LDD then
                                a = m >> s8
                                b = m & m8
                            elseif kind == Fk.LDX then
                                xs[rx] = m
                            else
                                xs[ru] = m
                            end
                        case Fk.SUBD, Fk.CMPX
                            var d16 = xs[rx]
                            if kind == Fk.SUBD then
                                d16 = (a << s8) | b
                            end
                            var diff16 = (d16 - m) & m1FFFF
                            var res16 = diff16 & m16
                            var flagz = 0
                            if res16 == 0 then
                                flagz = CC_Z
                            elseif res16 >= h8000 then
                                flagz = CC_N
                            end
                            cc = (cc & 0xF0) | (((d16 ~ m) & (d16 ~ diff16) & h8000) >> 14) | ((diff16 >> 16) & k1) | flagz
                            if kind == Fk.SUBD then
                                a = res16 >> s8
                                b = res16 & m8
                            end
                        case Fk.ADDD
                            var d16 = (a << s8) | b
                            var sum16 = d16 + m
                            var res16 = sum16 & m16
                            var flagz = 0
                            if res16 == 0 then
                                flagz = CC_Z
                            elseif res16 >= h8000 then
                                flagz = CC_N
                            end
                            cc = (cc & 0xF0) | (((d16 ~ sum16) & (m ~ sum16) & h8000) >> 14) | ((sum16 >> 16) & k1) | flagz
                            a = res16 >> s8
                            b = res16 & m8
                        case Fk.LEA
                            xs[leaTarget[(op & m3) + 1]] = ea
                            if op < 0x32 then
                                cc = cc & 0xFB
                                if ea == 0 then
                                    cc = cc | CC_Z
                                end
                            end
                        case Fk.RTS
                            var sp = xs[rs]
                            xs[rs] = (sp + 2) & m16
                            if sp >= ramBase and sp < ramEnd - 1 then
                                pc = (ram[ramBase + (sp & mRam) + 1] << s8) | ram[ramBase + ((sp + 1) & mRam) + 1]
                            else
                                totalCycles = t
                                pc = read16(sp)
                                lim = 0
                            end
                        case Fk.JSR
                            var sp = (xs[rs] - 2) & m16
                            xs[rs] = sp
                            if sp >= ramBase and sp < ramEnd - 1 then
                                bw += 2
                                ram[ramBase + (sp & mRam) + 1] = pc >> s8
                                ram[ramBase + ((sp + 1) & mRam) + 1] = pc & m8
                            else
                                totalCycles = t
                                busWrites = bw
                                write16(sp, pc)
                                bw = busWrites
                                lim = 0
                            end
                            pc = ea
                        case Fk.JMP
                            pc = ea
                        case Fk.NEGM
                            var diffn = (0 - m) & m1FF
                            out = diffn & m8
                            cc = (cc & 0xF0) | (((0 ~ m) & (0 ~ diffn) & h80) >> 6) | ((diffn >> s8) & k1) | nz[out + 1]
                        case Fk.ASL
                            var shifted = (acc << k1) & m8
                            cc = (cc & 0xF0) | (acc >> s7) | ((((acc >> s7) ~ (acc >> 6)) & k1) << 1) | nz[shifted + 1]
                            acc = shifted
                            store = true
                        end
                        if store then
                            if (w & ON_B) <> 0 then
                                b = acc
                            else
                                a = acc
                            end
                        end
                        if out >= 0 then
                            bw += 1
                            if ea >= ramBase and ea < ramEnd then
                                ram[ramBase + (ea & mRam) + 1] = out
                            elseif ea >= viaBase and ea < viaEnd then
                                totalCycles = t
                                viaWrite(ea & mF, out)
                                lim = 0
                            end
                        end
                    end
                end
            else
                slow = true
            end
            if slow then
                totalCycles = t
                regA = a
                regB = b
                regDP = dp
                regCC = cc
                regPC = pc
                busWrites = bw
                cycles = execute()
                a = regA
                b = regB
                dp = regDP
                cc = regCC
                pc = regPC
                t = totalCycles
                bw = busWrites
                lim = 0
            end
            t += cycles
        end
        if lim == 0 then
            due = viaDue
            pend = attention or (viaIfr & viaIer & 0x7F) <> 0
        end
    end
    totalCycles = t
    regA = a
    regB = b
    regDP = dp
    regCC = cc
    regPC = pc
    busWrites = bw
end

## Runs instructions until at least `budget` cycles have gone by; returns the cycles actually run.
func cpuRun(budget)
    var start = totalCycles
    runLimit = start + budget
    idleBranch = -1             ## the host may have changed an input since the last run: a trip seen then is not compared with one seen now
    attention = irqLine or firqLine or nmiPending or syncing or waitingCwai
    try
        if fastCpu then
            cpuFast()
        end
        while totalCycles < runLimit do
            ## the body of step, written out: this is the loop that runs for the whole of the program
            var cycles = 0
            if attention or (viaIfr & viaIer & 0x7F) <> 0 then
                cycles = stepWithInterrupts()
                attention = irqLine or firqLine or nmiPending or syncing or waitingCwai
            else
                cycles = execute()
            end
            totalCycles += cycles
            if totalCycles >= viaDue then
                viaSync()
            end
        end
    catch e
        runLimit = 0
        throw e
    end
    runLimit = 0
    viaCatchUp()
    return totalCycles - start
end
