## What the tests of a cartridge (gbcart_test.ol) read it with: the two ROM windows as the bus reads them, and a ROM made of banks that say which they are.

func romRead(a)
    if a < 0x4000 then
        return rom[a + romOffset0 + 1]
    end
    return rom[a + romOffset1 + 1]
end

## The bank a read of 4000-7FFF finds, as the bank number written at its start (a low byte and a high byte).
func bankAt4000()
    return romRead(0x4000) | (romRead(0x4001) << 8)
end

func bankAt0000()
    return romRead(0x0000) | (romRead(0x0001) << 8)
end

## A cartridge of `banks` banks whose first two bytes are their number, with the header bytes that say its type, its ROM size and its RAM size.
func makeRom(banks, kind, romCode, ramCode)
    var bytes = [0].repeat(banks * 0x4000)
    for b = 0, banks - 1 do
        bytes[b * 0x4000 + 1] = b & 0xFF
        bytes[b * 0x4000 + 2] = b >> 8
    end
    bytes[0x147 + 1] = kind
    bytes[0x148 + 1] = romCode
    bytes[0x149 + 1] = ramCode
    return bytes
end
