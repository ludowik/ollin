## The memory bus of the Oric Atmos: what the 6502 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The map is the Atmos's: 48 KB of RAM at 0000-BFFF, the 16 KB BASIC ROM at C000-FFFF, and the page 0300-03FF for the chips (the 6522 VIA at
## 0300-030F, the rest of the page free for expansions). Which pages are RAM, ROM or chips is a table, one entry a page (256 bytes), so a test
## that wants 64 KB of plain RAM only fills the table and the hot path pays nothing for it. The RAM from 9800 up is where the video looks (the
## screens at A000 and BB80, the character sets under them): a write there is reported, so that the picture only redraws what changed.

import "../lib/keep.ol"

const PAGE_RAM  = 0
const PAGE_IO   = 1
const PAGE_ROM  = 2
const PAGE_VIDEO = 3          ## RAM that the video reads: a write tells videoWrite
const PAGE_CLEAN = 4          ## RAM under the ROM that was not written since it is seen
const ROM_BASE  = 0xC000

global mem = [0].repeat(0x10000 + 1)
global pageKind = [PAGE_RAM].repeat(0x100 + 1)
global ioRead = nil           ## function(address) -> byte, for the pages of kind PAGE_IO
global ioWrite = nil          ## function(address, byte)
global videoWrite = nil       ## function(address), called after a write to a page of kind PAGE_VIDEO that changes the byte (a program that draws what is there already costs the picture nothing)

## The Atmos: RAM, the ROM at C000 (read-only), the I/O page at 0300.
func busMapAtmos()
    for p = 0, 255 do
        var kind = PAGE_RAM
        if p == 3 then
            kind = PAGE_IO
        elseif p >= 0x98 and p < (ROM_BASE >> 8) then
            kind = PAGE_VIDEO
        elseif p >= (ROM_BASE >> 8) then
            kind = PAGE_ROM
        end
        pageKind[p + 1] = kind
    end
end

## 64 KB of plain RAM, for the tests of the processor.
func busMapFlat()
    for p = 1, 256 do
        pageKind[p] = PAGE_RAM
    end
end

## What a disk drive changes: from C000 the processor sees the BASIC ROM, or the RAM that is under it, the upper half being also the drive's own ROM. `mem` holds what is seen, so that a
## read costs nothing more, and what is not seen waits in `banks`. A program that waits for a key can change it two hundred times an image, so little is copied: a page of the RAM goes back
## to its bank only if it was written, which the first write to it tells (PAGE_CLEAN).
const BANK_BASIC = 1
const BANK_RAM = 2
const BANK_DRIVE = 3
const HALF = 0x2000
const HALF_PAGES = HALF >> 8
const ROM_KINDS = [PAGE_ROM].repeat(HALF_PAGES)
const CLEAN_KINDS = [PAGE_CLEAN].repeat(HALF_PAGES)

global banks = nil              ## nil without a drive
global bankSeen = [BANK_BASIC, BANK_BASIC]

## The pages of a half of the RAM that were written since it is seen go back to its bank.
func keepWritten(half)
    var first = (ROM_BASE >> 8) + (half - 1) * HALF_PAGES
    for p = first + 1, first + HALF_PAGES do
        if pageKind[p] == PAGE_RAM then
            var at = ((p - 1) << 8) + 1
            banks[BANK_RAM].overwrite(at - ROM_BASE, mem, at, 0x100)
        end
    end
end

func showHalf(half, bank)
    if bankSeen[half] == bank then
        return
    end
    if bankSeen[half] == BANK_RAM then
        keepWritten(half)
    end
    var at = (half - 1) * HALF + 1
    mem.overwrite(ROM_BASE + at, banks[bank], at, HALF)
    bankSeen[half] = bank
    pageKind.overwrite((ROM_BASE >> 8) + (half - 1) * HALF_PAGES + 1, bank == BANK_RAM and CLEAN_KINDS or ROM_KINDS)
end

func basicShown()
    return bankSeen[1] == BANK_BASIC
end

func showBanks(basic, drive)
    showHalf(1, basic and BANK_BASIC or BANK_RAM)
    showHalf(2, basic and BANK_BASIC or (drive and BANK_DRIVE or BANK_RAM))
end

## The banks of a machine that has a drive, whose ROM is `drive` (its upper half only is seen); the BASIC ROM is in place. The RAM is not all zeros: the boot sector would take the system
## for loaded already.
func makeBanks(drive)
    banks = [memCopy(ROM_BASE, 2 * HALF), [0xFF].repeat(2 * HALF), drive]
end

## The RAM under the ROM, whether it is seen or not.
func hiddenRam()
    keepWritten(1)
    keepWritten(2)
    return banks[BANK_RAM].copy()
end

## Puts back what `hiddenRam` gave; the BASIC ROM is seen afterwards.
func restoreHidden(ram)
    showBanks(true, false)
    banks[BANK_RAM] = ram.copy()
end

func memCopy(a, size)
    return blockOf(mem, a + 1, size)
end

## Whether the memory holds `bytes` from the address `a`.
func memHolds(a, bytes)
    for i, b in bytes do
        if mem[a + i] <> b then
            return false
        end
    end
    return true
end

func busClearRam()
    for i = 1, ROM_BASE do
        mem[i] = 0
    end
end

func loadRom(bytes)
    if #bytes <> 0x4000 then
        throw "the ROM is 16384 bytes, not {#bytes}"
    end
    mem.overwrite(ROM_BASE + 1, bytes)
    bankSeen = [BANK_BASIC, BANK_BASIC]
end

func read8(a)
    if pageKind[(a >> 8) + 1] == PAGE_IO then
        return ioRead(a)
    end
    return mem[a + 1]
end

func write8(a, v)
    var kind = pageKind[(a >> 8) + 1]
    if kind == PAGE_RAM then
        mem[a + 1] = v
    elseif kind == PAGE_IO then
        ioWrite(a, v)
    elseif kind == PAGE_VIDEO and mem[a + 1] <> v then
        mem[a + 1] = v
        if videoWrite <> nil then
            videoWrite(a)
        end
    elseif kind == PAGE_CLEAN then
        pageKind[(a >> 8) + 1] = PAGE_RAM
        mem[a + 1] = v
    end
end

func read16(a)
    return read8(a) | (read8((a + 1) & 0xFFFF) << 8)
end
