## Blargg's cpu_instrs, tests 9 and 10 (the register-to-register operations and the bit operations): the longest, run apart from the others.

import "machine.ol"
import "roms_testlib.ol"

checkBlargg("cpu-instrs-09-op-r-r.gb", 1200)
checkBlargg("cpu-instrs-10-bit-ops.gb", 1500)
