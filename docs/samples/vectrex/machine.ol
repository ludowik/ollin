## The console as a whole: the processor, the VIA, the beam and the controls, reset together, with one hook on the VIA's ports that
## tells each of the parts that something was written to them.

import "cpu.ol"
import "beam.ol"
import "controls.ol"

func portWritten()
    beamMux()
    controlsPortWritten()
end

func machineReset()
    cpuReset()
    beamReset()
    controlsReset()
    viaWriteHook = portWritten
end
