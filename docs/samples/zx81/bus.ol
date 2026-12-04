## The memory bus of the ZX81: what the Z80 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The machine decodes few address lines. The 8 KB ROM is at 0000 and again at 2000, the RAM pack (16 KB here) at 4000, and the half above 8000
## shows the lower half again: the processor's address line 15 is not used by the memory, only by the video chip (which takes an instruction
## fetched from there for a character code, see machine.ol). So an address is folded to 15 bits for every access. A write only reaches the RAM.
##
## The processor tests run on 64 KB of plain RAM instead: `busMapFlat`.

global mem = [0].repeat(0x10000 + 1)
global addrMask = 0x7FFF
global ramLo = 0x4000
global ramHi = 0x7FFF
global ioIn = nil             ## function(port) -> byte
global ioOut = nil            ## function(port, byte)

const ROM_SIZE = 0x2000

## The ZX81: ROM at 0000 and 2000, 16 KB of RAM at 4000, everything seen twice.
func busMapZx81()
    addrMask = 0x7FFF
    ramLo = 0x4000
    ramHi = 0x7FFF
end

## 64 KB of plain RAM, for the tests of the processor.
func busMapFlat()
    addrMask = 0xFFFF
    ramLo = 0
    ramHi = 0xFFFF
end

func busClearRam()
    for i = ramLo + 1, ramHi + 1 do
        mem[i] = 0
    end
end

func loadRom(bytes)
    if #bytes <> ROM_SIZE then
        throw "the ROM is {ROM_SIZE} bytes, not {#bytes}"
    end
    for i = 1, ROM_SIZE do
        mem[i] = bytes[i]
        mem[ROM_SIZE + i] = bytes[i]
    end
end

func read8(a)
    return mem[(a & addrMask) + 1]
end

func write8(a, v)
    var p = a & addrMask
    if p >= ramLo and p <= ramHi then
        mem[p + 1] = v
    end
end

func read16(a)
    return mem[(a & addrMask) + 1] | (mem[((a + 1) & addrMask) + 1] << 8)
end

func write16(a, v)
    write8(a, v & 0xFF)
    write8((a + 1) & 0xFFFF, v >> 8)
end
