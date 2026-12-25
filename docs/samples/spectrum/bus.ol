## The memory bus of the ZX Spectrum 48K: what the Z80 sees at each address. Arrays begin at 1 in Ollin, so the byte at address A is mem[A + 1].
##
## The map is the machine's: the 16 KB ROM at 0000-3FFF (a write to it goes nowhere) and the 48 KB of RAM at 4000-FFFF, the first 6 KB of which, from 4000, are the
## picture: 4000-57FF the bitmap of 256 by 192 pixels, in the order the video chip reads it (three thirds of the screen, each of eight rows of characters, each
## character of eight lines, the lines of a character 256 bytes apart), and 5800-5AFF the attributes, a byte for each character cell. A write there marks the cell
## it is in (`videoDirty`), so that whoever draws the picture only draws what changed. There is no contention: the memory is as fast for the processor
## while the video chip reads it as at any other time (README.md says what that leaves out).
##
## The names the Z80 core asks of a bus (../lib/z80.ol): mem, addrMask, read8, write8, read16, ioIn and ioOut.

import "../lib/keep.ol"

global mem = [0].repeat(0x10000 + 1)
global addrMask = 0xFFFF
global ioIn = nil             ## function(port) -> byte
global ioOut = nil            ## function(port, byte)
global videoDirty = [true].repeat(768)      ## cell c + 1 (row * 32 + column) has changed since the picture was last drawn

const ROM_SIZE = 0x4000
const RAM_SIZE = 0xC000
const SCREEN_START = 0x4000
const ATTR_START = 0x5800
const SCREEN_END = 0x5B00       ## the first address after the attributes

func loadRom(bytes)
    requireSize("the ROM", bytes, ROM_SIZE)
    mem.overwrite(1, bytes)
end

## The whole RAM is taken from `bytes`, at the index `from`: every cell of the picture may have changed.
func busSetRam(bytes, from)
    mem.overwrite(ROM_SIZE + 1, bytes, from, RAM_SIZE)
    videoDirty = [true].repeat(768)
end

func busClearRam()
    busSetRam([0].repeat(RAM_SIZE), 1)
end

func read8(a)
    return mem[(a & 0xFFFF) + 1]
end

func write8(a, v)
    var p = a & 0xFFFF
    if p >= SCREEN_START then
        if mem[p + 1] <> v and p < SCREEN_END then
            if p >= ATTR_START then
                videoDirty[p - ATTR_START + 1] = true
            else
                videoDirty[(((p & 0x1800) >> 3) | (p & 0xFF)) + 1] = true
            end
        end
        mem[p + 1] = v
    end
end

func read16(a)
    return mem[(a & 0xFFFF) + 1] | (mem[((a + 1) & 0xFFFF) + 1] << 8)
end
