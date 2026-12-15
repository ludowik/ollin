## Blargg's cpu_instrs, the first eight of its eleven tests (the ROMs say "Passed" on the serial port): every opcode of the processor, as a real chip answers it.
## The tests are split over three files so that they run side by side.

import "machine.ol"
import "roms_testlib.ol"

for name in ["01-special", "02-interrupts", "03-op-sp-hl", "04-op-r-imm", "05-op-rp", "06-ld-r-r", "07-jr-jp-call-ret-rst", "08-misc-instrs"] do
    checkBlargg("cpu-instrs-{name}.gb", 400)
end
