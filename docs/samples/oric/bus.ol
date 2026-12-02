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
global videoWrite = nil       ## function(address), called after a write to a page of kind PAGE_VIDEO
global busWrites = 0          ## writes so far, which a waiting loop must not have made (cpu6502.ol)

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
end

func read8(a)
    if pageKind[(a >> 8) + 1] == PAGE_IO then
        return ioRead(a)
    end
    return mem[a + 1]
end

func write8(a, v)
    var kind = pageKind[(a >> 8) + 1]
    busWrites += 1
    if kind == PAGE_RAM then
        mem[a + 1] = v
    elseif kind == PAGE_IO then
        ioWrite(a, v)
    elseif kind == PAGE_VIDEO then
        mem[a + 1] = v
        if videoWrite <> nil then
            videoWrite(a)
        end
    end
end

func read16(a)
    return read8(a) | (read8((a + 1) & 0xFFFF) << 8)
end
