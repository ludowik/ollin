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

const CPU_HZ = 1000000
const FRAME_CYCLES = 20000      ## 50 images a second
const AY_CUT_HZ = 20            ## the cut of the capacitor that couples the sound: not known for the Oric, chosen low so as to remove only the constant

global keyRows = [0].repeat(8)      ## the pressed keys: bit c of keyRows[r + 1] is the key at row r, column c

func clearKeys()
    keyRows = [0].repeat(8)
end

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

## What the ports of the VIA are driving, worked out again after every write to the chip: the sound chip's bus state from CA2 and CB2, and
## the keyboard on PB3.
func portsChanged()
    var state = viaCb2() * 2 + viaCa2()
    var onBus = psgBusStep(state, viaPinsA(), 0, totalCycles)
    if onBus <> nil then
        viaInA = onBus
    end
    updateKeyLine()
end

func ioReadVia(a)
    if (a & 0xF) == 0 then
        updateKeyLine()
    end
    var v = viaRead(a & 0xF)
    irqLine = viaIrq()
    return v
end

func ioWriteVia(a, v)
    viaWrite(a & 0xF, v)
    portsChanged()
    irqLine = viaIrq()
end

## The machine as it is at power-on, with the ROM and the sound chip's clock. The RAM is cleared.
func machineReset()
    busMapAtmos()
    busClearRam()
    ioRead = ioReadVia
    ioWrite = ioWriteVia
    viaReset()
    viaInA = 0
    viaInB = 0
    viaTickHook = nil
    viaWriteHook = nil
    psgSetClock(CPU_HZ, AY_CUT_HZ)
    psgReset()
    cpuReset()
    clearKeys()
end

func catchUpVia()
    viaSync()
    irqLine = viaIrq()
end

## Runs instructions until at least `budget` cycles have gone by; returns the cycles actually run.
func machineRun(budget)
    var start = totalCycles
    var limit = start + budget
    while totalCycles < limit do
        if nmiPending or (irqLine and fI == 0) then
            totalCycles += step()
        else
            totalCycles += execute()
        end
        if totalCycles >= viaDue then
            catchUpVia()
        end
    end
    catchUpVia()
    psgRun(totalCycles)
    return totalCycles - start
end
