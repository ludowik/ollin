## The memory bus of the ColecoVision: what the Z80 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The map is the console's: the 8 KB BIOS at 0000-1FFF (a write to it goes nowhere), two 16 KB windows for the expansion port at 2000-5FFF (nothing is plugged in:
## the bus is not driven and reads 0xFF), 1 KB of RAM at 6000-7FFF, which is repeated eight times over those 8 KB (the address lines above 9 are not decoded), and the
## cartridge at 8000-FFFF, a ROM that a write does not change (a cartridge that is smaller than 32 KB leaves the rest of its window undriven: 0xFF).

import "../lib/bytes.ol"
import "../lib/z80bus.ol"

mem.overwrite(1, [0xFF].repeat(#mem))

const BIOS_SIZE = 0x2000
const RAM_START = 0x6000
const RAM_END = 0x8000
const CART_START = 0x8000
const CART_MAX = 0x8000

func loadBios(bytes)
    requireSize("the BIOS", bytes, BIOS_SIZE)
    mem.overwrite(1, bytes)
end

## Plugs in a cartridge: its bytes from 8000, and nothing driving the rest of the window. `nil` unplugs it.
func loadCart(bytes)
    if bytes <> nil and #bytes > CART_MAX then
        throw "a cartridge is at most {CART_MAX} bytes, not {#bytes}"
    end
    mem.overwrite(CART_START + 1, [0xFF].repeat(CART_MAX))
    if bytes <> nil then
        mem.overwrite(CART_START + 1, bytes)
    end
end

func busClearRam()
    mem.overwrite(RAM_START + 1, [0].repeat(RAM_END - RAM_START))
end

## A store goes to the RAM, in each of its eight copies, and nowhere else.
func write8(a, v)
    var p = a & 0xFFFF
    if p >= RAM_START and p < RAM_END then
        var q = (p & 0x3FF) + RAM_START + 1
        mem[q] = v
        mem[q + 0x400] = v
        mem[q + 0x800] = v
        mem[q + 0xC00] = v
        mem[q + 0x1000] = v
        mem[q + 0x1400] = v
        mem[q + 0x1800] = v
        mem[q + 0x1C00] = v
    end
end
