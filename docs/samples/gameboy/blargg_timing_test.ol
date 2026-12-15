## Blargg's cpu_instrs test 11 (the operations on (HL)), and the two timing tests: instr_timing (how many cycles each instruction takes) and mem_timing (when, in them,
## the memory is read and written).

import "machine.ol"
import "roms_testlib.ol"

checkBlargg("cpu-instrs-11-op-a-hl.gb", 1500)
checkBlargg("instr-timing.gb", 300)
checkBlargg("mem-timing.gb", 300)
