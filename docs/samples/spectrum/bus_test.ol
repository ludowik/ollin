## The bus of the Spectrum (docs/samples/spectrum/bus.ol): what is ROM and what is RAM, the word accesses, and which cell of the picture a write to the screen marks.

import "bus.ol"
import "../lib/z80.ol"
import "video.ol"
import "../lib/emu_testlib.ol"

## ── The map ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
loadRom([0xAA].repeat(ROM_SIZE))
busClearRam()
check("the ROM is where it was loaded", read8(0x0000), 0xAA)
check("up to its last byte", read8(0x3FFF), 0xAA)
write8(0x1234, 0x55)
check("a write to the ROM goes nowhere", read8(0x1234), 0xAA)
write8(0x4000, 0x12)
check("the RAM starts at 4000", read8(0x4000), 0x12)
write8(0xFFFF, 0x34)
check("and goes up to the top", read8(0xFFFF), 0x34)
check("an address is taken to 16 bits when it is read", read8(0x10000 + 0x4000), 0x12)
write16(0x8000, 0xBEEF)
checkHex("a word is written low byte first", read8(0x8000), 0xEF)
checkHex("then the high byte", read8(0x8001), 0xBE)
checkHex("and read back whole", read16(0x8000), 0xBEEF)
write16(0xFFFF, 0x1234)
checkHex("a word at the top of the memory goes round to 0000: its high byte is not written (ROM)", read8(0xFFFF), 0x34)
check("the RAM is cleared at power-on", (busClearRam() or read8(0x8000)), 0)
check("and so is what a write left at the top", read8(0xFFFF), 0)
check("the wrong size of a ROM is refused", failure(func() loadRom([1, 2, 3]) end) <> nil, true)

## ── The cells of the picture ─────────────────────────────────────────────────────────────────────────────────────────────────
func dirtyCells()
    var list = []
    for i = 1, 768 do
        if videoDirty[i] then
            list.push(i - 1)
        end
    end
    return list
end

func clean()
    for i = 1, 768 do
        videoDirty[i] = false
    end
end

clean()
write8(0x4000, 0xFF)
check("the first byte of the bitmap is in the first cell", dirtyCells().join(","), "0")
clean()
write8(0x4000, 0xFF)
check("writing what is already there changes nothing", #dirtyCells(), 0)
clean()
write8(0x5800 + 33, 0x38)
check("an attribute marks its cell", dirtyCells().join(","), "33")
clean()
write8(0x5AFF, 0x07)
check("up to the last", dirtyCells().join(","), "767")
clean()
write8(0x5B00, 0x07)
check("a byte past the attributes marks nothing", #dirtyCells(), 0)

## Every byte of the bitmap marks the cell that cellAddr says it belongs to: the two are written apart, one for the bus and one for the readers of the picture.
var wrong = 0
for cell = 0, 767 do
    for line = 0, 7 do
        clean()
        var at = cellAddr(cell, line)
        write8(at, (read8(at) ~ 0xFF) & 0xFF)
        var marked = dirtyCells()
        if #marked <> 1 or marked[1] <> cell then
            wrong += 1
        end
    end
end
check("every byte of the bitmap marks its own cell", wrong, 0)

print("spectrum bus: ALL GREEN")
