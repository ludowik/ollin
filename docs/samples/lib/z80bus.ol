## The memory bus of a machine whose Z80 (z80.ol) reads a plain 64 KB: the names the core asks for, but `write8`, which each machine has its own of, as it has its own map. Arrays begin at 1 in
## Ollin, so the byte at address A is mem[A + 1].

global mem = [0].repeat(0x10000 + 1)
global addrMask = 0xFFFF
global ioIn = nil               ## function(port) -> byte
global ioOut = nil              ## function(port, byte)

func read8(a)
    return mem[(a & 0xFFFF) + 1]
end

func read16(a)
    return mem[(a & 0xFFFF) + 1] | (mem[((a + 1) & 0xFFFF) + 1] << 8)
end
