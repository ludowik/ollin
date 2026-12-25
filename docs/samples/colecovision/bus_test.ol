## The memory bus of the ColecoVision (colecovision/bus.ol): the map of the console.

import "bus.ol"
import "../lib/z80_times.ol"
import "../lib/z80.ol"
import "../lib/emu_testlib.ol"

const BIOS = [1].repeat(BIOS_SIZE)
loadBios(BIOS)
busClearRam()
check("the BIOS is at 0", read8(0), 1)
check("and ends at 1FFF", read8(0x1FFF), 1)
write8(0x0100, 99)
check("a write to the BIOS goes nowhere", read8(0x0100), 1)
check("the expansion port reads 0xFF: nothing drives the bus", read8(0x2000) + read8(0x5FFF), 0x1FE)
check("the 1 KB of RAM is 7000-73FF: it starts clear", read8(0x7000), 0)
write8(0x7000, 0x5A)
check("a write to the RAM is read back", read8(0x7000), 0x5A)
check("and is repeated eight times over 6000-7FFF, 1 KB apart", read8(0x6000) + read8(0x6400) + read8(0x6800) + read8(0x6C00) + read8(0x7400) + read8(0x7800) + read8(0x7C00), 7 * 0x5A)
write8(0x7C05, 7)
check("whichever copy it is written through", read8(0x6005), 7)
write8(0x8000, 1)
check("the cartridge window is a ROM: a write does not change it", read8(0x8000), 0xFF)
write16(0x7100, 0xBEEF)
check("a word is two bytes, the low first", read8(0x7100) + read8(0x7101) * 256, 0xBEEF)
check("read16 gives it back", read16(0x7100), 0xBEEF)
check("an address wraps at 64 KB", read8(0x17100), 0xEF)

loadCart([0xAA, 0x55, 3])
check("a cartridge is at 8000", read8(0x8000) * 256 + read8(0x8001), 0xAA55)
check("its third byte", read8(0x8002), 3)
check("and what it does not fill is not driven", read8(0x8003), 0xFF)
check("up to the end of the window", read8(0xFFFF), 0xFF)
loadCart([7])
check("a second cartridge replaces the first whole", read8(0x8001), 0xFF)
loadCart(nil)
check("no cartridge: nothing at 8000", read8(0x8000), 0xFF)
check("a cartridge of more than 32 KB is refused", failure(func() loadCart([0].repeat(0x8001)) end), "a cartridge is at most 32768 bytes, not 32769")
check("a BIOS that is not 8 KB is refused", failure(func() loadBios([0]) end), "the BIOS is 8192 bytes, not 1")
busClearRam()
check("clearing the RAM clears all its copies", read8(0x7C05) + read8(0x7000), 0)

print("colecovision bus: ALL GREEN")
