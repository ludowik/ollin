## The Oric Atmos as a whole: the 6502, the memory, the 6522 VIA at 0300, the sound chip on the VIA's port A, and the keyboard. The processor
## moves the console's clock (totalCycles); the VIA, which is not moved cycle by cycle (../lib/via6522.ol), is brought up to it when it has
## something due or is touched. Nothing here draws: the video (ula.ol) reads the memory.
##
## The wiring, as the Atmos has it:
##  - the VIA's port A is the sound chip's data bus. CA2 is its BC1 and CB2 its BDIR (the levels the PCR gives them, in its manual output
##    modes), which makes the four states of ../lib/psg.ol: 3 latch a register number, 2 write, 1 read, 0 nothing.
##  - the keyboard is a matrix of 8 rows and 8 columns. The row is the three low bits of the VIA's port B; the column mask is register 14 of
##    the sound chip, which the program writes through port A (a 0 selects a column); and PB3 reads 1 when a pressed key is at the crossing of
##    the row and one of the selected columns. Register 14 is an output only when bit 6 of the mixer (register 7) says so; otherwise PB3 reads 0.
##  - the IRQ line of the processor is the VIA's: the BASIC ROM sets the timer T1 to fire every 10 ms and scans the keyboard in the handler.

import "../lib/via6522.ol"
import "../lib/psg.ol"
import "cpu6502.ol"
import "disk.ol"
import "../lib/keymatrix.ol"

const CPU_HZ = 1000000
const FRAME_CYCLES = 20000      ## 50 images a second
const AY_CUT_HZ = 20            ## the cut of the capacitor that couples the sound: not known for the Oric, chosen low so as to remove only the constant

func keyLine()
    return (keyRows[(viaPinsB() & 7) + 1] & ~psgRegs[PSG_REG_PORT_A + 1] & 0xFF) <> 0 and (psgRegs[PSG_REG_MIXER + 1] & 0x40) <> 0
end

## PB3 follows the keyboard: worked out again after a write to the chip and before a read of port B, since a key can go down in between.
func updateKeyLine()
    if keyLine() then
        viaInB = viaInB | 0x08
    else
        viaInB = viaInB & ~0x08 & 0xFF
    end
end

const PSG_READS = 1              ## the bus state in which the sound chip puts a register on port A
const PORT_FREE = 0xFF           ## what the lines of port A read when nothing drives them: a program that looks for a joystick there takes a 0 for one

## What the ports of the VIA are driving, worked out again after every write to the chip: the sound chip's bus state from CA2 and CB2, and
## the keyboard on PB3.
func portsChanged()
    var state = viaCb2() * 2 + viaCa2()
    var onBus = psgBusStep(state, viaPinsA(), 0, totalCycles)
    if onBus <> nil then
        viaInA = onBus
    elseif state <> PSG_READS then
        viaInA = PORT_FREE
    end
    updateKeyLine()
end

## The VIA is at 0300-030F and nothing else answers in the page: the rest is for expansions, and a program that probes it (for a disk controller) gets the open bus.
const VIA_END = 0x0310
const OPEN_BUS = 0xFF

func updateIrq()
    irqLine = viaIrq() or diskIrq
end

func ioReadVia(a)
    if a >= VIA_END then
        if diskBytes == nil then
            return OPEN_BUS
        end
        var got = diskRead(a)
        updateIrq()
        return got
    end
    if (a & 0xF) == 0 then
        updateKeyLine()
    end
    var v = viaRead(a & 0xF)
    updateIrq()
    return v
end

func ioWriteVia(a, v)
    if a >= VIA_END then
        if diskBytes <> nil then
            diskWrite(a, v)
            updateIrq()
        end
        return
    end
    viaWrite(a & 0xF, v)
    portsChanged()
    updateIrq()
end

## The wait for a key is in the ROM: with the RAM in its place there is none.
func watchBanks()
    if basicShown() then
        findKeyWait()
    else
        watchPc = -1
    end
end

## The machine as it is at power-on, with the ROM and the sound chip's clock. The RAM is cleared.
func machineReset()
    busMapAtmos()
    if diskBytes <> nil then
        makeBanks(driveRom())
    end
    diskReset()
    diskHook = func(basic, drive)
        showBanks(basic, drive)
        watchBanks()
    end
    busClearRam()
    ioRead = ioReadVia
    ioWrite = ioWriteVia
    viaReset()
    viaInA = PORT_FREE
    viaInB = 0
    viaTickHook = nil
    viaWriteHook = nil
    psgSetClock(CPU_HZ, AY_CUT_HZ)
    psgReset()
    cpuReset()
    clearKeys()
    fastCpu = fastPaths
    findKeyWait()
end

## ── The wait for a key ──────────────────────────────────────────────────────────────────────────────────────────────────────

## At the BASIC prompt, and in any program that asks the ROM for a key, the processor spends its time in one loop of the ROM: JSR to the vector in page 2 (which
## is a JMP to the routine at EB78), which loads the key flag at 02DF and returns when it is clear, and a BPL that goes round again. Nothing in it changes anything
## but the stack bytes the JSR writes (the same ones every time) and A, which is reloaded from the flag, so a round is the same as the one before until an
## interrupt arrives, and the interrupt handler is what sets the flag. `keyWaitRun` does the rounds that fit before the next event of the VIA in one go, which is
## all that a machine waiting for a key does; the exact moment of the interrupt is still found by the instructions that follow.
const KEY_WAIT_PC = 0xC5E8
const KEY_WAIT_ROUND = 25       ## cycles of a round: JSR 6, JMP 3, LDA 4, BPL 3, RTS 6, BPL 3
const KEY_FLAG = 0x02DF

global fastPaths = true         ## the wait for a key is done in one go and `cpuRun` does the common instructions itself; false runs every instruction by `execute`, which the tests compare with

func findKeyWait()
    watchPc = -1
    if not fastPaths then
        return
    end
    var at = KEY_WAIT_PC
    var code = [0x20, 0x3B, 0x02, 0x10, 0xFB]
    for i = 1, #code do
        if mem[at + i] <> code[i] then
            return
        end
    end
    var routine = [0xAD, 0xDF, 0x02, 0x10, 0x0B]
    for i = 1, #routine do
        if mem[0xEB78 + i] <> routine[i] then
            return
        end
    end
    if mem[0xEB88 + 1] <> 0x60 then
        return
    end
    watchPc = KEY_WAIT_PC
end

## The cycles of the rounds of the wait that can be done before `limit` or the next event of the VIA, and what they leave behind (what the last of them would have
## left: A, N and Z, and the two bytes of the return address on the stack), or 0 when the processor is not in the wait, the vector has been changed or a key is there.
func keyWaitRun(limit)
    if mem[0x23B + 1] <> 0x4C or mem[0x23C + 1] <> 0x78 or mem[0x23D + 1] <> 0xEB or mem[KEY_FLAG + 1] >= 0x80 then
        return 0
    end
    var room = limit
    if viaDue < room then
        room = viaDue
    end
    var rounds = (room - totalCycles - 1) // KEY_WAIT_ROUND
    if rounds < 1 then
        return 0
    end
    mem[0x100 + regS + 1] = 0xC5
    mem[0x100 + ((regS - 1) & 0xFF) + 1] = 0xEA
    regA = mem[KEY_FLAG + 1]
    fN = 0
    fZ = regA == 0 and 1 or 0
    return rounds * KEY_WAIT_ROUND
end

func catchUpVia()
    viaSync()
    updateIrq()
end

## Runs instructions until at least `budget` cycles have gone by; returns the cycles actually run.
func machineRun(budget)
    var start = totalCycles
    var limit = start + budget
    while totalCycles < limit do
        if nmiPending or (irqLine and fI == 0) then
            totalCycles += step()
        else
            if regPC == watchPc then
                totalCycles += keyWaitRun(limit)
            end
            cpuRun(limit)
        end
        if totalCycles >= extraDue then
            diskSync()
            updateIrq()
        end
        if totalCycles >= viaDue then
            catchUpVia()
        end
    end
    catchUpVia()
    psgRun(totalCycles)
    return totalCycles - start
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────

## The machine as it is: the processor, the VIA (with the clock), the sound chip and the RAM. With a drive, its controller and the RAM under the
## ROM too. The ROM is not part of it, and neither are the keys, which are read again.
func machineState()
    return {cpu: cpuState(), via: viaState(), psg: psgState(), ram: memCopy(0, ROM_BASE), disk: diskBytes <> nil and diskState() or nil}
end

func machineStateValid(s)
    return typeof(s) == "map" and cpuStateValid(s.cpu) and viaStateValid(s.via) and psgStateValid(s.psg) and isBytes(s.ram, ROM_BASE)
        and viaPsgInStep(s.via, s.psg) and (diskBytes == nil and s.disk == nil or diskBytes <> nil and diskStateValid(s.disk))
end

## Puts the machine back as `machineState` gave it (valid: `machineStateValid`), with the ROM it has.
func machineRestore(s)
    mem.overwrite(1, s.ram)
    if diskBytes <> nil then
        diskRestore(s.disk)
    end
    cpuRestore(s.cpu)
    viaRestore(s.via)
    psgRestore(s.psg)
    updateIrq()
    clearKeys()
    watchBanks()
end
