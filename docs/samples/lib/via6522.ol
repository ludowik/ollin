## The 6522 VIA of the Vectrex and of the Oric: two 8-bit ports, two timers, a shift register and an interrupt line.
##
## The chip is not moved forward cycle by cycle. The processor moves the console's clock (totalCycles); the chip is brought up to it
## (viaSync) when an event is due (viaDue: a timer underflows, the shift register ends a byte), when a register is written, or when one is read
## whose value moves with time (a counter, the shift register) or any register once an event is due; in between it is left alone. A register access sees the chip as it stood at the START of the instruction that makes it, which is a few cycles of error.
##
## Compared with the W65C22 data sheet and MAME's 6522: README.md lists what agrees and the few cycles by which this model differs.
## What is supported is what the Vectrex uses: ports A and B, T1 (one-shot and free-running, PB7 output), T2 (one-shot) and the
## shift register shifting out under the system clock (mode 110). The handshake lines CA1, CA2, CB1 and the other shift modes are
## not modelled: their interrupt flags never rise.
##
## The register numbers are the low four bits of the address.

import "keep.ol"

const REG_ORB   = 0x0
const REG_ORA   = 0x1
const REG_DDRB  = 0x2
const REG_DDRA  = 0x3
const REG_T1CL  = 0x4
const REG_T1CH  = 0x5
const REG_T1LL  = 0x6
const REG_T1LH  = 0x7
const REG_T2CL  = 0x8
const REG_T2CH  = 0x9
const REG_SR    = 0xA
const REG_ACR   = 0xB
const REG_PCR   = 0xC
const REG_IFR   = 0xD
const REG_IER   = 0xE
const REG_ORA2  = 0xF     ## port A again, without the handshake

## The interrupt flags, in IFR and IER.
const IRQ_CA2 = 0x01
const IRQ_CA1 = 0x02
const IRQ_SR  = 0x04
const IRQ_CB2 = 0x08
const IRQ_CB1 = 0x10
const IRQ_T2  = 0x20
const IRQ_T1  = 0x40

## Cycles one bit takes to shift out under the system clock: 8 bits in 16 cycles (data sheet figure 2-11, MAME).
const SR_CYCLES_PER_BIT = 2

global viaOrb = 0
global viaOra = 0
global viaDdrb = 0
global viaDdra = 0
global viaT1Latch = 0xFFFF
global viaT1 = 0xFFFF
global viaT1Armed = false      ## a one-shot T1 that has not fired since it was loaded
global viaT1Reload = false     ## a free-running T1 reloads on the cycle after it underflows
global viaPb7 = 1              ## the level T1 puts on PB7 when ACR bit 7 asks for it
global viaT2Latch = 0xFF       ## only the low byte of T2 has a latch
global viaT2 = 0xFFFF
global viaT2Armed = false
global viaSr = 0
global viaSrLeft = 0           ## bits still to shift out
global viaSrCycles = 0         ## cycles gone since the last bit moved
global viaCb2Out = 1           ## the last bit the shift register put on CB2
global viaAcr = 0
global viaPcr = 0
global viaIfr = 0
global viaIer = 0

## The console's clock, in cycles, which the processor moves on. The chip is only brought up to it when something needs to know: an event
## is due (a timer underflows, a bit is shifted) or a register is read or written. viaClock is the time the chip has been brought to,
## viaDue the time of the next event.
const NEVER = 1 << 60
global totalCycles = 0
global viaClock = 0
global viaDue = NEVER
global viaTimedReads = 0     ## reads of a register whose value moves with time (counters, shift register): see skipIdleLoop in cpu.ol

## What the outside drives on the ports' input pins: the Vectrex's controllers, the comparator on PB5. Owned by controls.ol, which sets and
## resets them: viaReset leaves them alone.
global viaInA = 0
global viaInB = 0

func viaReset()
    totalCycles = 0
    viaOrb = 0
    viaOra = 0
    viaDdrb = 0
    viaDdra = 0
    viaT1Latch = 0xFFFF
    viaT1 = 0xFFFF
    viaT1Armed = false
    viaT1Reload = false
    viaPb7 = 1
    viaT2Latch = 0xFF
    viaT2 = 0xFFFF
    viaT2Armed = false
    viaSr = 0
    viaSrLeft = 0
    viaSrCycles = 0
    viaCb2Out = 1
    viaAcr = 0
    viaPcr = 0
    viaIfr = 0
    viaIer = 0
    viaDebt = 0
    viaClock = 0
    viaDue = NEVER
end

## ── The pins ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A byte as a signed number, -128 to 127; shared by every file that imports via6522.ol.
func signed8(v)
    if v >= 0x80 then
        return v - 0x100
    end
    return v
end

## The levels on port A and port B: an output pin shows its register, an input pin shows what the outside drives.
func viaPinsA()
    return (viaOra & viaDdra) | (viaInA & ~viaDdra & 0xFF)
end

func viaPinsB()
    var pins = (viaOrb & viaDdrb) | (viaInB & ~viaDdrb & 0xFF)
    if (viaAcr & 0x80) <> 0 then
        pins = (pins & 0x7F) | (viaPb7 << 7)
    end
    return pins
end

func shiftsOut()
    return ((viaAcr >> 2) & 7) == 6
end

## CB2: the shift register's output while it shifts, else what PCR makes of it (110 low, 111 high; the input modes read as high).
## viaCb2 and viaCa2 are the reference of the formulas written out in beamRun (beam.ol), which the tests of via6522_test.ol and of vectrex/beam_test.ol check.
func viaCb2()
    if shiftsOut() then
        return viaCb2Out
    end
    if ((viaPcr >> 5) & 7) == 6 then
        return 0
    end
    return 1
end

func viaCa2()
    if ((viaPcr >> 1) & 7) == 6 then
        return 0
    end
    return 1
end

## ── Interrupts ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

func viaIrq()
    return (viaIfr & viaIer & 0x7F) <> 0
end

func raise(bits)
    viaIfr = viaIfr | bits
end

func clearFlags(bits)
    viaIfr = viaIfr & ~bits & 0x7F
end

## ── Time ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## T1 counts down once per cycle. The cycle after 0 is the underflow: the flag rises there, and the counter goes to 0xFFFF and keeps
## counting (one-shot) or, a cycle later, takes the latch again (free-running): a period of the latch + 2.
func advanceT1(n)
    while n > 0 do
        if viaT1Reload then
            viaT1 = viaT1Latch
            viaT1Reload = false
            n -= 1
        elseif viaT1 >= n then
            viaT1 -= n
            n = 0
        else
            n -= viaT1 + 1
            viaT1 = 0xFFFF
            if (viaAcr & 0x40) <> 0 then
                raise(IRQ_T1)
                viaPb7 = 1 - viaPb7
                viaT1Reload = true
            elseif viaT1Armed then
                raise(IRQ_T1)
                viaT1Armed = false
                viaPb7 = 1
            end
        end
    end
end

func advanceT2(n)
    if viaT2 >= n then
        viaT2 -= n
        return
    end
    n -= viaT2 + 1
    viaT2 = (0xFFFF - n) & 0xFFFF
    if viaT2Armed then
        raise(IRQ_T2)
        viaT2Armed = false
    end
end

## The two hooks the console's assembly (machine.ol) sets, or nil. The tick hook is handed the cycles during which the pins did not change
## before a pin changes or a register is written; the write hook is called after a write to a port or a direction register.
global viaTickHook = nil
global viaWriteHook = nil

## Whether the ramp is on: PB7 low. With ACR driving PB7 from T1 this reads the T1 state directly, which is what the loop of viaAdvance
## needs; otherwise it is the pin as viaPinsB gives it.
func viaRampOn()
    if (viaAcr & 0x80) <> 0 then
        return viaPb7 == 0
    end
    return (viaPinsB() & 0x80) == 0
end

## Cycles gone by since the tick hook last heard of the pins: while nothing the beam sees can change (a shifted bit only matters while the
## ramp is on) the hook is not called, the cycles are counted here and handed over in one go (viaFlush). A write to a register flushes first, so the old pins are what the elapsed time saw.
global viaDebt = 0

func viaFlush()
    if viaDebt > 0 and viaTickHook <> nil then
        viaTickHook(viaDebt)
    end
    viaDebt = 0
end

## Moves the chip forward by `n` cycles. The usual case, in which no timer underflows and no bit is shifted, only counts down. Otherwise
## the time is cut where a pin the beam sees may change (a T1 underflow moves PB7, a shifted bit may move CB2) and the tick hook is told
## of what went before; the rest of the time only the counters are moved. The loop is written out by hand, its calls being too many
## otherwise: it runs for most of the time a program spends drawing.
func viaAdvance(n)
    if viaT1 >= n and viaT2 >= n and not viaT1Reload and (viaSrLeft == 0 or viaSrCycles + n < SR_CYCLES_PER_BIT) then
        viaT1 -= n
        viaT2 -= n
        if viaSrLeft > 0 and ((viaAcr >> 2) & 7) == 6 then
            viaSrCycles += n
        end
        viaDebt += n
        return
    end
    var perBit = SR_CYCLES_PER_BIT       ## a local: the constant is a GET_UPVAL in a function, and this loop runs once per bit
    var shifting = viaSrLeft > 0 and ((viaAcr >> 2) & 7) == 6
    var drivesPb7 = (viaAcr & 0x80) <> 0
    var ramp = viaRampOn()
    while n > 0 do
        ## Whole bits at once while no timer runs out in the meantime: the hook hears of each change of CB2 exactly as the slow path would tell it.
        var bits = 0
        if shifting and viaSrCycles == 0 and not viaT1Reload then
            var room = n
            if viaT1 < room then
                room = viaT1
            end
            if viaT2 < room then
                room = viaT2
            end
            bits = room // perBit
            if viaSrLeft < bits then
                bits = viaSrLeft
            end
        end
        if bits >= 2 then
            var sr = viaSr
            var out = viaCb2Out
            var debt = viaDebt
            for i = 1, bits do
                var b = (sr >> 7) & 1
                if ramp and b <> out and viaTickHook <> nil then
                    viaCb2Out = out
                    viaTickHook(debt + perBit)
                    debt = 0
                else
                    debt += perBit
                end
                out = b
                sr = ((sr << 1) & 0xFF) | b
            end
            var cycles = bits * perBit
            viaSr = sr
            viaCb2Out = out
            viaDebt = debt
            viaSrLeft -= bits
            viaT1 -= cycles
            viaT2 -= cycles
            n -= cycles
            if viaSrLeft == 0 then
                raise(IRQ_SR)
                shifting = false
            end
        else
            var step = n
            var t1 = NEVER
            if drivesPb7 then
                t1 = viaT1Reload and 1 or viaT1 + 1
                if t1 < step then
                    step = t1
                end
            end
            var bit = NEVER
            if shifting then
                bit = perBit - viaSrCycles
                if bit < step then
                    step = bit
                end
            end
            var pb7Moves = drivesPb7 and not viaT1Reload and step == t1
            var cb2Moves = ramp and shifting and step == bit and ((viaSr >> 7) & 1) <> viaCb2Out
            if viaTickHook <> nil and (pb7Moves or cb2Moves) then
                viaTickHook(viaDebt + step)
                viaDebt = 0
            else
                viaDebt += step
            end
            if viaT1 >= step and not viaT1Reload then
                viaT1 -= step
            else
                advanceT1(step)
            end
            if viaT2 >= step then
                viaT2 -= step
            else
                advanceT2(step)
            end
            if shifting then
                viaSrCycles += step
                if viaSrCycles >= perBit then
                    viaSrCycles = 0
                    viaCb2Out = (viaSr >> 7) & 1
                    viaSr = ((viaSr << 1) & 0xFF) | viaCb2Out
                    viaSrLeft -= 1
                    if viaSrLeft == 0 then
                        raise(IRQ_SR)
                        shifting = false
                    end
                end
            end
            if pb7Moves then
                ramp = viaRampOn()
            end
            n -= step
        end
    end
end

## The cycles until something happens that the program or the beam can see, or NEVER. A timer that is not armed does nothing when it
## underflows but wrap around, which the next advance takes care of.
func viaCyclesToEvent()
    var t = NEVER
    if viaT1Reload then
        t = 1
    elseif viaT1Armed or (viaAcr & 0x40) <> 0 then
        t = viaT1 + 1
    end
    if viaT2Armed then
        t = math.min(t, viaT2 + 1)
    end
    if viaSrLeft > 0 and ((viaAcr >> 2) & 7) == 6 then       ## shiftsOut, written out: this runs at every event
        t = math.min(t, SR_CYCLES_PER_BIT * viaSrLeft - viaSrCycles)
    end
    return t
end

## Brings the chip up to the console's clock, and says when it will next need attention.
func viaSync()
    var n = totalCycles - viaClock
    if n > 0 then
        var eventsPassed = totalCycles >= viaDue
        viaClock = totalCycles
        viaAdvance(n)
        if eventsPassed then
            viaDue = viaClock + viaCyclesToEvent()
        end
    end
end

## Up to date, and the beam told of every cycle: for a host that is about to look at the screen.
func viaCatchUp()
    viaSync()
    viaFlush()
end

## ── The registers ────────────────────────────────────────────────────────────────────────────────────────────────────────────

## Reading or writing the shift register starts a byte going out and clears its flag.
func startShift()
    clearFlags(IRQ_SR)
    viaSrCycles = 0
    viaSrLeft = shiftsOut() and 8 or 0
end

const TIMED_READ_REGS = (1 << REG_T1CL) | (1 << REG_T1CH) | (1 << REG_T2CL) | (1 << REG_T2CH) | (1 << REG_SR)

## A read needs the chip brought up to date only when an event is due (a flag may have risen) or the register is a counter or the shift
## register, whose value moves with time.
func viaRead(reg)
    if ((1 << reg) & TIMED_READ_REGS) <> 0 then
        viaTimedReads += 1
        viaSync()
    elseif totalCycles >= viaDue then
        viaSync()
    end
    switch reg
    case REG_ORB
        clearFlags(IRQ_CB1 | IRQ_CB2)
        return viaPinsB()
    case REG_ORA, REG_ORA2
        if reg == REG_ORA then
            clearFlags(IRQ_CA1 | IRQ_CA2)
        end
        return viaPinsA()
    case REG_DDRB
        return viaDdrb
    case REG_DDRA
        return viaDdra
    case REG_T1CL
        clearFlags(IRQ_T1)
        return viaT1 & 0xFF
    case REG_T1CH
        return viaT1 >> 8
    case REG_T1LL
        return viaT1Latch & 0xFF
    case REG_T1LH
        return viaT1Latch >> 8
    case REG_T2CL
        clearFlags(IRQ_T2)
        return viaT2 & 0xFF
    case REG_T2CH
        return viaT2 >> 8
    case REG_SR
        var v = viaSr
        startShift()
        viaDue = viaClock + viaCyclesToEvent()
        return v
    case REG_ACR
        return viaAcr
    case REG_PCR
        return viaPcr
    case REG_IFR
        return viaIfr | (viaIrq() and 0x80 or 0)
    else                        ## REG_IER: bit 7 always reads as 1
        return viaIer | 0x80
    end
end

const TIMER_REGS = (1 << REG_T1CH) | (1 << REG_T2CH) | (1 << REG_SR) | (1 << REG_ACR)

func viaWrite(reg, v)
    var late = totalCycles - viaClock       ## viaSync and viaFlush written out: a write is made at every few instructions of a program that draws
    if late > 0 then
        var eventsPassed = totalCycles >= viaDue
        viaClock = totalCycles
        viaAdvance(late)
        if eventsPassed then
            viaDue = viaClock + viaCyclesToEvent()
        end
    end
    if viaDebt > 0 then
        if viaTickHook <> nil then
            viaTickHook(viaDebt)
        end
        viaDebt = 0
    end
    switch reg
    case REG_ORB
        viaOrb = v
        viaIfr = viaIfr & ~(IRQ_CB1 | IRQ_CB2) & 0x7F          ## clearFlags
    case REG_ORA, REG_ORA2
        viaOra = v
        if reg == REG_ORA then
            viaIfr = viaIfr & ~(IRQ_CA1 | IRQ_CA2) & 0x7F
        end
    case REG_DDRB
        viaDdrb = v
    case REG_DDRA
        viaDdra = v
    case REG_T1CL, REG_T1LL
        viaT1Latch = (viaT1Latch & 0xFF00) | v
    case REG_T1CH, REG_T1LH     ## the high latch; T1CH also loads the counter from the latch and starts it
        viaT1Latch = (v << 8) | (viaT1Latch & 0xFF)
        clearFlags(IRQ_T1)
        if reg == REG_T1CH then
            viaT1 = viaT1Latch
            viaT1Reload = false
            viaT1Armed = true
            viaPb7 = 0
        end
    case REG_T2CL
        viaT2Latch = v
    case REG_T2CH
        viaT2 = (v << 8) | viaT2Latch
        viaT2Armed = true
        clearFlags(IRQ_T2)
    case REG_SR
        viaSr = v
        startShift()
    case REG_ACR
        viaAcr = v
    case REG_PCR
        viaPcr = v
    case REG_IFR                ## a 1 clears the flag
        clearFlags(v)
    else                        ## REG_IER: bit 7 says whether the 1s enable or disable
        if (v & 0x80) <> 0 then
            viaIer = viaIer | (v & 0x7F)
        else
            viaIer = viaIer & ~v & 0x7F
        end
    end
    if viaWriteHook <> nil and (reg <= REG_DDRA or reg == REG_ORA2) then
        viaWriteHook()
    end
    if ((1 << reg) & TIMER_REGS) <> 0 then
        viaDue = viaClock + viaCyclesToEvent()
    end
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────

## The chip as it is, with the console's clock: the cycles the beam has not been told of are handed over first (viaFlush), so that nothing is left in `viaDebt`.
func viaState()
    viaFlush()
    return {orb: viaOrb, ora: viaOra, ddrb: viaDdrb, ddra: viaDdra, t1Latch: viaT1Latch, t1: viaT1, t1Armed: viaT1Armed, t1Reload: viaT1Reload, pb7: viaPb7,
            t2Latch: viaT2Latch, t2: viaT2, t2Armed: viaT2Armed, sr: viaSr, srLeft: viaSrLeft, srCycles: viaSrCycles, cb2Out: viaCb2Out, acr: viaAcr, pcr: viaPcr,
            ifr: viaIfr, ier: viaIer, clock: viaClock, due: viaDue, inA: viaInA, inB: viaInB, total: totalCycles}
end

## The most cycles the chip can be behind the console's clock in a state that was kept: it is brought up to it at the end of every image, so a state that says more would
## make the first image after it run the chip for as long as the state asks.
const VIA_MAX_LAG = 1 << 20

## Whether the chip's state `via` and the sound chip's state `psg` (given with it by a machine that has both) are in step: the sound chip is run up to the console's clock at the
## end of every image, so it is never further behind than one image.
func viaPsgInStep(via, psg)
    return via.total - psg.clock >= 0 and via.total - psg.clock <= VIA_MAX_LAG
end

## Whether `s` is what `viaState` gives, as far as a program can tell: every field there and in its range, and the clocks in step with each other.
func viaStateValid(s)
    return isShaped(s, ["t1Armed", "t1Reload", "t2Armed"],
        {orb: [0, 255], ora: [0, 255], ddrb: [0, 255], ddra: [0, 255], t1Latch: [0, 0xFFFF], t1: [-0x10000, 0xFFFF], pb7: [0, 1], t2Latch: [0, 255],
         t2: [-0x10000, 0xFFFF], sr: [0, 255], srLeft: [0, 8], srCycles: [0, SR_CYCLES_PER_BIT], cb2Out: [0, 1], acr: [0, 255], pcr: [0, 255], ifr: [0, 255], ier: [0, 127],
         clock: [0, NEVER], due: [0, NEVER], inA: [0, 255], inB: [0, 255], total: [0, NEVER]}, {})
        and s.total - s.clock >= 0 and s.total - s.clock <= VIA_MAX_LAG and s.due >= s.clock
end

## Puts the chip back as `viaState` gave it (valid: `viaStateValid`).
func viaRestore(s)
    viaOrb = s.orb
    viaOra = s.ora
    viaDdrb = s.ddrb
    viaDdra = s.ddra
    viaT1Latch = s.t1Latch
    viaT1 = s.t1
    viaT1Armed = s.t1Armed
    viaT1Reload = s.t1Reload
    viaPb7 = s.pb7
    viaT2Latch = s.t2Latch
    viaT2 = s.t2
    viaT2Armed = s.t2Armed
    viaSr = s.sr
    viaSrLeft = s.srLeft
    viaSrCycles = s.srCycles
    viaCb2Out = s.cb2Out
    viaAcr = s.acr
    viaPcr = s.pcr
    viaIfr = s.ifr
    viaIer = s.ier
    viaClock = s.clock
    viaDue = s.due
    viaInA = s.inA
    viaInB = s.inB
    totalCycles = s.total
    viaDebt = 0
end
