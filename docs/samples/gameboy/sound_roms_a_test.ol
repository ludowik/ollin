## Blargg's dmg_sound, the two longest tests of the sound chip (the length counters, and what a trigger does): the ROM leaves its verdict in the RAM of its cartridge.
## Tests 9, 10 and 12 (the wave RAM while the wave voice plays) are not run: they ask for a read or a write at the very T-state the voice reads its byte, which the chip,
## run in samples, does not give.

import "machine.ol"
import "roms_testlib.ol"

checkBlarggRam("dmg-sound-02-len-ctr.gb", 1000)
checkBlarggRam("dmg-sound-03-trigger.gb", 1500)
