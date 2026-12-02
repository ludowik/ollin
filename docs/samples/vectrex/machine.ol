## The console as a whole: the memory, the processor, the VIA, the beam and the controls, reset together, with the two hooks of the VIA
## wired to the parts that watch it. The order of the resets matters: the bus clears the RAM and resets the VIA, which also zeroes the
## clock the processor and the beam count on, and the controls read the VIA's pins when they reset.

import "cpu.ol"
import "beam.ol"
import "controls.ol"

## What a write to a port tells the parts that watch the pins. The beam samples the DAC before the sound chip drives port A, so it is told first.
func portWritten()
    var b = viaPinsB()
    var a = viaPinsA()
    beamMuxPins(b, a)
    controlsPins(b, a)
end

func machineReset()
    busReset()
    cpuReset()
    beamReset()
    psgReset()
    controlsReset()
    viaTickHook = beamRun
    viaWriteHook = portWritten
end
