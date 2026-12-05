## The memory bus of the ZX81: what the Z80 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The machine decodes few address lines. The 8 KB ROM is at 0000 and again at 2000, the RAM at 4000, and the half above 8000 shows the lower half again:
## the processor's address line 15 is not used by the memory, only by the video chip (which takes an instruction fetched from there for a character code,
## see machine.ol). So an address is folded to 15 bits for every fetch of an instruction and for the video: `addrMask`. A write only reaches the RAM.
##
## The RAM is what is plugged in (`ramKb`): the 1 KB the machine has, the 16 KB pack (the default), and the packs that go on above it, 32 and 48 KB, which
## answer the DATA accesses to the upper half (`dataMask`) but not the fetches, so that the picture is still made from the lower half: a program can keep
## data up there (PEEK, POKE, machine code that loads and stores) and cannot run code from it. The ROM only looks for RAM up to 8000, so its RAMTOP stays there
## whatever the pack: what is above it is for the program's own use.
##
## The processor tests run on 64 KB of plain RAM instead: `busMapFlat`.

global mem = [0].repeat(0x10000 + 1)
global addrMask = 0x7FFF         ## the fetches of instructions and the video
global dataMask = 0x7FFF         ## the loads and stores of data
global ramKb = 16                ## the RAM that the next `busMapZx81` plugs in: one of RAM_SIZES
global ramMirror = 0             ## 1 KB: the RAM repeats every this many bytes up to 7FFF, so a write goes to every copy
global ramLo = 0x4000
global ramHi = 0x7FFF
global ioIn = nil             ## function(port) -> byte
global ioOut = nil            ## function(port, byte)

const ROM_SIZE = 0x2000
const RAM_SIZES = [1, 16, 32, 48]
const UNPOPULATED = 0xFF           ## what the bus gives where there is nothing (the 32 KB pack stops at BFFF)

## The ZX81: ROM at 0000 and 2000, `ramKb` KB of RAM from 4000, the half below 8000 seen again above it.
func busMapZx81()
    addrMask = 0x7FFF
    dataMask = 0x7FFF
    ramLo = 0x4000
    ramHi = 0x7FFF
    ramMirror = 0
    if ramKb == 1 then
        ramMirror = 0x400
    elseif ramKb == 32 then
        dataMask = 0xFFFF
        ramHi = 0xBFFF
        for i = 0xC000 + 1, 0x10000 do
            mem[i] = UNPOPULATED
        end
    elseif ramKb == 48 then
        dataMask = 0xFFFF
        ramHi = 0xFFFF
    end
end

## 64 KB of plain RAM, for the tests of the processor.
func busMapFlat()
    addrMask = 0xFFFF
    dataMask = 0xFFFF
    ramLo = 0
    ramHi = 0xFFFF
    ramMirror = 0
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
    return mem[(a & dataMask) + 1]
end

func write8(a, v)
    var p = a & dataMask
    if p >= ramLo and p <= ramHi then
        if ramMirror == 0 then
            mem[p + 1] = v
        else
            for q = ramLo + (p & (ramMirror - 1)), ramHi, ramMirror do
                mem[q + 1] = v
            end
        end
    end
end

func read16(a)
    return mem[(a & dataMask) + 1] | (mem[((a + 1) & dataMask) + 1] << 8)
end

func write16(a, v)
    write8(a, v & 0xFF)
    write8((a + 1) & 0xFFFF, v >> 8)
end
