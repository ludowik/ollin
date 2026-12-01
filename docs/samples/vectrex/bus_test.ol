## The memory bus of the Vectrex (docs/samples/vectrex/bus.ol): what each range of addresses answers. The map itself is the author's
## own knowledge of the machine (see the header of bus.ol): this checks that the code does what the map says, not that the map is the
## console's.

import "bus.ol"

func failure(f)
    var message = nil
    try
        f()
    catch e
        message = e
    end
    return message
end

## ── RAM: 1 KB at C800, seen again at CC00 ────────────────────────────────────────────────────────────────────────────────
busReset()
write8(0xC800, 0x12)
write8(0xCBFF, 0x34)
assert(read8(0xC800) == 0x12 and read8(0xCBFF) == 0x34, "the RAM keeps what is written")
assert(read8(0xCC00) == 0x12 and read8(0xCFFF) == 0x34, "and shows it again 1 KB higher")
write8(0xCC05, 0x56)
assert(read8(0xC805) == 0x56, "a write in the second view lands in the same kilobyte")
write8(0xC7FF, 0x99)
assert(read8(0xC7FF) == UNMAPPED, "below the RAM nothing answers")

## the RAM is cleared by a reset, and is cleared everywhere
busReset()
assert(read8(0xC800) == 0 and read8(0xCBFF) == 0 and read8(0xC805) == 0)

## ── The cartridge: 0000-7FFF, read only ──────────────────────────────────────────────────────────────────────────────────
loadCartridge([0xAA, 0xBB, 0xCC])
assert(read8(0) == 0xAA and read8(1) == 0xBB and read8(2) == 0xCC)
assert(read8(3) == 0xFF and read8(0x7FFF) == 0xFF, "past the end of a short cartridge, the unprogrammed 0xFF")
write8(0, 0x00)
assert(read8(0) == 0xAA, "a ROM is not written")
loadCartridge([])
assert(read8(0) == 0xFF, "a new cartridge replaces the old one")
assert(failure(func() loadCartridge([0].repeat(0x8001)) end) <> nil, "more than 32 KB is refused")
loadCartridge([0].repeat(0x8000))

## ── The system ROM: E000-FFFF ────────────────────────────────────────────────────────────────────────────────────────────
var bios = [0].repeat(BIOS_SIZE)
bios[1] = 0xCC
bios[BIOS_SIZE - 1] = 0xF0
bios[BIOS_SIZE] = 0x0E
loadBios(bios)
assert(read8(0xE000) == 0xCC and read8(0xFFFE) == 0xF0 and read8(0xFFFF) == 0x0E)
assert(read16(0xFFFE) == 0xF00E, "a 16-bit read is big endian: the vector")
write8(0xE000, 0)
assert(read8(0xE000) == 0xCC, "the system ROM is not written either")
assert(failure(func() loadBios([0, 1]) end) <> nil, "a system ROM is exactly 8 KB")

## ── Where nothing is wired ───────────────────────────────────────────────────────────────────────────────────────────────
assert(read8(0x8000) == UNMAPPED and read8(0xBFFF) == UNMAPPED and read8(0xC000) == UNMAPPED)
write8(0x9000, 0x42)
assert(read8(0x9000) == UNMAPPED, "a write to nowhere is lost")

## ── The VIA: D000-DFFF, sixteen registers that repeat ────────────────────────────────────────────────────────────────────
busReset()
write8(0xD003, 0xFF)       ## DDRA: port A all output
write8(0xD001, 0x5A)
assert(read8(0xD001) == 0x5A, "an output register reads back through its pins")
assert(read8(0xD011) == 0x5A and read8(0xDFF1) == 0x5A, "the sixteen registers repeat all through D000-DFFF")
write8(0xD81F, 0x00)       ## D81F is register F: port A again
assert(read8(0xD001) == 0x00, "and the repeats are the same registers")
assert(read8(0xCFFF) == 0x00 and read8(0xE000) == 0xCC, "the neighbours are not the VIA")

## ── Sixteen bits, big endian ─────────────────────────────────────────────────────────────────────────────────────────────
write16(0xC900, 0xBEEF)
assert(read8(0xC900) == 0xBE and read8(0xC901) == 0xEF and read16(0xC900) == 0xBEEF)
write16(0xCBFF, 0x1234)
assert(read8(0xCBFF) == 0x12 and read8(0xCC00) == 0x34 and read8(0xC800) == 0x34, "a word across the end of the kilobyte wraps with the RAM")
assert(read16(0xFFFF) == ((0x0E << 8) | read8(0)), "a read at FFFF goes on at 0000")

print("vectrex bus: ALL GREEN")
