## The console as a whole: the memory, the processor, the VIA, the beam and the controls, reset together, with the two hooks of the VIA
## wired to the parts that watch it. The order of the resets matters: the bus clears the RAM and resets the VIA, which also zeroes the
## clock the processor and the beam count on, and the controls read the VIA's pins when they reset.

import "cpu.ol"
import "beam.ol"
import "controls.ol"

const CPU_HZ = 1500000
const SPEAKER_CUT_HZ = 90       ## 1 / (2 pi * 8 ohms * 220 uF), the capacitor of the power board that couples the speaker

## What a write to a port tells the parts that watch the pins. The beam samples the DAC before the sound chip drives port A, so it is told first.
func portWritten()
    var b = viaPinsB()
    var a = viaPinsA()
    if (b & 1) == 0 then                    ## the mux is enabled
        beamMuxPins(b, a)
    end
    controlsPins(b, a)
end

viaTickHook = beamRun
viaWriteHook = portWritten
psgSetClock(CPU_HZ, SPEAKER_CUT_HZ)

func machineReset()
    busReset()
    cpuReset()
    beamReset()
    psgReset()
    controlsReset()
end

## Runs the console until at least `budget` cycles have gone by, and the sound chip up to the same time; returns the cycles actually run.
func machineRun(budget)
    var cycles = cpuRun(budget)
    psgRun(totalCycles)
    return cycles
end

## The state, for a snapshot of the machine

## The console as it is: the processor, the VIA (with the clock), the sound chip, the beam and the RAM. The cartridge and the system ROM are not part of it,
## and neither is what the player holds: the controls are read again at the next image.
func machineState()
    return {cpu: cpuState(), via: viaState(), psg: psgState(), beam: beamState(), ram: blockOf(mem, RAM_BASE + 1, RAM_SIZE)}
end

func machineStateValid(s)
    return typeof(s) == "map" and cpuStateValid(s.cpu) and viaStateValid(s.via) and psgStateValid(s.psg) and beamStateValid(s.beam) and isBytes(s.ram, RAM_SIZE)
        and psgInStep(s.psg, s.via.total)
end

## Puts the console back as `machineState` gave it (valid: `machineStateValid`), on the cartridge that is in the slot.
func machineRestore(s)
    mem.overwrite(RAM_BASE + 1, s.ram)
    cpuRestore(s.cpu)
    viaRestore(s.via)
    psgRestore(s.psg)
    beamRestore(s.beam)
end
