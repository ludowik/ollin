## The bus the Z80 is tested on (z80_test.ol): 64 KB of plain RAM, and the names the core asks of a machine's bus.

global mem = [0].repeat(0x10000 + 1)
global addrMask = 0xFFFF
global ioIn = nil
global ioOut = nil

## The memory is left as it is: a test fills what it needs.
func busMapFlat()
    addrMask = 0xFFFF
end

func read8(a)
    return mem[(a & 0xFFFF) + 1]
end

global writeLog = nil        ## when it is an array, a store is appended to it as "address:value"

func write8(a, v)
    if writeLog <> nil then
        writeLog.push("{a & 0xFFFF}:{v}")
    end
    mem[(a & 0xFFFF) + 1] = v
end

func read16(a)
    return mem[(a & 0xFFFF) + 1] | (mem[((a + 1) & 0xFFFF) + 1] << 8)
end

func write16(a, v)
    write8(a, v & 0xFF)
    write8((a + 1) & 0xFFFF, v >> 8)
end
