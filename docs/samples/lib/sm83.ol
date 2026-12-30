## The Sharp SM83 of the Game Boy, one instruction at a time: every opcode of the main page and of the CB page, the interrupts, HALT with its bug, and the delay of EI.
## Time is counted in T-states and kept to the machine cycle (4 T-states): `cpuT` is how far into the instruction the processor is, and it moves BEFORE each access to
## the bus, so that the machine behind `read8` and `write8` knows the exact moment of a read or a write. An instruction that reads and writes in the same machine
## cycles as the chip does is what lets the video chip be stopped at the right dot when a game changes a register in the middle of a line.
##
## Conventions. A byte is an integer 0..255 and a word 0..65535, kept so by masking. A number is not a condition in Ollin: a flag test is a comparison with 0, never the bare
## value. The registers B C D E H L F A are one array, in the order of their 3-bit codes (F stands where the code 6 of the opcodes, "(HL)", would be: that code never
## indexes the array), so an opcode is decoded to a register by `rg[code + 1]`. The flags are the high nibble of F: Z 0x80, N 0x40, H 0x20, C 0x10.
##
## The bus is the machine's, and its file comes first: the core calls `read8(address)` and `write8(address, value)`, which are the machine's own. The interrupt
## flags are `regIF` and `regIE`; the bus maps IE to FFFF and the machine maps IF to FF0F.
##
## What is not modelled: the wake-up delay after a HALT, and the low-power state of STOP (it is a one-byte no-op).

import "keep.ol"

const FZ = 0x80
const FN = 0x40
const FH = 0x20
const FC = 0x10

global rg = [0].repeat(8)       ## B C D E H L F A
global regSP = 0
global jumpedBack = 0            ## a jump went back a little: a loop may be turning (the machine looks at it, and clears it). The offset byte of a relative jump, 1 for JP, 0 when none did
global regPC = 0
global ime = 0                  ## the master interrupt switch
global eiDelay = 0              ## 1 right after an EI: the switch goes on after the NEXT instruction
global eiApply = 0              ## the delay the instruction being run started with
global haltedFlag = false
global haltBug = false          ## a HALT that did not halt: the next opcode is read twice
global crashed = false          ## an opcode that does not exist locks the processor
global unusual = false           ## an EI, a halt, its bug or a lock may be at work: `step` looks at each of them then, and at none when it is false
global regIF = 0                ## the interrupt requests, the low 5 bits
global regIE = 0                ## the interrupts that are allowed
global cpuT = 0                 ## the T-states run so far in the instruction being run

global ZT = [0].repeat(256)     ## the Z flag of a byte, indexed by byte + 1
ZT[1] = FZ

## The state of the processor after the boot ROM of the DMG has run.
func cpuReset()
    rg[1] = 0x00
    rg[2] = 0x13
    rg[3] = 0x00
    rg[4] = 0xD8
    rg[5] = 0x01
    rg[6] = 0x4D
    rg[7] = 0xB0
    rg[8] = 0x01
    regSP = 0xFFFE
    regPC = 0x0100
    ime = 0
    eiDelay = 0
    eiApply = 0
    haltedFlag = false
    haltBug = false
    crashed = false
    unusual = false
    regIF = 0
    regIE = 0
    cpuT = 0
end

func cpuState()
    return {rg: rg.copy(), sp: regSP, pc: regPC, ime: ime, ei: eiDelay, halted: haltedFlag, bug: haltBug, crashed: crashed, iflag: regIF, ie: regIE}
end

func cpuStateValid(s)
    return isShaped(s, ["halted", "bug", "crashed"], {sp: [0, 0xFFFF], pc: [0, 0xFFFF], ime: [0, 1], ei: [0, 1], iflag: [0, 0x1F], ie: [0, 255]}, {}) and isBytes(s.rg, 8) and (s.rg[7] & 0x0F) == 0
end

func cpuRestore(s)
    rg.overwrite(1, s.rg)
    regSP = s.sp
    regPC = s.pc
    ime = s.ime
    eiDelay = s.ei
    haltedFlag = s.halted
    haltBug = s.bug
    crashed = s.crashed
    unusual = true
    regIF = s.iflag
    regIE = s.ie
end

## ── Registers, memory and the stack ──────────────────────────────────────────────────────────────────────────────────────────

func getHL()
    return (rg[5] << 8) | rg[6]
end

func setHL(v)
    rg[5] = v >> 8
    rg[6] = v & 0xFF
end

func getRR(p)
    switch p
    case 0
        return (rg[1] << 8) | rg[2]
    case 1
        return (rg[3] << 8) | rg[4]
    case 2
        return (rg[5] << 8) | rg[6]
    else
        return regSP
    end
end

## The eight registers in one number, to compare them all at once.
func packedRegs()
    return rg[1] | (rg[2] << 8) | (rg[3] << 16) | (rg[4] << 24) | (rg[5] << 32) | (rg[6] << 40) | (rg[7] << 48) | (rg[8] << 56)
end

func setRR(p, v)
    switch p
    case 0
        rg[1] = v >> 8
        rg[2] = v & 0xFF
    case 1
        rg[3] = v >> 8
        rg[4] = v & 0xFF
    case 2
        rg[5] = v >> 8
        rg[6] = v & 0xFF
    else
        regSP = v
    end
end

## A read or a write takes the machine cycle it is made in.
func rdm(a)
    cpuT += 4
    return read8(a)
end

func wrm(a, v)
    cpuT += 4
    write8(a, v)
end

func fetch8()
    cpuT += 4
    var v = read8(regPC)
    regPC = (regPC + 1) & 0xFFFF
    return v
end

func fetch16()
    var lo = fetch8()
    return lo | (fetch8() << 8)
end

func push16(v)
    regSP = (regSP - 1) & 0xFFFF
    wrm(regSP, v >> 8)
    regSP = (regSP - 1) & 0xFFFF
    wrm(regSP, v & 0xFF)
end

func pop16()
    var lo = rdm(regSP)
    regSP = (regSP + 1) & 0xFFFF
    var hi = rdm(regSP)
    regSP = (regSP + 1) & 0xFFFF
    return lo | (hi << 8)
end

## ── Arithmetic and logic ─────────────────────────────────────────────────────────────────────────────────────────────────────

## The operation `y` (ADD ADC SUB SBC AND XOR OR CP) of A with `v`.
func alu(y, v)
    var a = rg[8]
    var r = 0
    switch y
    case 0
        r = a + v
        rg[7] = ZT[(r & 0xFF) + 1] | (((a ~ v ~ r) & 0x10) << 1) | ((r & 0x100) >> 4)
        rg[8] = r & 0xFF
    case 1
        r = a + v + ((rg[7] & FC) >> 4)
        rg[7] = ZT[(r & 0xFF) + 1] | (((a ~ v ~ r) & 0x10) << 1) | ((r & 0x100) >> 4)
        rg[8] = r & 0xFF
    case 2
        r = a - v
        rg[7] = ZT[(r & 0xFF) + 1] | FN | (((a ~ v ~ r) & 0x10) << 1) | ((r & 0x100) >> 4)
        rg[8] = r & 0xFF
    case 3
        r = a - v - ((rg[7] & FC) >> 4)
        rg[7] = ZT[(r & 0xFF) + 1] | FN | (((a ~ v ~ r) & 0x10) << 1) | ((r & 0x100) >> 4)
        rg[8] = r & 0xFF
    case 4
        r = a & v
        rg[7] = ZT[r + 1] | FH
        rg[8] = r
    case 5
        r = a ~ v
        rg[7] = ZT[r + 1]
        rg[8] = r
    case 6
        r = a | v
        rg[7] = ZT[r + 1]
        rg[8] = r
    else
        r = a - v
        rg[7] = ZT[(r & 0xFF) + 1] | FN | (((a ~ v ~ r) & 0x10) << 1) | ((r & 0x100) >> 4)
    end
end

func inc8(v)
    var r = (v + 1) & 0xFF
    rg[7] = (rg[7] & FC) | ZT[r + 1] | (((v ~ r) & 0x10) << 1)
    return r
end

func dec8(v)
    var r = (v - 1) & 0xFF
    rg[7] = (rg[7] & FC) | FN | ZT[r + 1] | (((v ~ r) & 0x10) << 1)
    return r
end

func addHL(v)
    var hl = getHL()
    var r = hl + v
    rg[7] = (rg[7] & FZ) | (((hl ~ v ~ r) & 0x1000) >> 7) | ((r & 0x10000) >> 12)
    setHL(r & 0xFFFF)
end

## SP plus a signed byte, with the flags ADD SP,e and LD HL,SP+e share: Z and N cleared, H and C from the low byte alone.
func spPlus(e)
    var s = regSP
    var v = e & 0xFF
    rg[7] = ((((s & 0xF) + (v & 0xF)) & 0x10) << 1) | ((((s & 0xFF) + v) & 0x100) >> 4)
    if e >= 0x80 then
        e -= 0x100
    end
    return (s + e) & 0xFFFF
end

## The rotates and shifts `y` (RLC RRC RL RR SLA SRA SWAP SRL) of a byte; Z, N=0, H=0 and C are set.
func rotateShift(y, v)
    var c = (rg[7] & FC) >> 4
    var r = 0
    var co = 0
    switch y
    case 0
        co = v >> 7
        r = ((v << 1) | co) & 0xFF
    case 1
        co = v & 1
        r = (v >> 1) | (co << 7)
    case 2
        co = v >> 7
        r = ((v << 1) | c) & 0xFF
    case 3
        co = v & 1
        r = (v >> 1) | (c << 7)
    case 4
        co = v >> 7
        r = (v << 1) & 0xFF
    case 5
        co = v & 1
        r = (v >> 1) | (v & 0x80)
    case 6
        r = ((v << 4) | (v >> 4)) & 0xFF
    else
        co = v & 1
        r = v >> 1
    end
    rg[7] = ZT[r + 1] | (co << 4)
    return r
end

func daa()
    var a = rg[8]
    var f = rg[7]
    var c = f & FC
    if (f & FN) == 0 then
        if c <> 0 or a > 0x99 then
            a += 0x60
            c = FC
        end
        if (f & FH) <> 0 or (a & 0x0F) > 9 then
            a += 6
        end
    else
        if c <> 0 then
            a -= 0x60
        end
        if (f & FH) <> 0 then
            a -= 6
        end
    end
    a = a & 0xFF
    rg[8] = a
    rg[7] = ZT[a + 1] | (f & FN) | c
end

## Whether the condition `cc` (NZ Z NC C) holds.
func condition(cc)
    var f = rg[7]
    switch cc
    case 0
        return (f & FZ) == 0
    case 1
        return (f & FZ) <> 0
    case 2
        return (f & FC) == 0
    else
        return (f & FC) <> 0
    end
end

## ── The CB page ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

func execCB(op)
    var x = op >> 6
    var y = (op >> 3) & 7
    var z = op & 7
    var v = 0
    if z == 6 then
        v = rdm(getHL())
    else
        v = rg[z + 1]
    end
    var r = v
    if x == 0 then
        r = rotateShift(y, v)
    elseif x == 1 then
        rg[7] = (rg[7] & FC) | FH | ZT[((v >> y) & 1) + 1]
        return
    elseif x == 2 then
        r = v & (0xFF ~ (1 << y))
    else
        r = v | (1 << y)
    end
    if z == 6 then
        wrm(getHL(), r)
    else
        rg[z + 1] = r
    end
end

## ── The main page ────────────────────────────────────────────────────────────────────────────────────────────────────────────

func jumpRelative()
    var e = fetch8()
    if e >= 0x80 then
        jumpedBack = e
        e -= 0x100
    end
    cpuT += 4
    regPC = (regPC + e) & 0xFFFF
end

## HALT. With a request pending and the switch off it does not halt and the next byte is read twice (the bug). Right after an EI the switch is as good as on: the
## interrupt is taken at once, and the program counter steps back so that it returns to the HALT.
func doHalt()
    unusual = true
    if (regIF & regIE & 0x1F) == 0 then
        haltedFlag = true
    elseif eiApply == 1 then
        regPC = (regPC - 1) & 0xFFFF
    elseif ime == 0 then
        haltBug = true
    else
        haltedFlag = true
    end
end

func lockUp()
    crashed = true
    unusual = true
end

func execMain(op)
    var x = op >> 6
    var y = (op >> 3) & 7
    var z = op & 7
    if x == 1 then
        if op == 0x76 then
            doHalt()
        elseif y == 6 then
            wrm(getHL(), rg[z + 1])
        elseif z == 6 then
            rg[y + 1] = rdm(getHL())
        else
            rg[y + 1] = rg[z + 1]
        end
        return
    end
    if x == 2 then
        if z == 6 then
            alu(y, rdm(getHL()))
        else
            alu(y, rg[z + 1])
        end
        return
    end
    if x == 0 then
        switch z
        case 0
            switch y
            case 0, 2
                return
            case 1
                var a = fetch16()
                wrm(a, regSP & 0xFF)
                wrm((a + 1) & 0xFFFF, regSP >> 8)
            case 3
                jumpRelative()
            else
                if condition(y - 4) then
                    jumpRelative()
                else
                    fetch8()
                end
            end
        case 1
            if (y & 1) == 0 then
                setRR(y >> 1, fetch16())
            else
                cpuT += 4
                addHL(getRR(y >> 1))
            end
        case 2
            var a = 0
            switch y >> 1
            case 0
                a = (rg[1] << 8) | rg[2]
            case 1
                a = (rg[3] << 8) | rg[4]
            else
                a = getHL()
                if y < 6 then
                    setHL((a + 1) & 0xFFFF)
                else
                    setHL((a - 1) & 0xFFFF)
                end
            end
            if (y & 1) == 0 then
                wrm(a, rg[8])
            else
                rg[8] = rdm(a)
            end
        case 3
            cpuT += 4
            var v = getRR(y >> 1)
            if (y & 1) == 0 then
                setRR(y >> 1, (v + 1) & 0xFFFF)
            else
                setRR(y >> 1, (v - 1) & 0xFFFF)
            end
        case 4
            if y == 6 then
                var a = getHL()
                wrm(a, inc8(rdm(a)))
            else
                rg[y + 1] = inc8(rg[y + 1])
            end
        case 5
            if y == 6 then
                var a = getHL()
                wrm(a, dec8(rdm(a)))
            else
                rg[y + 1] = dec8(rg[y + 1])
            end
        case 6
            var v = fetch8()
            if y == 6 then
                wrm(getHL(), v)
            else
                rg[y + 1] = v
            end
        else
            if y < 4 then
                rg[8] = rotateShift(y, rg[8])
                rg[7] = rg[7] & FC
            else
                switch y
                case 4
                    daa()
                case 5
                    rg[8] = rg[8] ~ 0xFF
                    rg[7] = rg[7] | FN | FH
                case 6
                    rg[7] = (rg[7] & FZ) | FC
                else
                    rg[7] = (rg[7] & FZ) | ((rg[7] & FC) ~ FC)
                end
            end
        end
        return
    end
    switch z
    case 0
        switch y
        case 4
            wrm(0xFF00 | fetch8(), rg[8])
        case 5
            var e = fetch8()
            cpuT += 8
            regSP = spPlus(e)
        case 6
            rg[8] = rdm(0xFF00 | fetch8())
        case 7
            var e = fetch8()
            cpuT += 4
            setHL(spPlus(e))
        else
            cpuT += 4
            if condition(y) then
                regPC = pop16()
                cpuT += 4
            end
        end
    case 1
        if (y & 1) == 0 then
            var v = pop16()
            switch y >> 1
            case 0
                rg[1] = v >> 8
                rg[2] = v & 0xFF
            case 1
                rg[3] = v >> 8
                rg[4] = v & 0xFF
            case 2
                setHL(v)
            else
                rg[8] = v >> 8
                rg[7] = v & 0xF0
            end
        else
            switch y >> 1
            case 0
                regPC = pop16()
                cpuT += 4
            case 1
                regPC = pop16()
                cpuT += 4
                ime = 1
            case 2
                regPC = getHL()
            else
                cpuT += 4
                regSP = getHL()
            end
        end
    case 2
        switch y
        case 4
            wrm(0xFF00 | rg[2], rg[8])
        case 5
            wrm(fetch16(), rg[8])
        case 6
            rg[8] = rdm(0xFF00 | rg[2])
        case 7
            rg[8] = rdm(fetch16())
        else
            var a = fetch16()
            if condition(y) then
                cpuT += 4
                if a < regPC and a > regPC - 32 then
                    jumpedBack = 1
                end
                regPC = a
            end
        end
    case 3
        switch y
        case 0
            var a = fetch16()
            cpuT += 4
            if a < regPC and a > regPC - 32 then
                jumpedBack = 1
            end
            regPC = a
        case 1
            execCB(fetch8())
        case 6
            ime = 0
            eiApply = 0
        case 7
            eiDelay = 1
            unusual = true
        else
            lockUp()
        end
    case 4
        if y < 4 then
            var a = fetch16()
            if condition(y) then
                cpuT += 4
                push16(regPC)
                regPC = a
            end
        else
            lockUp()
        end
    case 5
        if y == 1 then
            var a = fetch16()
            cpuT += 4
            push16(regPC)
            regPC = a
        elseif (y & 1) == 0 then
            cpuT += 4
            switch y >> 1
            case 0
                push16((rg[1] << 8) | rg[2])
            case 1
                push16((rg[3] << 8) | rg[4])
            case 2
                push16(getHL())
            else
                push16((rg[8] << 8) | rg[7])
            end
        else
            lockUp()
        end
    case 6
        alu(y, fetch8())
    else
        cpuT += 4
        push16(regPC)
        regPC = y << 3
    end
end

## ── Interrupts and the step ──────────────────────────────────────────────────────────────────────────────────────────────────

## Five machine cycles: two of waiting, the two bytes of the return address, and the jump. The vector is chosen after the high byte is pushed, so a write to IE
## made by that very push changes which interrupt is taken (or none: the jump then goes to 0000).
func takeInterrupt()
    ime = 0
    cpuT += 8
    regSP = (regSP - 1) & 0xFFFF
    wrm(regSP, regPC >> 8)
    var pending = regIF & regIE & 0x1F
    regSP = (regSP - 1) & 0xFFFF
    wrm(regSP, regPC & 0xFF)
    cpuT += 4
    regPC = 0
    for bit = 0, 4 do
        if (pending & (1 << bit)) <> 0 then
            regIF = regIF & (0xFF ~ (1 << bit))
            regPC = 0x40 + (bit << 3)
            break
        end
    end
end

## Runs one instruction (or the interrupt that comes before it) and returns the T-states it took. A halted processor takes 4.
func step()
    if unusual or (regIF & regIE & 0x1F) <> 0 then
        var t = unusualStep()
        unusual = eiDelay == 1 or haltedFlag or haltBug or crashed
        return t
    end
    cpuT = 4
    var pc = regPC
    regPC = (pc + 1) & 0xFFFF
    execMain(read8(pc))
    return cpuT
end

func unusualStep()
    cpuT = 0
    eiApply = eiDelay
    eiDelay = 0
    if crashed then
        return 4
    end
    if (regIF & regIE & 0x1F) <> 0 then
        haltedFlag = false
        if ime == 1 then
            takeInterrupt()
            return cpuT
        end
    elseif haltedFlag then
        return 4
    end
    cpuT += 4
    var op = read8(regPC)
    if haltBug then
        haltBug = false
    else
        regPC = (regPC + 1) & 0xFFFF
    end
    execMain(op)
    if eiApply == 1 then
        ime = 1
    end
    return cpuT
end
