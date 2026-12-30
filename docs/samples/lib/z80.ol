## The Zilog Z80, one instruction at a time, with the number of T-states each takes: every documented opcode, the prefixes CB, DD, ED and FD,
## and the undocumented ones (the halves of IX and IY, SLL, the copies a DDCB instruction leaves in a register, the duplicate ED opcodes, IN F,(C)). The
## flags X and Y (bits 3 and 5) are modelled, with the MEMPTR register that BIT n,(HL) needs, and with the Q register that SCF and CCF read.
##
## Conventions. A byte is an integer 0..255 and a word 0..65535, kept so by masking. A number is not a condition in Ollin: a flag test is a comparison with
## 0, never the bare value. The registers B C D E H L F A are one array, in the order of their 3-bit codes (F stands where the code 6 of the
## opcodes, "(HL)", would be: that code never indexes the array), so an opcode is decoded to a register by `rg[code + 1]`. IX and IY are `xy[1]`
## and `xy[2]`, which a DD or an FD prefix selects by `cpuPfx`. The flags are the byte F, built from the tables SZ53 and SZ53P.
##
## The bus is the machine's, and its file comes first: the core uses `mem` (the 64 KB, from which an opcode is fetched at `a & addrMask`), `read8`, `write8`, `read16`
## and the two port functions `ioIn` and `ioOut` (each a variable that holds a function, or nil). So does the file of the durations: z80_times.ol has those of the
## processor alone, and a machine that slows it down (the CPC) has its own, with the same names. They are constants, which the compiler puts where they are used: they cost nothing.
##
## What is not modelled: the contention of the memory (the ZX81 has none), the exact moment inside an instruction at which a read or a write
## happens (the machine sees the whole instruction at once), and the interrupt mode 0 with anything but RST 38 on the bus.


import "keep.ol"

const FS = 0x80
const FZ = 0x40
const FY = 0x20
const FH = 0x10
const FX = 0x08
const FP = 0x04
const FN = 0x02
const FC = 0x01

global rg = [0].repeat(8)       ## B C D E H L F A
global rg2 = [0].repeat(8)      ## the same, shadow set
global xy = [0, 0]              ## IX, IY
global regSP = 0xFFFF
global regPC = 0
global regI = 0
global regR = 0
global regWZ = 0                ## MEMPTR
global regQ = 0                 ## the flags if the last instruction changed them, else 0 (read by SCF and CCF)
global iff1 = 0
global iff2 = 0
global imMode = 0
global haltedFlag = false
global eiDelay = 0              ## 1 right after an EI: the next instruction runs before an interrupt is taken
global irqLine = false          ## the lines the outside world raises: INT is a level, NMI an edge taken once
global nmiPending = false
global cpuPfx = 0               ## 0 none, 1 DD (IX), 2 FD (IY): the prefix of the instruction being run
global idxAddr = 0              ## the address (IX+d) of the instruction being run, once its displacement is read
global fetchHook = nil          ## function(address, opcode): called for an opcode fetched from the upper half of the address space (the ZX81's video)

## The flags of a byte: sign, zero and the bits 3 and 5 copied; and the same with the parity in bit 2.
global SZ53 = [0].repeat(256)
global SZ53P = [0].repeat(256)
global PARITY = [0].repeat(256)

for v = 0, 255 do
    var bits = 0
    for b = 0, 7 do
        bits += (v >> b) & 1
    end
    var f = (v & (FS | FY | FX))
    if v == 0 then
        f = f | FZ
    end
    PARITY[v + 1] = if (bits & 1) == 0 then FP else 0
    SZ53[v + 1] = f
    SZ53P[v + 1] = f | PARITY[v + 1]
end

## ── Registers ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────

## The processor as it is: its registers, its interrupt flip-flops and the lines it is waiting on.
func cpuState()
    return {rg: rg.copy(), rg2: rg2.copy(), xy: xy.copy(), sp: regSP, pc: regPC, i: regI, r: regR, wz: regWZ, q: regQ, iff1: iff1, iff2: iff2, im: imMode, halted: haltedFlag,
            eiDelay: eiDelay, irq: irqLine, nmi: nmiPending, prefix: cpuPfx}
end

## Whether `s` is what `cpuState` gives, as far as a program can tell.
func cpuStateValid(s)
    return isShaped(s, ["halted", "irq", "nmi"], {sp: [0, 0xFFFF], pc: [0, 0xFFFF], i: [0, 255], r: [0, 255], wz: [0, 0xFFFF], q: [0, 255], iff1: [0, 1], iff2: [0, 1],
        im: [0, 2], eiDelay: [0, 1], prefix: [0, 2]}, {}) and isBytes(s.rg, 8) and isBytes(s.rg2, 8) and isWholes(s.xy, 2, 0, 0xFFFF)
end

## Puts the processor back as `cpuState` gave it (valid: `cpuStateValid`).
func cpuRestore(s)
    rg.overwrite(1, s.rg)
    rg2.overwrite(1, s.rg2)
    xy[1] = s.xy[1]
    xy[2] = s.xy[2]
    regSP = s.sp
    regPC = s.pc
    regI = s.i
    regR = s.r
    regWZ = s.wz
    regQ = s.q
    iff1 = s.iff1
    iff2 = s.iff2
    imMode = s.im
    haltedFlag = s.halted
    eiDelay = s.eiDelay
    irqLine = s.irq
    nmiPending = s.nmi
    cpuPfx = s.prefix
end

func cpuReset()
    for i = 1, 8 do
        rg[i] = 0
        rg2[i] = 0
    end
    rg[8] = 0xFF
    rg[7] = 0xFF
    xy[1] = 0
    xy[2] = 0
    regSP = 0xFFFF
    regPC = 0
    regI = 0
    regR = 0
    regWZ = 0
    regQ = 0
    iff1 = 0
    iff2 = 0
    imMode = 0
    haltedFlag = false
    eiDelay = 0
    irqLine = false
    nmiPending = false
    cpuPfx = 0
end

func getBC()
    return (rg[1] << 8) | rg[2]
end

func getDE()
    return (rg[3] << 8) | rg[4]
end

func getHL()
    return (rg[5] << 8) | rg[6]
end

func setBC(v)
    rg[1] = v >> 8
    rg[2] = v & 0xFF
end

func setDE(v)
    rg[3] = v >> 8
    rg[4] = v & 0xFF
end

func setHL(v)
    rg[5] = v >> 8
    rg[6] = v & 0xFF
end

## HL, or IX or IY under a prefix: what the instructions that name HL mean.
func getHLx()
    if cpuPfx == 0 then
        return (rg[5] << 8) | rg[6]
    end
    return xy[cpuPfx]
end

func setHLx(v)
    if cpuPfx == 0 then
        rg[5] = v >> 8
        rg[6] = v & 0xFF
    else
        xy[cpuPfx] = v
    end
end

## The register pair `p` (0 BC, 1 DE, 2 HL or IX or IY, 3 SP).
func getRP(p)
    switch p
    case 0
        return (rg[1] << 8) | rg[2]
    case 1
        return (rg[3] << 8) | rg[4]
    case 2
        return getHLx()
    end
    return regSP
end

func setRP(p, v)
    switch p
    case 0
        rg[1] = v >> 8
        rg[2] = v & 0xFF
    case 1
        rg[3] = v >> 8
        rg[4] = v & 0xFF
    case 2
        setHLx(v)
    else
        regSP = v
    end
end

## The pair of PUSH and POP: 0 BC, 1 DE, 2 HL (or IX, IY), 3 AF.
func getRP2(p)
    if p == 3 then
        return (rg[8] << 8) | rg[7]
    end
    return getRP(p)
end

func setRP2(p, v)
    if p == 3 then
        rg[8] = v >> 8
        rg[7] = v & 0xFF
    else
        setRP(p, v)
    end
end

## ── Memory and the instruction stream ─────────────────────────────────────────────────────────────────────────────────────────

func write16(a, v)
    write8(a, v & 0xFF)
    write8((a + 1) & 0xFFFF, v >> 8)
end

func push16(v)
    regSP = (regSP - 1) & 0xFFFF
    write8(regSP, v >> 8)
    regSP = (regSP - 1) & 0xFFFF
    write8(regSP, v & 0xFF)
end

func pop16()
    var lo = read8(regSP)
    regSP = (regSP + 1) & 0xFFFF
    var hi = read8(regSP)
    regSP = (regSP + 1) & 0xFFFF
    return lo | (hi << 8)
end

## The next opcode (a refresh cycle: R counts it). One fetched from the upper half of the address space is the video chip's business.
func fetchOp()
    var a = regPC
    var op = mem[(a & addrMask) + 1]
    regPC = (a + 1) & 0xFFFF
    regR = (regR & 0x80) | ((regR + 1) & 0x7F)
    if (a & 0x8000) <> 0 and fetchHook <> nil then
        op = fetchHook(a, op)
    end
    return op
end

func fetch8()
    var v = mem[(regPC & addrMask) + 1]
    regPC = (regPC + 1) & 0xFFFF
    return v
end

func fetch16()
    var lo = mem[(regPC & addrMask) + 1]
    var hi = mem[((regPC + 1) & addrMask) + 1]
    regPC = (regPC + 2) & 0xFFFF
    return lo | (hi << 8)
end

func fetchS8()
    var v = mem[(regPC & addrMask) + 1]
    regPC = (regPC + 1) & 0xFFFF
    if v >= 0x80 then
        v -= 0x100
    end
    return v
end

## The address of the operand "(HL)": HL, or IX+d under a prefix (the displacement has been read, see `readDisplacement`).
func memAddr()
    if cpuPfx == 0 then
        return (rg[5] << 8) | rg[6]
    end
    return idxAddr
end

func readDisplacement()
    var d = fetchS8()
    idxAddr = (xy[cpuPfx] + d) & 0xFFFF
    regWZ = idxAddr
end

## An 8-bit operand by its code: a register (the halves of IX and IY under a prefix), or memory for 6.
func rdReg(r)
    if r == 6 then
        return read8(memAddr())
    end
    if cpuPfx <> 0 and (r == 4 or r == 5) then
        if r == 4 then
            return xy[cpuPfx] >> 8
        end
        return xy[cpuPfx] & 0xFF
    end
    return rg[r + 1]
end

func wrReg(r, v)
    if r == 6 then
        write8(memAddr(), v)
        return
    end
    if cpuPfx <> 0 and (r == 4 or r == 5) then
        if r == 4 then
            xy[cpuPfx] = (xy[cpuPfx] & 0xFF) | (v << 8)
        else
            xy[cpuPfx] = (xy[cpuPfx] & 0xFF00) | v
        end
        return
    end
    rg[r + 1] = v
end

## ── Arithmetic and logic ─────────────────────────────────────────────────────────────────────────────────────────────────────

## The operation `y` (ADD ADC SUB SBC AND XOR OR CP) of A with `v`.
func alu(y, v)
    var a = rg[8]
    var r = 0
    var res = 0
    var f = 0
    switch y
    case 0
        r = a + v
        res = r & 0xFF
        f = SZ53[res + 1] | ((a ~ v ~ res) & FH) | ((((a ~ v ~ 0x80) & (a ~ res)) & 0x80) >> 5) | (r >> 8)
        rg[8] = res
    case 1
        r = a + v + (rg[7] & FC)
        res = r & 0xFF
        f = SZ53[res + 1] | ((a ~ v ~ res) & FH) | ((((a ~ v ~ 0x80) & (a ~ res)) & 0x80) >> 5) | (r >> 8)
        rg[8] = res
    case 2
        r = a - v
        res = r & 0xFF
        f = SZ53[res + 1] | ((a ~ v ~ res) & FH) | ((((a ~ v) & (a ~ res)) & 0x80) >> 5) | FN
        if r < 0 then
            f = f | FC
        end
        rg[8] = res
    case 3
        r = a - v - (rg[7] & FC)
        res = r & 0xFF
        f = SZ53[res + 1] | ((a ~ v ~ res) & FH) | ((((a ~ v) & (a ~ res)) & 0x80) >> 5) | FN
        if r < 0 then
            f = f | FC
        end
        rg[8] = res
    case 4
        res = a & v
        f = SZ53P[res + 1] | FH
        rg[8] = res
    case 5
        res = a ~ v
        f = SZ53P[res + 1]
        rg[8] = res
    case 6
        res = a | v
        f = SZ53P[res + 1]
        rg[8] = res
    else
        r = a - v
        res = r & 0xFF
        f = (SZ53[res + 1] & (FS | FZ)) | (v & (FY | FX)) | ((a ~ v ~ res) & FH) | ((((a ~ v) & (a ~ res)) & 0x80) >> 5) | FN
        if r < 0 then
            f = f | FC
        end
    end
    rg[7] = f
end

func inc8(v)
    var res = (v + 1) & 0xFF
    var f = (rg[7] & FC) | SZ53[res + 1]
    if (v & 0x0F) == 0x0F then
        f = f | FH
    end
    if v == 0x7F then
        f = f | FP
    end
    rg[7] = f
    return res
end

func dec8(v)
    var res = (v - 1) & 0xFF
    var f = (rg[7] & FC) | SZ53[res + 1] | FN
    if (v & 0x0F) == 0 then
        f = f | FH
    end
    if v == 0x80 then
        f = f | FP
    end
    rg[7] = f
    return res
end

## ADD HL,rr (also ADD IX,rr and ADD IY,rr): S, Z and P/V stay, the bits 3 and 5 come from the high byte of the result.
func add16(hl, v)
    var r = hl + v
    var f = (rg[7] & (FS | FZ | FP)) | ((r >> 8) & (FY | FX))
    if ((hl & 0xFFF) + (v & 0xFFF)) > 0xFFF then
        f = f | FH
    end
    if r > 0xFFFF then
        f = f | FC
    end
    rg[7] = f
    regWZ = (hl + 1) & 0xFFFF
    return r & 0xFFFF
end

func adc16(hl, v)
    var c = rg[7] & FC
    var r = hl + v + c
    var res = r & 0xFFFF
    var f = (res >> 8) & (FS | FY | FX)
    if res == 0 then
        f = f | FZ
    end
    if ((hl & 0xFFF) + (v & 0xFFF) + c) > 0xFFF then
        f = f | FH
    end
    if (((hl ~ v ~ 0x8000) & (hl ~ res)) & 0x8000) <> 0 then
        f = f | FP
    end
    if r > 0xFFFF then
        f = f | FC
    end
    rg[7] = f
    regWZ = (hl + 1) & 0xFFFF
    return res
end

func sbc16(hl, v)
    var c = rg[7] & FC
    var r = hl - v - c
    var res = r & 0xFFFF
    var f = ((res >> 8) & (FS | FY | FX)) | FN
    if res == 0 then
        f = f | FZ
    end
    if ((hl & 0xFFF) - (v & 0xFFF) - c) < 0 then
        f = f | FH
    end
    if (((hl ~ v) & (hl ~ res)) & 0x8000) <> 0 then
        f = f | FP
    end
    if r < 0 then
        f = f | FC
    end
    rg[7] = f
    regWZ = (hl + 1) & 0xFFFF
    return res
end

## The rotates and shifts of the CB page, by the operation code `y` (RLC RRC RL RR SLA SRA SLL SRL): the result, and the flags.
func rotateShift(y, v)
    var res = 0
    var c = 0
    switch y
    case 0
        res = ((v << 1) | (v >> 7)) & 0xFF
        c = v >> 7
    case 1
        res = ((v >> 1) | (v << 7)) & 0xFF
        c = v & 1
    case 2
        res = ((v << 1) | (rg[7] & FC)) & 0xFF
        c = v >> 7
    case 3
        res = (v >> 1) | ((rg[7] & FC) << 7)
        c = v & 1
    case 4
        res = (v << 1) & 0xFF
        c = v >> 7
    case 5
        res = (v >> 1) | (v & 0x80)
        c = v & 1
    case 6
        res = ((v << 1) | 1) & 0xFF
        c = v >> 7
    else
        res = v >> 1
        c = v & 1
    end
    rg[7] = SZ53P[res + 1] | c
    return res
end

func daa()
    var a = rg[8]
    var f = rg[7]
    var diff = 0
    var carry = f & FC
    if (f & FH) <> 0 or (a & 0x0F) > 9 then
        diff = 6
    end
    if carry <> 0 or a > 0x99 then
        diff = diff | 0x60
        carry = FC
    end
    var half = 0
    var res = 0
    if (f & FN) == 0 then
        res = (a + diff) & 0xFF
        if (a & 0x0F) > 9 then
            half = FH
        end
    else
        res = (a - diff) & 0xFF
        if (f & FH) <> 0 and (a & 0x0F) < 6 then
            half = FH
        end
    end
    rg[8] = res
    rg[7] = SZ53P[res + 1] | (f & FN) | carry | half
end

## The condition `cc` (NZ Z NC C PO PE P M) against the flags.
func condition(cc)
    var f = rg[7]
    switch cc
    case 0
        return (f & FZ) == 0
    case 1
        return (f & FZ) <> 0
    case 2
        return (f & FC) == 0
    case 3
        return (f & FC) <> 0
    case 4
        return (f & FP) == 0
    case 5
        return (f & FP) <> 0
    case 6
        return (f & FS) == 0
    end
    return (f & FS) <> 0
end

## Which instructions write the flags, for Q (SCF and CCF read it): the main page, the CB page by its first two bits, and the ED page.
global FLAGS_MAIN = [false].repeat(256)
global FLAGS_ED = [false].repeat(256)
for op = 0, 255 do
    var x = op >> 6
    var y = (op >> 3) & 7
    var z = op & 7
    FLAGS_MAIN[op + 1] = x == 2 or (x == 3 and z == 6) or (x == 0 and (z == 4 or z == 5 or z == 7 or (z == 1 and (y & 1) == 1)))
    var ed = false
    if x == 1 then
        ed = z == 0 or z == 2 or z == 4 or op == 0x57 or op == 0x5F or op == 0x67 or op == 0x6F
    elseif x == 2 then
        ed = y >= 4 and z <= 3
    end
    FLAGS_ED[op + 1] = ed
end

## ── Interrupts ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## Takes the non-maskable interrupt: 11 T-states, a call of 0066.
func takeNmi()
    nmiPending = false
    haltedFlag = false
    regR = (regR & 0x80) | ((regR + 1) & 0x7F)
    iff2 = iff1
    iff1 = 0
    push16(regPC)
    regPC = 0x66
    regWZ = 0x66
    return T_PUSH
end

global irqAck = nil             ## function(): the processor has just taken a maskable interrupt, for the machine whose line falls then

## Takes the maskable interrupt, in the mode the program chose: a restart to 0038 (modes 0 and 1) or the vector in the table of I (mode 2).
func takeIrq()
    irqAck?()
    haltedFlag = false
    regR = (regR & 0x80) | ((regR + 1) & 0x7F)
    iff1 = 0
    iff2 = 0
    push16(regPC)
    if imMode == 2 then
        regPC = read16((regI << 8) | 0xFF)
        regWZ = regPC
        return T_IRQ2
    end
    regPC = 0x38
    regWZ = 0x38
    return T_IRQ
end

## ── The instructions ─────────────────────────────────────────────────────────────────────────────────────────────────────────

## The CB page: rotates, shifts, BIT, RES and SET, on a register or on (HL); under a prefix the operand is (IX+d) and the displacement came first.
func execCB(op)
    var x = op >> 6
    var y = (op >> 3) & 7
    var z = op & 7
    var t = 8
    if cpuPfx <> 0 then
        var addr = idxAddr
        var v = read8(addr)
        if x == 1 then
            var f = (rg[7] & FC) | (SZ53[(v & (1 << y)) + 1] & (FS | FZ)) | FH | ((addr >> 8) & (FY | FX))
            if (v & (1 << y)) == 0 then
                f = f | FP
            end
            rg[7] = f
            return T20
        end
        var r = 0
        if x == 0 then
            r = rotateShift(y, v)
        elseif x == 2 then
            r = v & ~(1 << y) & 0xFF
        else
            r = v | (1 << y)
        end
        write8(addr, r)
        if z <> 6 then
            rg[z + 1] = r
        end
        return T_CB_IX
    end
    if z == 6 then
        t = T15
    end
    var v = 0
    if z == 6 then
        v = read8((rg[5] << 8) | rg[6])
    else
        v = rg[z + 1]
    end
    if x == 1 then
        var f = (rg[7] & FC) | FH
        if z == 6 then
            f = f | ((regWZ >> 8) & (FY | FX))
            t = 12
        else
            f = f | (v & (FY | FX))
        end
        if (v & (1 << y)) == 0 then
            f = f | FP | FZ
        else
            f = f | (v & (1 << y) & FS)
        end
        rg[7] = f
        return t
    end
    var r = 0
    if x == 0 then
        r = rotateShift(y, v)
    elseif x == 2 then
        r = v & ~(1 << y) & 0xFF
    else
        r = v | (1 << y)
    end
    if z == 6 then
        write8((rg[5] << 8) | rg[6], r)
    else
        rg[z + 1] = r
    end
    return t
end

## The block instructions of the ED page: `y` 4 to 7 (increment, decrement, increment and repeat, decrement and repeat) for `z` 0 to 3
## (LD, CP, IN, OUT).
func execBlock(y, z)
    var dec = (y & 1) == 1
    var repeat = y >= 6
    var hl = getHL()
    var bc = 0
    var t = T_BLOCK
    switch z
    case 0
        var v = read8(hl)
        var de = getDE()
        write8(de, v)
        bc = (getBC() - 1) & 0xFFFF
        setBC(bc)
        if dec then
            setHL((hl - 1) & 0xFFFF)
            setDE((de - 1) & 0xFFFF)
        else
            setHL((hl + 1) & 0xFFFF)
            setDE((de + 1) & 0xFFFF)
        end
        var n = (v + rg[8]) & 0xFF
        var f = (rg[7] & (FS | FZ | FC)) | (n & FX) | ((n << 4) & FY)
        if bc <> 0 then
            f = f | FP
        end
        rg[7] = f
        if repeat and bc <> 0 then
            regPC = (regPC - 2) & 0xFFFF
            regWZ = (regPC + 1) & 0xFFFF
            rg[7] = (f & ~(FY | FX)) | ((regPC >> 8) & (FY | FX))
            t = T21
        end
    case 1
        t = T16
        var v = read8(hl)
        var r = rg[8] - v
        var res = r & 0xFF
        var h = (rg[8] ~ v ~ res) & FH
        bc = (getBC() - 1) & 0xFFFF
        setBC(bc)
        if dec then
            setHL((hl - 1) & 0xFFFF)
            regWZ = (regWZ - 1) & 0xFFFF
        else
            setHL((hl + 1) & 0xFFFF)
            regWZ = (regWZ + 1) & 0xFFFF
        end
        var n = res
        if h <> 0 then
            n = (n - 1) & 0xFF
        end
        var f = (rg[7] & FC) | (SZ53[res + 1] & (FS | FZ)) | h | FN | (n & FX) | ((n << 4) & FY)
        if bc <> 0 then
            f = f | FP
        end
        rg[7] = f
        if repeat and bc <> 0 and res <> 0 then
            regPC = (regPC - 2) & 0xFFFF
            regWZ = (regPC + 1) & 0xFFFF
            rg[7] = (f & ~(FY | FX)) | ((regPC >> 8) & (FY | FX))
            t = T21
        end
    case 2
        var port = getBC()
        var v = 0
        if ioIn <> nil then
            v = ioIn(port)
        end
        if dec then
            regWZ = (port - 1) & 0xFFFF
        else
            regWZ = (port + 1) & 0xFFFF
        end
        rg[1] = (rg[1] - 1) & 0xFF
        write8(hl, v)
        if dec then
            setHL((hl - 1) & 0xFFFF)
        else
            setHL((hl + 1) & 0xFFFF)
        end
        var k = 0
        if dec then
            k = v + ((rg[2] - 1) & 0xFF)
        else
            k = v + ((rg[2] + 1) & 0xFF)
        end
        var f = SZ53[rg[1] + 1]
        if (v & 0x80) <> 0 then
            f = f | FN
        end
        if k > 255 then
            f = f | FH | FC
        end
        f = (f & ~FP) | PARITY[((k & 7) ~ rg[1]) + 1]
        rg[7] = f
        if repeat and rg[1] <> 0 then
            regPC = (regPC - 2) & 0xFFFF
            regWZ = (regPC + 1) & 0xFFFF
            rg[7] = blockRepeatFlags(f, v, k)
            t = T21
        end
    else
        var v = read8(hl)
        rg[1] = (rg[1] - 1) & 0xFF
        var port = getBC()
        if dec then
            regWZ = (port - 1) & 0xFFFF
            setHL((hl - 1) & 0xFFFF)
        else
            regWZ = (port + 1) & 0xFFFF
            setHL((hl + 1) & 0xFFFF)
        end
        if ioOut <> nil then
            ioOut(port, v)
        end
        var k = v + rg[6]
        var f = SZ53[rg[1] + 1]
        if (v & 0x80) <> 0 then
            f = f | FN
        end
        if k > 255 then
            f = f | FH | FC
        end
        f = (f & ~FP) | PARITY[((k & 7) ~ rg[1]) + 1]
        rg[7] = f
        if repeat and rg[1] <> 0 then
            regPC = (regPC - 2) & 0xFFFF
            regWZ = (regPC + 1) & 0xFFFF
            rg[7] = blockRepeatFlags(f, v, k)
            t = T21
        end
    end
    return t
end

## The flags of INIR, INDR, OTIR and OTDR when they go round again, which is what the real chip does and the documents do not say: the bits 3
## and 5 come from the high byte of the address the instruction runs from, and the parity and the half-carry are changed by the bit 7 of the
## byte transferred and by the carry.
func blockRepeatFlags(f, v, k)
    var res = (f & ~(FY | FX)) | ((regPC >> 8) & (FY | FX))
    var b = rg[1]
    var p = res & FP
    if (res & FC) <> 0 then
        var h = 0
        if (v & 0x80) <> 0 then
            p = p ~ PARITY[((b - 1) & 7) + 1] ~ FP
            if (b & 0x0F) == 0 then
                h = FH
            end
        else
            p = p ~ PARITY[((b + 1) & 7) + 1] ~ FP
            if (b & 0x0F) == 0x0F then
                h = FH
            end
        end
        return (res & ~(FP | FH)) | p | h
    end
    p = p ~ PARITY[(b & 7) + 1] ~ FP
    return (res & ~FP) | p
end

## The ED page.
func execED(op)
    var x = op >> 6
    var y = (op >> 3) & 7
    var z = op & 7
    var p = y >> 1
    var q = y & 1
    if x == 2 then
        if y >= 4 and z <= 3 then
            return execBlock(y, z)
        end
        return 8
    end
    if x <> 1 then
        return 8
    end
    switch z
    case 0
        var port = getBC()
        var v = 0
        if ioIn <> nil then
            v = ioIn(port)
        end
        regWZ = (port + 1) & 0xFFFF
        rg[7] = (rg[7] & FC) | SZ53P[v + 1]
        if y <> 6 then
            rg[y + 1] = v
        end
        return T_IO_C
    case 1
        var port = getBC()
        var v = 0
        if y <> 6 then
            v = rg[y + 1]
        end
        regWZ = (port + 1) & 0xFFFF
        if ioOut <> nil then
            ioOut(port, v)
        end
        return T_IO_C
    case 2
        var hl = getHL()
        var v = getRP(p)
        if q == 0 then
            setHL(sbc16(hl, v))
        else
            setHL(adc16(hl, v))
        end
        return T15
    case 3
        var addr = fetch16()
        regWZ = (addr + 1) & 0xFFFF
        if q == 0 then
            write16(addr, getRP(p))
        else
            setRP(p, read16(addr))
        end
        return T20
    case 4
        var a = rg[8]
        rg[8] = 0
        alu(2, a)
        return 8
    case 5
        iff1 = iff2
        regPC = pop16()
        regWZ = regPC
        return T14
    case 6
        imMode = [0, 0, 1, 2, 0, 0, 1, 2][y + 1]
        return 8
    end
    switch y
    case 0
        regI = rg[8]
        return T9
    case 1
        regR = rg[8]
        return T9
    case 2
        var v = regI
        rg[8] = v
        var f = (rg[7] & FC) | SZ53[v + 1]
        if iff2 == 1 then
            f = f | FP
        end
        rg[7] = f
        return T9
    case 3
        var v = regR
        rg[8] = v
        var f = (rg[7] & FC) | SZ53[v + 1]
        if iff2 == 1 then
            f = f | FP
        end
        rg[7] = f
        return T9
    case 4
        var hl = getHL()
        var m = read8(hl)
        var a = rg[8]
        var na = (a & 0xF0) | (m & 0x0F)
        write8(hl, ((m >> 4) | ((a & 0x0F) << 4)) & 0xFF)
        rg[8] = na
        rg[7] = (rg[7] & FC) | SZ53P[na + 1]
        regWZ = (hl + 1) & 0xFFFF
        return T18
    case 5
        var hl = getHL()
        var m = read8(hl)
        var a = rg[8]
        var na = (a & 0xF0) | (m >> 4)
        write8(hl, ((m << 4) | (a & 0x0F)) & 0xFF)
        rg[8] = na
        rg[7] = (rg[7] & FC) | SZ53P[na + 1]
        regWZ = (hl + 1) & 0xFFFF
        return T18
    end
    return 8
end

## The main page, once the prefixes DD and FD are taken off (`cpuPfx` says which). Returns the T-states.
func execMain(op)
    var x = op >> 6
    var y = (op >> 3) & 7
    var z = op & 7
    var t = 4
    if x == 1 then
        if op == 0x76 then
            haltedFlag = true
            return 4
        end
        if y == 6 or z == 6 then
            if cpuPfx <> 0 then
                readDisplacement()
                t = T15
            else
                t = T7
            end
            if y == 6 then
                write8(memAddr(), rg[z + 1])
            else
                rg[y + 1] = read8(memAddr())
            end
            return t
        end
        if cpuPfx <> 0 then
            wrReg(y, rdReg(z))
            return 4
        end
        rg[y + 1] = rg[z + 1]
        return 4
    end
    if x == 2 then
        if z == 6 then
            if cpuPfx <> 0 then
                readDisplacement()
                t = T15
            else
                t = T7
            end
            alu(y, read8(memAddr()))
            return t
        end
        alu(y, rdReg(z))
        return 4
    end
    if x == 0 then
        switch z
        case 0
            switch y
            case 0
                return 4
            case 1
                var a = rg[8]
                var f = rg[7]
                rg[8] = rg2[8]
                rg[7] = rg2[7]
                rg2[8] = a
                rg2[7] = f
                return 4
            case 2
                var d = fetchS8()
                rg[1] = (rg[1] - 1) & 0xFF
                if rg[1] <> 0 then
                    regPC = (regPC + d) & 0xFFFF
                    regWZ = regPC
                    return T13
                end
                return T_DJNZ_END
            case 3
                var d = fetchS8()
                regPC = (regPC + d) & 0xFFFF
                regWZ = regPC
                return 12
            end
            var d = fetchS8()
            if condition(y - 4) then
                regPC = (regPC + d) & 0xFFFF
                regWZ = regPC
                return 12
            end
            return T7
        case 1
            var p = y >> 1
            if (y & 1) == 0 then
                setRP(p, fetch16())
                return T10
            end
            setHLx(add16(getHLx(), getRP(p)))
            return T11
        case 2
            switch y
            case 0
                var bc = getBC()
                write8(bc, rg[8])
                regWZ = ((bc + 1) & 0xFF) | (rg[8] << 8)
                return T7
            case 1
                var bc = getBC()
                rg[8] = read8(bc)
                regWZ = (bc + 1) & 0xFFFF
                return T7
            case 2
                var de = getDE()
                write8(de, rg[8])
                regWZ = ((de + 1) & 0xFF) | (rg[8] << 8)
                return T7
            case 3
                var de = getDE()
                rg[8] = read8(de)
                regWZ = (de + 1) & 0xFFFF
                return T7
            case 4
                var addr = fetch16()
                write16(addr, getHLx())
                regWZ = (addr + 1) & 0xFFFF
                return T_HL_NN
            case 5
                var addr = fetch16()
                setHLx(read16(addr))
                regWZ = (addr + 1) & 0xFFFF
                return T_HL_NN
            case 6
                var addr = fetch16()
                write8(addr, rg[8])
                regWZ = ((addr + 1) & 0xFF) | (rg[8] << 8)
                return T13
            end
            var addr = fetch16()
            rg[8] = read8(addr)
            regWZ = (addr + 1) & 0xFFFF
            return T13
        case 3
            var p = y >> 1
            if (y & 1) == 0 then
                setRP(p, (getRP(p) + 1) & 0xFFFF)
            else
                setRP(p, (getRP(p) - 1) & 0xFFFF)
            end
            return T6
        case 4
            if y == 6 then
                if cpuPfx <> 0 then
                    readDisplacement()
                    t = T19
                else
                    t = T11
                end
                write8(memAddr(), inc8(read8(memAddr())))
                return t
            end
            wrReg(y, inc8(rdReg(y)))
            return 4
        case 5
            if y == 6 then
                if cpuPfx <> 0 then
                    readDisplacement()
                    t = T19
                else
                    t = T11
                end
                write8(memAddr(), dec8(read8(memAddr())))
                return t
            end
            wrReg(y, dec8(rdReg(y)))
            return 4
        case 6
            if y == 6 then
                if cpuPfx <> 0 then
                    readDisplacement()
                    var n = fetch8()
                    write8(memAddr(), n)
                    return T_LD_IX_N
                end
                write8(memAddr(), fetch8())
                return T10
            end
            wrReg(y, fetch8())
            return T7
        end
        var a = rg[8]
        var f = rg[7]
        var r = 0
        var c = 0
        switch y
        case 0
            r = ((a << 1) | (a >> 7)) & 0xFF
            c = a >> 7
        case 1
            r = ((a >> 1) | (a << 7)) & 0xFF
            c = a & 1
        case 2
            r = ((a << 1) | (f & FC)) & 0xFF
            c = a >> 7
        case 3
            r = (a >> 1) | ((f & FC) << 7)
            c = a & 1
        case 4
            daa()
            return 4
        case 5
            r = a ~ 0xFF
            rg[8] = r
            rg[7] = (f & (FS | FZ | FP | FC)) | FH | FN | (r & (FY | FX))
            return 4
        case 6
            rg[7] = (f & (FS | FZ | FP)) | FC | (((regQ ~ f) | a) & (FY | FX))
            return 4
        else
            var cf = f & FC
            var h = 0
            if cf <> 0 then
                h = FH
            end
            rg[7] = (f & (FS | FZ | FP)) | h | (((regQ ~ f) | a) & (FY | FX)) | (cf ~ 1)
            return 4
        end
        rg[8] = r
        rg[7] = (f & (FS | FZ | FP)) | (r & (FY | FX)) | c
        return 4
    end
    switch z
    case 0
        if condition(y) then
            regPC = pop16()
            regWZ = regPC
            return T_PUSH
        end
        return T5
    case 1
        var p = y >> 1
        if (y & 1) == 0 then
            setRP2(p, pop16())
            return T10
        end
        switch p
        case 0
            regPC = pop16()
            regWZ = regPC
            return T10
        case 1
            for i = 1, 6 do
                var tmp = rg[i]
                rg[i] = rg2[i]
                rg2[i] = tmp
            end
            return 4
        case 2
            regPC = getHLx()
            return 4
        end
        regSP = getHLx()
        return T6
    case 2
        var addr = fetch16()
        regWZ = addr
        if condition(y) then
            regPC = addr
        end
        return T10
    case 3
        switch y
        case 0
            var addr = fetch16()
            regPC = addr
            regWZ = addr
            return T10
        case 2
            var n = fetch8()
            var port = (rg[8] << 8) | n
            if ioOut <> nil then
                ioOut(port, rg[8])
            end
            regWZ = (((n + 1) & 0xFF)) | (rg[8] << 8)
            return T11
        case 3
            var n = fetch8()
            var port = (rg[8] << 8) | n
            regWZ = (port + 1) & 0xFFFF
            if ioIn <> nil then
                rg[8] = ioIn(port)
            else
                rg[8] = 0xFF
            end
            return T11
        case 4
            var sp = regSP
            var lo = read8(sp)
            var hi = read8((sp + 1) & 0xFFFF)
            var hl = getHLx()
            write8(sp, hl & 0xFF)
            write8((sp + 1) & 0xFFFF, hl >> 8)
            setHLx(lo | (hi << 8))
            regWZ = lo | (hi << 8)
            return T_EX_SP
        case 5
            var de = getDE()
            var hl = getHL()
            setDE(hl)
            setHL(de)
            return 4
        case 6
            iff1 = 0
            iff2 = 0
            return 4
        end
        iff1 = 1
        iff2 = 1
        eiDelay = 1
        return 4
    case 4
        var addr = fetch16()
        regWZ = addr
        if condition(y) then
            push16(regPC)
            regPC = addr
            return T17
        end
        return T10
    case 5
        if (y & 1) == 0 then
            push16(getRP2(y >> 1))
            return T_PUSH
        end
        var addr = fetch16()
        push16(regPC)
        regPC = addr
        regWZ = addr
        return T17
    case 6
        alu(y, fetch8())
        return T7
    end
    push16(regPC)
    regPC = y * 8
    regWZ = regPC
    return T_PUSH
end

## Runs one instruction (or takes an interrupt, or goes through one more cycle of a HALT) and returns the T-states it took.
func step()
    var canInt = eiDelay == 0
    if eiDelay > 0 then
        eiDelay -= 1
    end
    if nmiPending then
        return takeNmi()
    end
    if irqLine and iff1 == 1 and canInt then
        return takeIrq()
    end
    if haltedFlag then
        regR = (regR & 0x80) | ((regR + 1) & 0x7F)
        return 4
    end
    var t = 0
    var writes = false
    cpuPfx = 0
    var op = fetchOp()
    while op == 0xDD or op == 0xFD do
        cpuPfx = if op == 0xDD then 1 else 2
        t += 4
        regQ = 0
        op = fetchOp()
    end
    if op == 0xED then
        cpuPfx = 0
        op = fetchOp()
        t += execED(op)
        writes = FLAGS_ED[op + 1]
    elseif op == 0xCB then
        if cpuPfx <> 0 then
            readDisplacement()
            var cb = fetch8()
            t += execCB(cb) - 4
            writes = (cb >> 6) <> 2 and (cb >> 6) <> 3
        else
            op = fetchOp()
            t += execCB(op)
            writes = (op >> 6) <> 2 and (op >> 6) <> 3
        end
    else
        t += execMain(op)
        writes = FLAGS_MAIN[op + 1]
    end
    if writes then
        regQ = rg[7]
    else
        regQ = 0
    end
    return t
end

## ── A run of plain instructions, with the state in local variables ─────────────────────────────────────────────────────────────
## What costs time in Ollin is a call, a global variable and every copy of a value. `step` is five calls deep for the simplest instruction, so `z80Burst` runs
## the instructions that make most of a program (loads, increments, jumps, calls, arithmetic, the CB page, the shadow registers, IX and IY, port access, LDIR) from one loop that keeps the
## program counter, the stack pointer and the refresh count in local variables, and hands every other instruction to `step` with that state written back first.
## The registers stay in `rg`, which both share, so there is nothing to copy for them. It does exactly what `step` does, one instruction at a time (the tests run both
## on random machines and compare everything).
##
## The machine calls it when nothing can interrupt the processor for `bound` T-states (its interrupt line low or not listened to, no NMI, no EI just before, not halted), and it
## returns the T-states it ran: instructions are started while fewer than `bound` have gone by, the last may run past it, like a loop over `step`. What it needs of the
## machine: `mem` is the plain 64 KB (`plainReads`: an operand is read from `mem` directly, and so is an instruction, up to `addrMask`; above it is `step`'s, with the
## `fetchHook`), `write8` does any store,
## and `burstStop` (an array indexed by address + 1, shorter than the memory when the last ones have none) lists the addresses where it must return before the instruction runs, because the
## machine does something there (the Spectrum's tape routines). `burstPlainFrom` is the address from which `write8` does nothing but store, so LDIR and the stack need not call it;
## `totalCycles`, the clock, is at the T-state of the instruction while it does port access, for the machine whose ports look at it, and is back where it was at the end:
## the machine adds what it is given.
## An output instruction that leaves `nmiPending` raised ends the run after it, so that the interrupt a port write causes is taken at once, as `step` would take it; and so does one that
## sets `burstLeave`, for a write that changes when the next thing happens around the processor. `mem` may be another array after an output: that is how a machine switches its memory.
global plainReads = false
global burstStop = []
global burstLeave = false
global burstPlainFrom = 0x10000
global totalCycles = 0
global burstAlias = 0xFFFF      ## two addresses that agree in these bits are the same byte: less than all of them for a machine that shows its memory at several places
global CCM = [FZ, FZ, FC, FC, FP, FP, FS, FS]   ## the flag of a condition (NZ Z NC C PO PE P M) and its value when the condition holds
global CCV = [0, FZ, 0, FC, 0, FP, 0, FS]

## The flags INC and DEC leave of a byte, but the carry, which stays.
global INC_FLAGS = []
global DEC_FLAGS = []
for v = 0, 255 do
    rg[7] = 0
    inc8(v)
    INC_FLAGS.push(rg[7])
    rg[7] = 0
    dec8(v)
    DEC_FLAGS.push(rg[7])
end

## A HALT skipped over in one go: `t` T-states, rounded up to the 4 of one NOP-like cycle, each of which refreshes once. Returns the T-states that passed.
func z80HaltAdvance(t)
    t = ((t + 3) >> 2) << 2
    regR = (regR & 0x80) | ((regR + (t >> 2)) & 0x7F)
    return t
end

## What can be run in one go from here while nothing changes around the processor for `bound` T-states: a HALT up to its end, or plain instructions
## when no interrupt can come. Returns the T-states that passed, or 0 when it is for `step`.
func z80Together(bound)
    if haltedFlag and not nmiPending and not (irqLine and iff1 == 1) then
        return z80HaltAdvance(bound)
    elseif haltedFlag or nmiPending or (irqLine and iff1 == 1) or eiDelay <> 0 then
        return 0
    end
    return z80Burst(bound)
end

## A program that waits for its interrupt without HALT reads a byte of memory until it changes: a loop of loads into A, tests of A and jumps out of it that are not taken.
## Nothing changes around the processor during a burst, so the turn that begins at `pc` and would come back to the jump at `last` is the same for ever. Returns its T-states and
## its opcode fetches, or 0 when the loop does anything else, or when the byte lets it out. A turn begins with a load of A and must test it before it jumps (a load sets no flag), so it owes
## nothing to the one before: the burst leaves one turn to be run for good, which sets the flags.
func z80PollTurn(pc, last)
    var ram = mem
    var a = 0
    var z = nil                     ## the zero flag, not known until the turn sets it
    var t = 0
    var n = 0
    while pc <= last do
        var op = ram[pc + 1]
        n += 1
        switch op
        case 0x3A
            a = ram[(ram[pc + 2] | (ram[pc + 3] << 8)) + 1]
            pc += 3
            t += T13
        case 0x7E
            a = ram[((rg[5] << 8) | rg[6]) + 1]
            pc += 1
            t += T7
        case 0xB7, 0xA7
            z = a == 0
            pc += 1
            t += 4
        case 0xB8
            z = a == rg[1]
            pc += 1
            t += 4
        case 0xFE
            z = a == ram[pc + 2]
            pc += 2
            t += T7
        case 0xE6
            a = a & ram[pc + 2]
            z = a == 0
            pc += 2
            t += T7
        case 0x20, 0x28
            if z == nil then
                return 0, 0
            end
            if z == (op == 0x28) then
                if pc == last then
                    return t + 12, n
                end
                return 0, 0
            end
            pc += 2
            t += T7
        case 0xC2, 0xCA
            if z == nil or z == (op == 0xCA) then
                return 0, 0
            end
            pc += 3
            t += T10
        else
            return 0, 0
        end
    end
    return 0, 0
end

const FOR_EVER = 1 << 60

## function(port, clock): what the port gives at `clock` and for how many T-states it goes on giving it, a read changing nothing; nil for a machine that does not say
global ioSteady = nil

## The opcodes that a loop which only waits begins with.
global WAIT_FIRST = [false].repeat(256)
for op in [0x05, 0x0D, 0x15, 0x1D, 0x25, 0x2D, 0x3D, 0x0B, 0x1B, 0x3A, 0x7E, 0xBE, 0xED] do
    WAIT_FIRST[op + 1] = true
end

## The loop from `pc` to the jump at `last`, taken at the clock `now`, when it only waits: the T-states and the opcode fetches of a turn, and how many turns at most are like the one that has just
## ended; 0 when it does anything else. It waits for a counter (`z80CountDown` brings it down), for a port that the machine knows (`ioSteady`), or for a byte (`z80PollTurn`).
func z80WaitTurn(pc, last, now)
    var ram = mem
    var op = ram[pc + 1]
    var size = last - pc
    if op == 0x3A or op == 0x7E then
        var turn, fetches = z80PollTurn(pc, last)
        return turn, fetches, FOR_EVER
    elseif op == 0xBE then
        if size == 1 then
            return T7 + 12, 2, FOR_EVER
        end
    elseif op == 0xED then
        if size == 3 and ram[pc + 2] == 0x78 and ram[pc + 3] == 0x1F and (ram[last + 1] == 0x30 or ram[last + 1] == 0x38) and ioSteady <> nil then
            var turn = T_IO_C + 4 + 12
            var v, still = ioSteady((rg[1] << 8) | rg[2], now)
            return turn, 4, if ((v & 1) <> 0) == (ram[last + 1] == 0x38) then still // turn else 0       ## the port may have changed since the turn read it
        end
    elseif ram[last + 1] <> 0x20 then
        return 0, 0, 0
    elseif (op & 7) == 5 then
        if size == 1 then
            return 4 + 12, 2, rg[(op >> 3) + 1] - 1
        end
    elseif size == 3 and ram[pc + 2] == (if op == 0x0B then 0x78 else 0x7A) and ram[pc + 3] == (if op == 0x0B then 0xB1 else 0xB3) then
        var i = (op >> 4) * 2 + 1
        return T6 + 4 + 4 + 12, 4, ((rg[i] << 8) | rg[i + 1]) - 1
    end
    return 0, 0, 0
end

## Takes `k` turns off the counter of the loop at `pc`, if it has one. The turn that is left to run sets the flags.
func z80CountDown(pc, k)
    var op = mem[pc + 1]
    if op == 0x0B or op == 0x1B then
        var i = (op >> 4) * 2 + 1
        var v = ((rg[i] << 8) | rg[i + 1]) - k
        rg[i] = v >> 8
        rg[i + 1] = v & 0xFF
    elseif op < 0x3A or op == 0x3D then
        rg[(op >> 3) + 1] -= k
    end
end

global fastPaths = true         ## false: `z80Advance` runs one instruction at a time, which the tests of the machines compare with

## Runs the processor for `bound` T-states during which nothing changes around it, or a little more, or for one instruction when it has to be so; returns what it ran.
func z80Advance(bound)
    if fastPaths then
        var t = z80Together(bound)
        if t > 0 then
            return t
        end
    end
    return step()
end

func z80Burst(bound)
    var base = totalCycles
    if not plainReads then
        return 0
    end
    burstLeave = false
    var ram = mem
    var xs = rg
    var wr = write8
    var ccm = CCM
    var incF = INC_FLAGS
    var decF = DEC_FLAGS
    var ccv = CCV
    var stopTab = burstStop
    var stopBelow = #stopTab
    var plainFrom = burstPlainFrom
    var m16 = 0xFFFF
    var m8 = 0xFF
    var h80 = 0x80
    var lastOk = addrMask - 3  ## above it an instruction may run over the end of the addresses it is fetched from, which `step` knows how to wrap
    var acc = 0
    var rc = 0
    var pc = regPC
    var sp = regSP
    var wz = regWZ
    var q = regQ
    var waits = WAIT_FIRST
    var noPoll = -1            ## a loop that was seen not to wait: a search or a copy would be looked at again at each of its turns
    while acc < bound do
        if pc > lastOk then
            break
        elseif pc < stopBelow then
            if stopTab[pc + 1] then
                break
            end
        end
        var op = ram[pc + 1]
        var t = 4
        var slow = false
        switch op
        case 0x00
            q = 0
            pc += 1
        case 0x01, 0x11, 0x21
            var i = (op >> 4) * 2 + 1
            xs[i + 1] = ram[pc + 2]
            xs[i] = ram[pc + 3]
            q = 0
            pc += 3
            t = T10
        case 0x31
            sp = ram[pc + 2] | (ram[pc + 3] << 8)
            q = 0
            pc += 3
            t = T10
        case 0x02, 0x12
            var i = (op >> 4) * 2 + 1
            var addr = (xs[i] << 8) | xs[i + 1]
            var av = xs[8]
            wr(addr, av)
            wz = ((addr + 1) & m8) | (av << 8)
            q = 0
            pc += 1
            t = T7
        case 0x0A, 0x1A
            var i = (op >> 4) * 2 + 1
            var addr = (xs[i] << 8) | xs[i + 1]
            xs[8] = ram[addr + 1]
            wz = (addr + 1) & m16
            q = 0
            pc += 1
            t = T7
        case 0x03, 0x13, 0x23
            var i = (op >> 4) * 2 + 1
            var v = (((xs[i] << 8) | xs[i + 1]) + 1) & m16
            xs[i] = v >> 8
            xs[i + 1] = v & m8
            q = 0
            pc += 1
            t = T6
        case 0x33
            sp = (sp + 1) & m16
            q = 0
            pc += 1
            t = T6
        case 0x0B, 0x1B, 0x2B
            var i = (op >> 4) * 2 + 1
            var v = (((xs[i] << 8) | xs[i + 1]) - 1) & m16
            xs[i] = v >> 8
            xs[i + 1] = v & m8
            q = 0
            pc += 1
            t = T6
        case 0x3B
            sp = (sp - 1) & m16
            q = 0
            pc += 1
            t = T6
        case 0x04, 0x0C, 0x14, 0x1C, 0x24, 0x2C, 0x3C
            var i = (op >> 3) + 1
            var v = xs[i] + 1
            q = (xs[7] & FC) | incF[v]
            xs[i] = v & m8
            xs[7] = q
            pc += 1
        case 0x05, 0x0D, 0x15, 0x1D, 0x25, 0x2D, 0x3D
            var i = (op >> 3) + 1
            var v = xs[i]
            q = (xs[7] & FC) | decF[v + 1]
            xs[i] = (v - 1) & m8
            xs[7] = q
            pc += 1
        case 0x34
            var addr = (xs[5] << 8) | xs[6]
            wr(addr, inc8(ram[addr + 1]))
            q = xs[7]
            pc += 1
            t = T11
        case 0x35
            var addr = (xs[5] << 8) | xs[6]
            wr(addr, dec8(ram[addr + 1]))
            q = xs[7]
            pc += 1
            t = T11
        case 0x06, 0x0E, 0x16, 0x1E, 0x26, 0x2E, 0x3E
            xs[(op >> 3) + 1] = ram[pc + 2]
            q = 0
            pc += 2
            t = T7
        case 0x36
            wr((xs[5] << 8) | xs[6], ram[pc + 2])
            q = 0
            pc += 2
            t = T10
        case 0x09, 0x19, 0x29, 0x39
            var hl = (xs[5] << 8) | xs[6]
            var v = sp
            if op < 0x39 then
                var i = (op >> 4) * 2 + 1
                v = (xs[i] << 8) | xs[i + 1]
            end
            var r = hl + v
            var f = (xs[7] & (FS | FZ | FP)) | ((r >> 8) & (FY | FX))
            if ((hl & 0xFFF) + (v & 0xFFF)) > 0xFFF then
                f = f | FH
            end
            if r > m16 then
                f = f | FC
            end
            xs[7] = f
            q = f
            wz = (hl + 1) & m16
            xs[5] = (r >> 8) & m8
            xs[6] = r & m8
            pc += 1
            t = T11
        case 0x10
            var d = ram[pc + 2]
            var b = (xs[1] - 1) & m8
            xs[1] = b
            pc += 2
            t = T_DJNZ_END
            if b <> 0 then
                if d >= h80 then
                    d -= 256
                end
                pc = (pc + d) & m16
                wz = pc
                t = T13
                if d == -2 then
                    ## A DJNZ that jumps to itself is a delay: it goes round in one go, for as many times as begin before the end.
                    var k = math.min(b, (bound - acc - 1) // T13)
                    xs[1] = b - k
                    rc += k
                    t = T13 * (k + 1)
                    if k == b then
                        pc = (pc + 2) & m16
                        t -= T13 - T_DJNZ_END
                    end
                end
            end
            q = 0
        case 0x18
            var d = ram[pc + 2]
            if d >= h80 then
                d -= 256
            end
            pc = (pc + 2 + d) & m16
            wz = pc
            q = 0
            t = 12
            if d == -2 then
                ## A jump to itself waits for an interrupt: it goes round in one go.
                var k = (bound - acc - 1) // 12
                rc += k
                t += 12 * k
            end
        case 0x20, 0x28, 0x30, 0x38
            var cc = (op >> 3) - 3
            var d = ram[pc + 2]
            pc += 2
            t = T7
            if (xs[7] & ccm[cc]) == ccv[cc] then
                if d >= h80 then
                    d -= 256
                end
                pc = (pc + d) & m16
                wz = pc
                t = 12
                if d < -2 and d > -20 and pc <> noPoll and pc >= stopBelow then
                    if waits[ram[pc + 1] + 1] then
                        var turn, fetches, most = z80WaitTurn(pc, pc - d - 2, base + acc + t)
                        if turn > 0 then
                            var k = math.min((bound - acc - t) // turn - 1, most)
                            if k > 0 then
                                z80CountDown(pc, k)
                                rc += k * fetches
                                t += k * turn
                            end
                        else
                            noPoll = pc
                        end
                    end
                end
            end
            q = 0
        case 0x22
            var addr = ram[pc + 2] | (ram[pc + 3] << 8)
            wr(addr, xs[6])
            wr((addr + 1) & m16, xs[5])
            wz = (addr + 1) & m16
            q = 0
            pc += 3
            t = T_HL_NN
        case 0x2A
            var addr = ram[pc + 2] | (ram[pc + 3] << 8)
            xs[6] = ram[addr + 1]
            xs[5] = ram[((addr + 1) & m16) + 1]
            wz = (addr + 1) & m16
            q = 0
            pc += 3
            t = T_HL_NN
        case 0x32
            var addr = ram[pc + 2] | (ram[pc + 3] << 8)
            var av = xs[8]
            wr(addr, av)
            wz = ((addr + 1) & m8) | (av << 8)
            q = 0
            pc += 3
            t = T13
        case 0x3A
            var addr = ram[pc + 2] | (ram[pc + 3] << 8)
            xs[8] = ram[addr + 1]
            wz = (addr + 1) & m16
            q = 0
            pc += 3
            t = T13
        case 0xC0, 0xC8, 0xD0, 0xD8, 0xE0, 0xE8, 0xF0, 0xF8
            var cc = (op >> 3) - 23
            t = T5
            if (xs[7] & ccm[cc]) == ccv[cc] then
                pc = ram[sp + 1] | (ram[((sp + 1) & m16) + 1] << 8)
                sp = (sp + 2) & m16
                wz = pc
                t = T_PUSH
            else
                pc += 1
            end
            q = 0
        case 0xC9
            pc = ram[sp + 1] | (ram[((sp + 1) & m16) + 1] << 8)
            sp = (sp + 2) & m16
            wz = pc
            q = 0
            t = T10
        case 0xC1, 0xD1, 0xE1
            var i = ((op >> 4) - 12) * 2 + 1
            xs[i + 1] = ram[sp + 1]
            xs[i] = ram[((sp + 1) & m16) + 1]
            sp = (sp + 2) & m16
            q = 0
            pc += 1
            t = T10
        case 0xF1
            xs[7] = ram[sp + 1]
            xs[8] = ram[((sp + 1) & m16) + 1]
            sp = (sp + 2) & m16
            q = 0
            pc += 1
            t = T10
        case 0xC5, 0xD5, 0xE5, 0xF5
            var i = ((op >> 4) - 12) * 2 + 1
            var hi = 0
            var lo = 0
            if op == 0xF5 then
                hi = xs[8]
                lo = xs[7]
            else
                hi = xs[i]
                lo = xs[i + 1]
            end
            sp = (sp - 2) & m16
            if sp >= plainFrom and sp < m16 then
                ram[sp + 2] = hi
                ram[sp + 1] = lo
            else
                wr((sp + 1) & m16, hi)
                wr(sp, lo)
            end
            q = 0
            pc += 1
            t = T_PUSH
        case 0xC3
            pc = ram[pc + 2] | (ram[pc + 3] << 8)
            wz = pc
            q = 0
            t = T10
        case 0xC2, 0xCA, 0xD2, 0xDA, 0xE2, 0xEA, 0xF2, 0xFA
            var cc = (op >> 3) - 23
            var addr = ram[pc + 2] | (ram[pc + 3] << 8)
            wz = addr
            if (xs[7] & ccm[cc]) == ccv[cc] then
                pc = addr
            else
                pc += 3
            end
            q = 0
            t = T10
        case 0xCD
            var addr = ram[pc + 2] | (ram[pc + 3] << 8)
            var ret = pc + 3
            sp = (sp - 2) & m16
            if sp >= plainFrom and sp < m16 then
                ram[sp + 2] = ret >> 8
                ram[sp + 1] = ret & m8
            else
                wr((sp + 1) & m16, ret >> 8)
                wr(sp, ret & m8)
            end
            pc = addr
            wz = addr
            q = 0
            t = T17
        case 0xC4, 0xCC, 0xD4, 0xDC, 0xE4, 0xEC, 0xF4, 0xFC
            var cc = (op >> 3) - 23
            var addr = ram[pc + 2] | (ram[pc + 3] << 8)
            wz = addr
            t = T10
            if (xs[7] & ccm[cc]) == ccv[cc] then
                var ret = pc + 3
                sp = (sp - 2) & m16
                if sp >= plainFrom and sp < m16 then
                    ram[sp + 2] = ret >> 8
                    ram[sp + 1] = ret & m8
                else
                    wr((sp + 1) & m16, ret >> 8)
                    wr(sp, ret & m8)
                end
                pc = addr
                t = T17
            else
                pc += 3
            end
            q = 0
        case 0xC6, 0xCE, 0xD6, 0xDE, 0xE6, 0xEE, 0xF6, 0xFE
            alu((op >> 3) & 7, ram[pc + 2])
            q = xs[7]
            pc += 2
            t = T7
        case 0xC7, 0xCF, 0xD7, 0xDF, 0xE7, 0xEF, 0xF7, 0xFF
            var ret = pc + 1
            sp = (sp - 2) & m16
            if sp >= plainFrom and sp < m16 then
                ram[sp + 2] = ret >> 8
                ram[sp + 1] = ret & m8
            else
                wr((sp + 1) & m16, ret >> 8)
                wr(sp, ret & m8)
            end
            pc = op & 0x38
            wz = pc
            q = 0
            t = T_PUSH
        case 0xD3
            var n = ram[pc + 2]
            var av = xs[8]
            if ioOut <> nil then
                totalCycles = base + acc
                ioOut((av << 8) | n, av)
                ram = mem
                if nmiPending or burstLeave then
                    bound = 0
                end
            end
            wz = ((n + 1) & m8) | (av << 8)
            q = 0
            pc += 2
            t = T11
        case 0xDB
            var port = (xs[8] << 8) | ram[pc + 2]
            wz = (port + 1) & m16
            if ioIn <> nil then
                totalCycles = base + acc
                xs[8] = ioIn(port)
            else
                xs[8] = m8
            end
            q = 0
            pc += 2
            t = T11
        case 0xE9
            pc = (xs[5] << 8) | xs[6]
            q = 0
        case 0xEB
            var d1 = xs[3]
            var e1 = xs[4]
            xs[3] = xs[5]
            xs[4] = xs[6]
            xs[5] = d1
            xs[6] = e1
            q = 0
            pc += 1
        case 0x08
            var alt = rg2
            var av = xs[8]
            var fv = xs[7]
            xs[8] = alt[8]
            xs[7] = alt[7]
            alt[8] = av
            alt[7] = fv
            q = 0
            pc += 1
        case 0xD9
            var alt = rg2
            for i = 1, 6 do
                var v = xs[i]
                xs[i] = alt[i]
                alt[i] = v
            end
            q = 0
            pc += 1
        case 0x07, 0x0F, 0x17, 0x1F
            var kept = xs[7] & (FS | FZ | FP)
            var r = rotateShift(op >> 3, xs[8])
            xs[8] = r
            q = kept | (r & (FY | FX)) | (xs[7] & FC)
            xs[7] = q
            pc += 1
        case 0xCB
            var cb = ram[pc + 2]
            cpuPfx = 0
            regWZ = wz
            t = execCB(cb)
            q = if cb < h80 then xs[7] else 0
            pc += 2
            rc += 1
        case 0xE3
            var lo = ram[sp + 1]
            var hi = ram[((sp + 1) & m16) + 1]
            wr(sp, xs[6])
            wr((sp + 1) & m16, xs[5])
            xs[6] = lo
            xs[5] = hi
            wz = lo | (hi << 8)
            q = 0
            pc += 1
            t = T_EX_SP
        case 0xF9
            sp = (xs[5] << 8) | xs[6]
            q = 0
            pc += 1
            t = T6
        case 0xF3
            iff1 = 0
            iff2 = 0
            q = 0
            pc += 1
        case 0xED
            var ed = ram[pc + 2]
            if (ed & 0xC6) == 0x42 then
                ## ADC and SBC HL,rr, the load of a pair from an address and its store
                cpuPfx = 0
                regPC = pc + 2
                regSP = sp
                t = execED(ed)
                pc = regPC
                sp = regSP
                wz = regWZ
                q = if (ed & 1) == 0 then xs[7] else 0
                rc += 1
            elseif (ed & 0xC6) == 0x40 and ed <> 0x70 then
                ## IN r,(C) and OUT (C),r
                var port = (xs[1] << 8) | xs[2]
                wz = (port + 1) & m16
                q = 0
                if (ed & 1) == 0 then
                    var v = 0
                    if ioIn <> nil then
                        totalCycles = base + acc
                        v = ioIn(port)
                    end
                    xs[(ed >> 3) - 7] = v
                    q = (xs[7] & FC) | SZ53P[v + 1]
                    xs[7] = q
                elseif ioOut <> nil then
                    totalCycles = base + acc
                    ioOut(port, if ed <> 0x71 then xs[(ed >> 3) - 7] else 0)
                    ram = mem
                end
                if nmiPending or burstLeave then
                    bound = 0
                end
                rc += 1
                pc += 2
                t = T_IO_C
            elseif ed == 0xA0 then
                ## LDI, which programs unroll to copy a picture
                var hl = (xs[5] << 8) | xs[6]
                var de = (xs[3] << 8) | xs[4]
                var bc = (((xs[1] << 8) | xs[2]) - 1) & m16
                var v = ram[hl + 1]
                if de >= plainFrom then
                    ram[de + 1] = v
                else
                    wr(de, v)
                end
                hl = (hl + 1) & m16
                de = (de + 1) & m16
                xs[5] = hl >> 8
                xs[6] = hl & m8
                xs[3] = de >> 8
                xs[4] = de & m8
                xs[1] = bc >> 8
                xs[2] = bc & m8
                var m = v + xs[8]
                q = (xs[7] & (FS | FZ | FC)) | (m & FX) | ((m << 4) & FY)
                if bc <> 0 then
                    q = q | FP
                end
                xs[7] = q
                rc += 1
                pc += 2
                t = T_BLOCK
            elseif ed == 0xB0 then
                var hl = (xs[5] << 8) | xs[6]
                var de = (xs[3] << 8) | xs[4]
                var bc = (xs[1] << 8) | xs[2]
                if bc == 0 then
                    bc = 0x10000
                end
                var k = (bound - acc - 1) // T21 + 1
                if k > bc then
                    k = bc
                end
                ## an iteration that stores into the LDIR itself changes the instruction the next one fetches, so it is the last done here
                var alias = burstAlias
                var over = (pc - de) & alias
                if ((pc + 1 - de) & alias) < over then
                    over = (pc + 1 - de) & alias
                end
                if over < k then
                    k = over + 1
                end
                var n = k
                var v = 0
                while n > 0 do
                    v = ram[hl + 1]
                    if de >= plainFrom then
                        ram[de + 1] = v
                    else
                        wr(de, v)
                    end
                    hl = (hl + 1) & m16
                    de = (de + 1) & m16
                    n -= 1
                end
                bc -= k
                xs[5] = hl >> 8
                xs[6] = hl & m8
                xs[3] = de >> 8
                xs[4] = de & m8
                xs[1] = bc >> 8
                xs[2] = bc & m8
                var f = xs[7] & (FS | FZ | FC)
                if bc == 0 then
                    var m = (v + xs[8]) & m8
                    f = f | (m & FX) | ((m << 4) & FY)
                    if k > 1 then
                        wz = (pc + 1) & m16
                    end
                    pc += 2
                    t = T_BLOCK + T21 * (k - 1)
                else
                    f = f | FP | ((pc >> 8) & (FY | FX))
                    wz = (pc + 1) & m16
                    t = T21 * k
                end
                xs[7] = f
                q = f
                rc += 2 * k - 1
            elseif ed == 0xA3 or ed == 0xB3 then
                ## OUTI and OTIR, with which a program fills the memory of a video chip
                var hl = (xs[5] << 8) | xs[6]
                var v = ram[hl + 1]
                var b = (xs[1] - 1) & m8
                var port = (b << 8) | xs[2]
                hl = (hl + 1) & m16
                xs[1] = b
                xs[5] = hl >> 8
                xs[6] = hl & m8
                if ioOut <> nil then
                    totalCycles = base + acc
                    ioOut(port, v)
                    ram = mem
                    if nmiPending or burstLeave then
                        bound = 0
                    end
                end
                var k = v + (hl & m8)
                q = (SZ53[b + 1] & ~FP) | PARITY[((k & 7) ~ b) + 1]
                if v >= h80 then
                    q = q | FN
                end
                if k > m8 then
                    q = q | FH | FC
                end
                rc += 1
                if ed == 0xB3 and b <> 0 then
                    regPC = pc
                    wz = (pc + 1) & m16
                    q = blockRepeatFlags(q, v, k)
                    t = T21
                else
                    wz = (port + 1) & m16
                    pc += 2
                    t = T_BLOCK
                end
                xs[7] = q
            else
                slow = true
            end
        case 0xDD, 0xFD
            ## The instructions of IX and IY that programs are made of; the halves of IX and IY and a prefix after a prefix are for `step`.
            var ixy = xy
            var i = (op >> 5) - 5
            var sub = ram[pc + 2]
            var d = ram[pc + 3]
            if d >= h80 then
                d -= 256
            end
            var addr = (ixy[i] + d) & m16
            q = 0
            rc += 1
            switch sub
            case 0x46, 0x4E, 0x56, 0x5E, 0x66, 0x6E, 0x7E
                xs[(sub >> 3) - 7] = ram[addr + 1]
                wz = addr
                pc += 3
                t = T19
            case 0x70, 0x71, 0x72, 0x73, 0x74, 0x75, 0x77
                wr(addr, xs[sub - 0x6F])
                wz = addr
                pc += 3
                t = T19
            case 0x86, 0x8E, 0x96, 0x9E, 0xA6, 0xAE, 0xB6, 0xBE
                alu((sub >> 3) & 7, ram[addr + 1])
                q = xs[7]
                wz = addr
                pc += 3
                t = T19
            case 0x34, 0x35
                var v = ram[addr + 1]
                if sub == 0x34 then
                    v = inc8(v)
                else
                    v = dec8(v)
                end
                wr(addr, v)
                q = xs[7]
                wz = addr
                pc += 3
                t = T23
            case 0x36
                wr(addr, ram[pc + 4])
                wz = addr
                pc += 4
                t = 4 + T_LD_IX_N
            case 0xCB
                cpuPfx = i
                idxAddr = addr
                t = execCB(ram[pc + 4])
                if ram[pc + 4] < h80 then
                    q = xs[7]
                end
                wz = addr
                pc += 4
            case 0x21
                ixy[i] = ram[pc + 3] | (ram[pc + 4] << 8)
                pc += 4
                t = T14
            case 0x23
                ixy[i] = (ixy[i] + 1) & m16
                pc += 2
                t = T10
            case 0x2B
                ixy[i] = (ixy[i] - 1) & m16
                pc += 2
                t = T10
            else
                rc -= 1
                slow = true
            end
        case 0x76, 0x27, 0x2F, 0x37, 0x3F, 0xFB
            slow = true
        else
            if op < h80 then
                var z = op & 7
                var y = (op >> 3) & 7
                if y == 6 then
                    var addr = (xs[5] << 8) | xs[6]
                    if addr >= plainFrom then
                        ram[addr + 1] = xs[z + 1]
                    else
                        wr(addr, xs[z + 1])
                    end
                    t = T7
                elseif z == 6 then
                    xs[y + 1] = ram[((xs[5] << 8) | xs[6]) + 1]
                    t = T7
                else
                    xs[y + 1] = xs[z + 1]
                end
                q = 0
                pc += 1
            else
                var z = op & 7
                if z == 6 then
                    alu((op >> 3) & 7, ram[((xs[5] << 8) | xs[6]) + 1])
                    t = T7
                else
                    alu((op >> 3) & 7, xs[z + 1])
                end
                q = xs[7]
                pc += 1
            end
        end
        if slow then
            regPC = pc
            regSP = sp
            regWZ = wz
            regQ = q
            regR = (regR & 0x80) | ((regR + rc) & 0x7F)
            rc = 0
            totalCycles = base + acc
            acc += step()
            ram = mem
            pc = regPC
            sp = regSP
            wz = regWZ
            q = regQ
            if haltedFlag or nmiPending or burstLeave or eiDelay <> 0 or (irqLine and iff1 == 1) then
                break
            end
        else
            acc += t
            rc += 1
        end
    end
    regPC = pc
    regSP = sp
    regWZ = wz
    regQ = q
    regR = (regR & 0x80) | ((regR + rc) & 0x7F)
    totalCycles = base
    return acc
end
