## The memory bus of the ColecoVision: what the Z80 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The map is the console's: the 8 KB BIOS at 0000-1FFF (a write to it goes nowhere), two 16 KB windows for the expansion port at 2000-5FFF (nothing is plugged in:
## the bus is not driven and reads 0xFF), 1 KB of RAM at 6000-7FFF, which is repeated eight times over those 8 KB (the address lines above 9 are not decoded), and the
## cartridge at 8000-FFFF, a ROM that a write does not change (a cartridge that is smaller than 32 KB leaves the rest of its window undriven: 0xFF).
##
## The names the Z80 core asks of a bus (../lib/z80.ol): mem, addrMask, read8, write8, read16, write16, ioIn and ioOut.

global mem = [0xFF].repeat(0x10000 + 1)
global addrMask = 0xFFFF
global ioIn = nil             ## function(port) -> byte
global ioOut = nil            ## function(port, byte)

const BIOS_SIZE = 0x2000
const RAM_START = 0x6000
const RAM_END = 0x8000
const CART_START = 0x8000
const CART_MAX = 0x8000

func loadBios(bytes)
    if #bytes <> BIOS_SIZE then
        throw "the BIOS is {BIOS_SIZE} bytes, not {#bytes}"
    end
    for i = 1, BIOS_SIZE do
        mem[i] = bytes[i]
    end
end

## Plugs in a cartridge: its bytes from 8000, and nothing driving the rest of the window. `nil` unplugs it.
func loadCart(bytes)
    if bytes <> nil and #bytes > CART_MAX then
        throw "a cartridge is at most {CART_MAX} bytes, not {#bytes}"
    end
    for i = 1, CART_MAX do
        mem[CART_START + i] = 0xFF
    end
    if bytes <> nil then
        for i = 1, #bytes do
            mem[CART_START + i] = bytes[i]
        end
    end
end

func busClearRam()
    for i = RAM_START + 1, RAM_END do
        mem[i] = 0
    end
end

func read8(a)
    return mem[(a & 0xFFFF) + 1]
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

func read16(a)
    return mem[(a & 0xFFFF) + 1] | (mem[((a + 1) & 0xFFFF) + 1] << 8)
end

func write16(a, v)
    write8(a, v & 0xFF)
    write8((a + 1) & 0xFFFF, v >> 8)
end
