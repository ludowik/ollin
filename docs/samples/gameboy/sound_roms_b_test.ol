## Blargg's dmg_sound, the tests of the registers (what they read as, what a power cycle does to them) and of the sweep and the length counter with it.

import "machine.ol"
import "roms_testlib.ol"

for name in ["01-registers", "04-sweep", "05-sweep-details", "06-overflow-on-trigger", "07-len-sweep-period-sync", "08-len-ctr-during-power", "11-regs-after-power"] do
    checkBlarggRam("dmg-sound-{name}.gb", 400)
end
