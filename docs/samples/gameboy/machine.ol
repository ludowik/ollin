## The Game Boy: the processor, the bus and the chips put together, and the clock that runs them. The processor sets the pace; the chips (the video chip, the timers, the serial port)
## are lazy, that is brought up to a moment only when something needs them: an access of the processor that touches them (`busSync`, called by the bus at the exact cycle of the
## access) or the start of an instruction, when the interrupt requests they raised must be there to be seen (`syncTo`, when the time of the next event of any chip has been reached).
## A halted processor goes straight to that next event, and so does a loop that only waits (`skipWait`).
##
## Time is the T-state, 4194304 a second; `clockT` is the time at which the instruction being run began, and the machine keeps no other clock.

import "../lib/sm83.ol"
import "../lib/gbapu.ol"
import "bus.ol"

const FRAME_T = FRAME_LINES * LINE_DOTS
const NEVER = 1 << 60
const SERIAL_KEEP = 4096         ## what the game sent is kept to this many characters (the test ROMs write a few lines)

## The inputs: bit 0-3 right, left, up, down; bit 4-7 A, B, select, start.
const PAD_RIGHT = 1
const PAD_LEFT = 2
const PAD_UP = 4
const PAD_DOWN = 8
const PAD_A = 16
const PAD_B = 32
const PAD_SELECT = 64
const PAD_START = 128

global nextEvt = 0              ## the time of the next event of a chip (0: look again)

const NO_REGS = -1              ## no registers pack into it: the low four bits of F are 0

## The loop being watched, with `waitPC` (bus.ol): what the last of its turns ended with.
global waitT = 0
global waitEvt = 0              ## the next event of a chip, which has not come while this has not changed
global waitChip = false         ## whether an access has brought the chips up to date since
global waitRegs = NO_REGS
global waitSP = 0

global padSelect = 0x30         ## what the game wrote to FF00: bit 4 clear picks the directions, bit 5 the buttons
global padHeld = 0

global sysCnt = 0               ## the 16-bit counter whose top byte is DIV, as it is at `timerT`
global timerT = 0
global tima = 0
global tma = 0
global tac = 0
global timaPending = 0          ## the time at which TIMA, which overflowed and reads 0 until then, is reloaded and the request made
global reloadT = -100           ## the time of the last reload: a write to TIMA in that machine cycle is lost, one to TMA goes to TIMA too

global sb = 0
global sc = 0
global serialEnd = 0            ## the time at which the byte being sent is out, 0 when none is
global serialText = ""          ## what the game sent: the test ROMs print their result there


const TIMER_BITS = [9, 3, 5, 7]

## ── The timers ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func timerBit()
    return TIMER_BITS[(tac & 3) + 1]
end

## Whether the signal TIMA counts the falling edges of is high: the selected bit of the counter, if the timer is on.
func timerSignal()
    return (tac & 4) <> 0 and ((sysCnt >> timerBit()) & 1) == 1
end

func timaOverflow(t)
    tima = 0
    timaPending = t + 4
end

func timaCount(t)
    if timaPending == 0 then
        tima += 1
        if tima == 256 then
            timaOverflow(t)
        end
    end
end

func timerAdvance(t)
    while timerT < t do
        if timaPending <> 0 then
            var to = math.min(t, timaPending)
            sysCnt = (sysCnt + to - timerT) & 0xFFFF
            timerT = to
            if to == timaPending then
                tima = tma
                regIF = regIF | 4
                timaPending = 0
                reloadT = to
            end
        elseif (tac & 4) == 0 then
            sysCnt = (sysCnt + t - timerT) & 0xFFFF
            timerT = t
        else
            var b = timerBit() + 1
            var dt = t - timerT
            var edges = ((sysCnt + dt) >> b) - (sysCnt >> b)
            var need = 256 - tima
            if edges < need then
                tima += edges
                sysCnt = (sysCnt + dt) & 0xFFFF
                timerT = t
            else
                var target = ((sysCnt >> b) + need) << b
                timerT += target - sysCnt
                sysCnt = target & 0xFFFF
                timaOverflow(timerT)
            end
        end
    end
end

func timerNext()
    if timaPending <> 0 then
        return timaPending
    end
    if (tac & 4) == 0 then
        return NEVER
    end
    var b = timerBit() + 1
    var target = ((sysCnt >> b) + 256 - tima) << b
    return timerT + target - sysCnt + 4
end

## ── The serial port: nothing is plugged in, so a byte sent by the internal clock comes back as 0xFF after 8 bits of 512 T-states ──────────────

func serialAdvance(t)
    if serialEnd <> 0 and t >= serialEnd then
        serialText += string.fromCode(sb)
        if #serialText > SERIAL_KEEP then
            serialText = string.substr(serialText, #serialText - SERIAL_KEEP // 2 + 1, SERIAL_KEEP // 2)
        end
        sb = 0xFF
        sc = sc & 0x7F
        serialEnd = 0
        regIF = regIF | 8
    end
end

## ── The joypad ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The low nibble FF00 reads: a pressed key of a selected group reads 0.
func padNibble()
    var n = 0x0F
    if (padSelect & 0x10) == 0 then
        n = n & ((padHeld & 0x0F) ~ 0x0F)
    end
    if (padSelect & 0x20) == 0 then
        n = n & (((padHeld >> 4) & 0x0F) ~ 0x0F)
    end
    return n
end

## A line that falls (a key goes down in a group the game reads) raises the joypad request.
func padChanged(before)
    if (before & (padNibble() ~ 0x0F)) <> 0 then
        regIF = regIF | 16
    end
end

## The keys held now (see the PAD_ bits). Opposite directions cannot be held on the console, and the game does not get them.
func machineButtons(mask)
    if (mask & (PAD_LEFT | PAD_RIGHT)) == (PAD_LEFT | PAD_RIGHT) then
        mask = mask & ~(PAD_LEFT | PAD_RIGHT)
    end
    if (mask & (PAD_UP | PAD_DOWN)) == (PAD_UP | PAD_DOWN) then
        mask = mask & ~(PAD_UP | PAD_DOWN)
    end
    var before = padNibble()
    padHeld = mask & 0xFF
    padChanged(before)
end

## ── The registers FF00-FF7F ──────────────────────────────────────────────────────────────────────────────────────────────────────

## What changes between two events (DIV, TIMA, the sound chip) ends the watch of a loop: the next turn may read something else.
func machineIoRead(a)
    if a >= 0xFF40 and a <= 0xFF4B then
        if a == 0xFF46 then
            return dmaReg
        end
        return ppuRead(a)
    end
    if a >= 0xFF10 and a < 0xFF40 then
        waitPC = -1
        apuRun(clockT + cpuT)
        return apuRead(a)
    end
    switch a
    case 0xFF00
        return 0xC0 | (padSelect & 0x30) | padNibble()
    case 0xFF01
        return sb
    case 0xFF02
        return sc | 0x7E
    case 0xFF04
        waitPC = -1
        return sysCnt >> 8
    case 0xFF05
        waitPC = -1
        return tima
    case 0xFF06
        return tma
    case 0xFF07
        return tac | 0xF8
    case 0xFF0F
        return regIF | 0xE0
    end
    return 0xFF
end

func machineIoWrite(a, v)
    var t = clockT + cpuT
    if a >= 0xFF40 and a <= 0xFF4B then
        if a == 0xFF46 then
            dmaStart(v, t)
        else
            ppuWrite(a, v, t)
        end
    elseif a >= 0xFF10 and a < 0xFF40 then
        apuRun(t)
        apuWrite(a, v)
    else
        switch a
        case 0xFF00
            var before = padNibble()
            padSelect = v & 0x30
            padChanged(before)
        case 0xFF01
            sb = v
        case 0xFF02
            sc = v
            if (v & 0x81) == 0x81 then
                serialEnd = t + (512 - (sysCnt & 511)) + 7 * 512
            else
                serialEnd = 0
            end
        case 0xFF04
            if timerSignal() then
                timaCount(t)
            end
            sysCnt = 0
        case 0xFF05
            if t >= reloadT + 4 then
                timaPending = 0
                tima = v
            end
        case 0xFF06
            tma = v
            if t < reloadT + 4 then
                tima = v
            end
        case 0xFF07
            var was = timerSignal()
            tac = v & 7
            if was and not timerSignal() then
                timaCount(t)
            end
        case 0xFF0F
            regIF = v & 0x1F
        end
    end
    nextEvt = 0
end

## ── The clock of the chips ────────────────────────────────────────────────────────────────────────────────────────────────────

func nextEvent()
    var n = timerNext()
    if serialEnd <> 0 and serialEnd < n then
        n = serialEnd
    end
    if ppuOn then
        var p = lineT + phaseDot()
        if p < n then
            n = p
        end
    end
    return n
end

## Brings every chip up to the time `t`.
func syncTo(t)
    ppuAdvance(t)
    timerAdvance(t)
    serialAdvance(t)
    if dmaUntil <> 0 and t >= dmaUntil then
        dmaUntil = 0
    end
    nextEvt = nextEvent()
end

func machineSync()
    waitChip = true
    var f = frames
    syncTo(clockT + cpuT)
    if frames <> f then
        nextEvt = 0             ## the frame ended in the middle of an instruction: `runLoop` has to look
    end
end

## ── Power on ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The console as the boot ROM leaves it, with the cartridge `bytes` loaded (a refused cartridge raises the error of `cartLoad`).
func machineReset(bytes)
    cartLoad(bytes)
    busReset()
    cpuReset()
    ppuReset(0)
    regIF = 0x01
    apuReset()
    apuBoot()
    padSelect = 0
    padHeld = 0
    sysCnt = 0xABCC
    timerT = 0
    tima = 0
    tma = 0
    tac = 0
    timaPending = 0
    sb = 0
    sc = 0x7E
    serialEnd = 0
    serialText = ""
    dmaReg = 0xFF
    reloadT = -100
    busSync = machineSync
    ioRead = machineIoRead
    ioWrite = machineIoWrite
    nextEvt = 0
end

## ── Running ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A game that waits without HALT turns in a loop until an interrupt changes a byte or a chip a register. A turn that began and ended with the same registers, wrote nothing, read
## nothing that moves by itself and met no event (or asked nothing of a chip: only an interrupt can reach it then, and it writes) will be followed by the same turn until the next
## event: the clock is moved by as many whole turns as fit before it and before `stop`. A transfer into sprite memory closes and opens the memory under the loop: no watch then.
func skipWait(stop)
    if dmaUntil <> 0 then
        waitPC = -1
        return
    end
    if waitPC <> regPC then
        waitPC = regPC
        waitRegs = NO_REGS
        return
    end
    var regs = packedRegs()
    if waitRegs == regs and waitSP == regSP and (waitEvt == nextEvt or not waitChip) then
        var turn = clockT - waitT
        var turns = (math.min(stop, nextEvt) - clockT) // turn
        if turns > 0 then
            clockT += turns * turn
        end
    else
        waitRegs = regs
        waitSP = regSP
        waitEvt = nextEvt
        waitChip = false
    end
    waitT = clockT
end

## Runs instructions until the time `limit`, or, with `stopAtFrame`, until the video chip has finished a frame (or a frame's time has passed with the screen off).
func runLoop(limit, stopAtFrame)
    var f = frames
    var start = clockT
    var stop = limit
    waitPC = -1
    nextEvt = 0
    while clockT < stop do
        ## A frame ends, and the screen goes off or on, at an event or at a write to a register, which both lead here before the next instruction.
        if clockT >= nextEvt then
            syncTo(clockT)
            if stopAtFrame then
                if frames <> f then
                    break
                end
                stop = ppuOn and limit or math.min(limit, start + FRAME_T)
            end
        end
        clockT += step()
        if jumpedBack then
            jumpedBack = false
            skipWait(stop)
        end
        if haltedFlag and (regIF & regIE & 0x1F) == 0 then
            clockT += math.max(0, ((math.min(stop, nextEvt) - clockT + 3) >> 2) << 2)
        end
    end
end

## Runs `budget` T-states, or a little more (the instruction that crosses the end is finished); returns what it ran.
func machineRun(budget)
    var start = clockT
    runLoop(start + budget, false)
    return clockT - start
end

## Runs `budget` T-states like `machineRun`, calling `shown()` when a frame of the video chip is complete, while its picture (`lcd`) is whole: the host draws it then, whatever
## the end of its own image falls on. A frame that another completes within the same budget is not shown, since it would be drawn over before anyone saw it.
func machineRunShowing(budget, shown)
    var start = clockT
    var stop = start + budget
    while clockT < stop do
        var f = frames
        runLoop(stop, true)
        if frames <> f and stop - clockT < FRAME_T then
            shown()
        end
    end
    return clockT - start
end

## Runs up to the end of a frame of the video chip (or the time of one with the screen off); returns what it ran.
func machineFrame()
    var start = clockT
    runLoop(start + 2 * FRAME_T, true)
    return clockT - start
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────
## The console as it is: the processor, the video chip, the circuit of the cartridge with its RAM, the work and high RAM, the timers, the serial port and the transfer into sprite
## memory. The ROM is not part of it (the same cartridge is loaded again), nor are the keys (what is held is what the player holds now), nor the picture drawn so far.

## Runs on until the video chip is not in the middle of a line (at most the length of mode 3), which is where its state can be kept.
func machineSettle()
    syncTo(clockT)
    while not ppuSteady() do
        clockT += step()
        syncTo(clockT)
    end
    apuRun(clockT)
end

func machineState()
    machineSettle()
    return {cpu: cpuState(), ppu: ppuState(), cart: cartState(), wram: wram.copy(), hram: hram.copy(), apu: apuState(), select: padSelect, sys: sysCnt, timerT: timerT, tima: tima, tma: tma,
        tac: tac, pending: timaPending, reload: reloadT, sb: sb, sc: sc, serialEnd: serialEnd, text: serialText, dma: dmaReg, dmaFrom: dmaFrom, dmaUntil: dmaUntil, clock: clockT}
end

## The times of a state are tied to its clock: the chips were brought up to it when it was made, so each is within one event of it, and a state that says otherwise would
## make the first sync replay what never happened.
func machineStateValid(s)
    if not isShaped(s, [], {select: [0, 0x30], sys: [0, 0xFFFF], tima: [0, 255], tma: [0, 255], tac: [0, 7], sb: [0, 255], sc: [0, 255], dma: [0, 255], timerT: [0, NEVER], pending: [0, NEVER],
        reload: [-100, NEVER], serialEnd: [0, NEVER], dmaFrom: [0, NEVER], dmaUntil: [0, NEVER], clock: [0, NEVER]}, {}) or typeof(s.text) <> "string" or #s.text > SERIAL_KEEP then
        return false
    end
    if not (cpuStateValid(s.cpu) and ppuStateValid(s.ppu) and cartStateValid(s.cart) and apuStateValid(s.apu) and isBytes(s.wram, 0x2000) and isBytes(s.hram, 0x7F)) then
        return false
    end
    var c = s.clock
    if s.timerT <> c or (s.pending <> 0 and (s.pending <= c or s.pending > c + 4)) or s.reload > c or (s.serialEnd <> 0 and (s.serialEnd <= c or s.serialEnd > c + 4096))
        or (s.dmaUntil <> 0 and (s.dmaUntil <= c or s.dmaUntil > c + 700 or s.dmaFrom > s.dmaUntil)) or s.apu.clock > c or c - s.apu.clock > 4 * APU_CYCLES_PER_SAMPLE then
        return false
    end
    return not s.ppu.on or (s.ppu.lineT <= c and c - s.ppu.lineT < LINE_DOTS + 4)
end

## Puts the console back as `machineState` gave it (valid: `machineStateValid`, for the cartridge that is loaded).
func machineRestore(s)
    cpuRestore(s.cpu)
    ppuRestore(s.ppu)
    cartRestore(s.cart)
    wram.overwrite(1, s.wram)
    hram.overwrite(1, s.hram)
    apuRestore(s.apu)
    padSelect = s.select
    sysCnt = s.sys
    timerT = s.timerT
    tima = s.tima
    tma = s.tma
    tac = s.tac
    timaPending = s.pending
    sb = s.sb
    sc = s.sc
    serialEnd = s.serialEnd
    serialText = s.text
    reloadT = s.reload
    dmaReg = s.dma
    dmaFrom = s.dmaFrom
    dmaUntil = s.dmaUntil
    clockT = s.clock
end

## ── The sound ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## Once a frame: the sound made up to now goes to `stream` (an engine `sound.stream` at APU_RATE).
func machineAudio(stream)
    apuRun(clockT)
    apuFeed(stream)
end

## Once a frame, when the sound is not wanted (the machine runs faster than it plays): the chip goes on, and what it made is dropped.
func machineSilence()
    apuRun(clockT)
    apuDiscard()
end
