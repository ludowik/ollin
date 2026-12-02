## The memory bus of the Vectrex: what the 6809 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The map is written from the author's knowledge of the machine, NOT checked against a published source or a real console:
## the cartridge at 0000-7FFF, one kilobyte of RAM at C800-CFFF seen twice, the 6522 VIA at D000-DFFF whose 16 registers repeat,
## the 8 KB system ROM at E000-FFFF. What a read finds where nothing answers (UNMAPPED) is a guess. README.md lists what is verified.
## cpu.ol reads `mem` directly for the cartridge and the system ROM (execute, eaFor, miscOp, fetch): those two ranges must stay plain bytes.

const CART_END   = 0x8000      ## the cartridge ROM takes 0000-7FFF, 32 KB at most
const RAM_BASE   = 0xC800
const RAM_SIZE   = 0x400       ## 1 KB, repeated at CC00
const RAM_END    = 0xD000
const VIA_BASE   = 0xD000
const VIA_END    = 0xE000
const BIOS_BASE  = 0xE000
const BIOS_SIZE  = 0x2000
const UNMAPPED   = 0xFF        ## what the bus gives where nothing is wired: not known

import "via.ol"

global mem = [0].repeat(0x10000 + 1)
global busWrites = 0          ## writes so far, which a waiting loop must not have made (cpu.ol)

## Power on: the RAM stands at zero and the VIA is reset (which zeroes the console's clock); the ROMs stay where they were loaded.
func busReset()
    for i = RAM_BASE, RAM_BASE + RAM_SIZE - 1 do
        mem[i + 1] = 0
    end
    viaReset()
end

func loadBios(bytes)
    if #bytes <> BIOS_SIZE then
        throw "the system ROM is {BIOS_SIZE} bytes, not {#bytes}"
    end
    for i = 1, BIOS_SIZE do
        mem[BIOS_BASE + i] = bytes[i]
    end
end

func loadCartridge(bytes)
    if #bytes > CART_END then
        throw "a cartridge is {CART_END} bytes at most, not {#bytes}: banked ones are not supported"
    end
    for i = 0, CART_END - 1 do
        mem[i + 1] = 0xFF
    end
    for i = 1, #bytes do
        mem[i] = bytes[i]
    end
end

func read8(a)
    if a < CART_END or a >= BIOS_BASE then
        return mem[a + 1]
    end
    if a >= RAM_BASE and a < RAM_END then
        return mem[RAM_BASE + (a & (RAM_SIZE - 1)) + 1]
    end
    if a >= VIA_BASE and a < VIA_END then
        return viaRead(a & 0xF)
    end
    return UNMAPPED
end

func write8(a, value)
    busWrites += 1
    if a >= RAM_BASE and a < RAM_END then
        mem[RAM_BASE + (a & (RAM_SIZE - 1)) + 1] = value
    elseif a >= VIA_BASE and a < VIA_END then
        viaWrite(a & 0xF, value)
    end
end

func read16(a)
    if a < CART_END - 1 or (a >= BIOS_BASE and a < 0xFFFF) then
        return (mem[a + 1] << 8) | mem[a + 2]
    end
    return (read8(a) << 8) | read8((a + 1) & 0xFFFF)
end

func write16(a, value)
    write8(a, (value >> 8) & 0xFF)
    write8((a + 1) & 0xFFFF, value & 0xFF)
end
