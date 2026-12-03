## The cassette, at the level of its bytes. A .tap file is the stream of bytes the Oric reads from a tape, without the pulses that carry them: a
## SYNC (the byte 0x16 a few times, then 0x24), a header of 9 bytes (2 unused, the type, the auto-run flag, the end address, the start address
## and one unused byte), the name as a string ended by 0, then the data. The ROM reads a tape with two routines: one that looks for the sync, one
## that returns the next byte, each of which waits for the pulses of a real tape. The real tape being a signal on the VIA, which this machine
## does not make, the two routines are done here instead ("turbo tape", which is how the other emulators load a .tap too): a halting
## opcode is planted at the start of each, the processor calls `tapeTrap` when it reaches one, and the trap does what the routine would have
## done, from the bytes, in a few cycles. The ROM's own CLOAD does the rest: the name, the load into memory, the messages.
##
## The addresses are those of the BASIC 1.1 ROM (atmos.rom): the sync routine at E735 ends with the RTS at E759, the byte routine at E6C9 with
## the RTS at E6FB, and leaves the byte in A and at 002F, a zero at 02B1 and the carry set.

import "cpu6502.ol"
import "keys.ol"

const GETSYNC = 0xE735
const GETSYNC_END = 0xE759
const READBYTE = 0xE6C9
const READBYTE_END = 0xE6FB
const HALT = 0x02               ## the opcode that stands for the routine

const TYPE_BASIC = 0x00
const AUTO_NONE = 0x00
const CLOAD_TEXT = "CLOAD" + QUOTE + QUOTE + NEWLINE      ## what is typed to load the tape in the drive
const AUTO_BASIC = 0x80         ## a BASIC program that the ROM runs as soon as it is loaded

global tapeBytes = nil          ## the tape in the drive, or nil
global tapePos = 1              ## the next byte (1-based)
global tapeSaved = nil          ## the two bytes of ROM that the traps replaced

## What a tape holds: [type, auto-run flag, name], or nil when it does not start with a header.
func tapeInfo(bytes)
    var i = 1
    while i <= #bytes and bytes[i] == 0x16 do
        i += 1
    end
    if i == 1 or i + 9 > #bytes or bytes[i] <> 0x24 then
        return nil
    end
    var type = bytes[i + 3]
    var auto = bytes[i + 4]
    var name = ""
    var k = i + 10
    while k <= #bytes and bytes[k] <> 0 do
        name += string.fromCode(bytes[k])
        k += 1
    end
    return [type, auto, name]
end

func tapeTrap(pc)
    if pc == GETSYNC then
        while tapePos <= #tapeBytes and tapeBytes[tapePos] <> 0x16 do
            tapePos += 1
        end
        regPC = GETSYNC_END
        return 2
    end
    if pc <> READBYTE then
        return nil
    end
    var b = 0
    if tapePos <= #tapeBytes then
        b = tapeBytes[tapePos]
        tapePos += 1
    end
    regA = b
    fZ = b == 0 and 1 or 0
    fC = 1
    write8(0x2F, b)
    write8(0x2B1, 0)
    regPC = READBYTE_END
    return 2
end

## Puts a tape in the drive, at its start. The ROM must be in place: its two routines are replaced.
func tapeInsert(bytes)
    tapeEject()
    tapeBytes = bytes
    tapePos = 1
    tapeSaved = [mem[GETSYNC + 1], mem[READBYTE + 1]]
    mem[GETSYNC + 1] = HALT
    mem[READBYTE + 1] = HALT
    trapHook = tapeTrap
end

func tapeEject()
    if tapeSaved <> nil then
        mem[GETSYNC + 1] = tapeSaved[1]
        mem[READBYTE + 1] = tapeSaved[2]
    end
    tapeSaved = nil
    tapeBytes = nil
    trapHook = nil
end

## Whether the tape has been read to its end.
func tapeFinished()
    return tapeBytes <> nil and tapePos > #tapeBytes
end
