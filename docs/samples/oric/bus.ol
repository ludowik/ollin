## The memory bus of the Oric Atmos: what the 6502 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The map is the Atmos's: 48 KB of RAM at 0000-BFFF, the 16 KB BASIC ROM at C000-FFFF, and the page 0300-03FF for the chips (the 6522 VIA at
## 0300-030F, the rest of the page free for expansions). Which pages are RAM, ROM or chips is a table, one entry a page (256 bytes), so a test
## that wants 64 KB of plain RAM only fills the table and the hot path pays nothing for it. The RAM from 9800 up is where the video looks (the
## screens at A000 and BB80, the character sets under them): a write there is reported, so that the picture only redraws what changed.

const PAGE_RAM  = 0
const PAGE_IO   = 1
const PAGE_ROM  = 2
const PAGE_VIDEO = 3          ## RAM that the video reads: a write tells videoWrite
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
## read costs nothing more, and what is not seen waits in `banks`.
const BANK_BASIC = 1
const BANK_RAM = 2
const BANK_DRIVE = 3
const HALF = 0x2000

global banks = nil              ## nil without a drive
global bankSeen = [BANK_BASIC, BANK_BASIC]

func showHalf(half, bank)
    var from = bankSeen[half]
    if from == bank then
        return
    end
    var base = ROM_BASE + (half - 1) * HALF
    var at = (half - 1) * HALF
    if from == BANK_RAM then
        var kept = banks[BANK_RAM]
        for i = 1, HALF do
            kept[at + i] = mem[base + i]
        end
    end
    var shown = banks[bank]
    for i = 1, HALF do
        mem[base + i] = shown[at + i]
    end
    bankSeen[half] = bank
    var kind = PAGE_ROM
    if bank == BANK_RAM then
        kind = PAGE_RAM
    end
    for p = (base >> 8) + 1, (base + HALF) >> 8 do
        pageKind[p] = kind
    end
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
    var basic = []
    for i = 1, 2 * HALF do
        basic.push(mem[ROM_BASE + i])
    end
    banks = [basic, [0xFF].repeat(2 * HALF), drive]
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
    for i = 1, 0x4000 do
        mem[ROM_BASE + i] = bytes[i]
    end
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
    end
end

func read16(a)
    return read8(a) | (read8((a + 1) & 0xFFFF) << 8)
end
