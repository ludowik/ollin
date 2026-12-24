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
const PUTBYTE = 0xE65E
const REQUESTED_NAME = 0x027F
const HALT = 0x02               ## the opcode that stands for the routine
const SYNC_BYTE = 0x16
const START_MARK = 0x24         ## the byte that ends the sync and starts the header
const WRITE_GAP = 500000        ## cycles of silence after which a byte starts a new file: a CSAVE that was broken off is forgotten

const TYPE_BASIC = 0x00
const AUTO_NONE = 0x00
const CLOAD_TEXT = "CLOAD" + QUOTE + QUOTE + NEWLINE      ## what is typed to load the tape in the drive

global tapeBytes = nil          ## the tape in the drive, or nil
global tapePos = 1              ## the next byte (1-based)
global trapped = {}             ## address -> the byte of ROM that the halting opcode replaced
global tapeLibrary = nil        ## function(name) -> the bytes of a .tap file, or nil: the programs that were saved
global tapeWritten = nil        ## function(name, bytes), called when a CSAVE is complete
global recBytes = []            ## what the ROM has written so far
global recMark = nil            ## where the file's START_MARK is in recBytes
global recTotal = nil           ## how many bytes the file has, once its header says
global recLast = 0              ## the cycle of the last byte

## What the file at `from` on a tape is: [type, auto-run flag, name, where the next one can begin], or nil when there is no header there.
func tapeInfo(bytes, from = 1)
    var i = from
    while i <= #bytes and bytes[i] == SYNC_BYTE do
        i += 1
    end
    if i == from or i + 9 > #bytes or bytes[i] <> START_MARK then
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
    var size = ((bytes[i + 5] << 8) | bytes[i + 6]) - ((bytes[i + 7] << 8) | bytes[i + 8])
    return [type, auto, name, k + 1 + math.max(0, size)]
end

## Where the file called `name` begins on the tape, the first one from `from` on, else the first one from the start; nil when there is none.
func tapeFind(bytes, name, from)
    var before = nil
    var i = 1
    while i <= #bytes do
        var info = nil
        if bytes[i] == SYNC_BYTE then
            info = tapeInfo(bytes, i)
        end
        if info == nil then
            i += 1
        else
            if info[3] == name then
                if i >= from then
                    return i
                end
                before = before or i
            end
            i = info[4]
        end
    end
    return before
end

func plantTrap(address)
    if trapped[address] == nil then
        trapped[address] = mem[address + 1]
        mem[address + 1] = HALT
    end
end

## The name the program has just asked CLOAD for ("" for the next one on the tape).
func requestedName()
    var name = ""
    var i = 0
    while i < 16 and mem[REQUESTED_NAME + i + 1] <> 0 do
        name += string.fromCode(mem[REQUESTED_NAME + i + 1])
        i += 1
    end
    return name
end

## A CLOAD of a name that was saved reads that program; any other reads what is in the drive. A game in several files asks for them in the order it needs them, which is not
## that of the tape (the levels of Attack of the PETSCII Robots): the tape is wound to the one it asks for, as a player would do.
func chooseTape()
    var name = requestedName()
    if name <> "" and tapeLibrary <> nil then
        var bytes = tapeLibrary(name)
        if bytes <> nil then
            tapeBytes = bytes
            tapePos = 1
            return
        end
    end
    if name <> "" and tapeBytes <> nil then
        tapePos = tapeFind(tapeBytes, name, tapePos) or tapePos
    end
end

func finishRecording()
    var nameAt = recMark + 10
    var name = ""
    var i = nameAt
    while recBytes[i] <> 0 do
        name += string.fromCode(recBytes[i])
        i += 1
    end
    var bytes = [SYNC_BYTE, SYNC_BYTE, SYNC_BYTE]
    for k = recMark, #recBytes do
        bytes.push(recBytes[k])
    end
    recBytes = []
    recMark = nil
    recTotal = nil
    if tapeWritten <> nil then
        tapeWritten(name, bytes)
    end
end

## A byte the ROM writes. The file is complete when its header has said how long it is and that many bytes have come.
func recordByte(b)
    if totalCycles - recLast > WRITE_GAP then
        recBytes = []
        recMark = nil
        recTotal = nil
    end
    recLast = totalCycles
    recBytes.push(b)
    var n = #recBytes
    if recMark == nil then
        if b == START_MARK then
            recMark = n
        end
        return
    end
    if recTotal == nil and b == 0 and n >= recMark + 10 then
        var finish = (recBytes[recMark + 5] << 8) | recBytes[recMark + 6]
        var start = (recBytes[recMark + 7] << 8) | recBytes[recMark + 8]
        recTotal = n + math.max(0, finish - start)
    end
    if recTotal <> nil and n >= recTotal then
        finishRecording()
    end
end

func tapeTrap(pc)
    if not basicShown() then
        return nil
    end
    if pc == PUTBYTE then
        recordByte(regA)
        var lo = pull8()
        var hi = pull8()
        regPC = (((hi << 8) | lo) + 1) & 0xFFFF
        return 12
    end
    if pc == GETSYNC then
        chooseTape()
        if tapeBytes == nil then
            regPC = pc              ## nothing to read: the routine waits, as it does without a tape
            return 2
        end
        while tapePos <= #tapeBytes and tapeBytes[tapePos] <> SYNC_BYTE do
            tapePos += 1
        end
        regPC = GETSYNC_END
        return 2
    end
    if pc <> READBYTE then
        return nil
    end
    if tapeBytes == nil then
        regPC = pc
        return 2
    end
    var b = 0
    if tapePos <= #tapeBytes then
        b = tapeBytes[tapePos]
        tapePos += 1
    end
    regA = b
    fN = b >> 7
    fZ = b == 0 and 1 or 0
    fC = 1
    write8(0x2F, b)
    write8(0x2B1, 0)
    regPC = READBYTE_END
    return 2
end

## The three routines are replaced from power-on: a CSAVE writes whether or not there is a tape, and a CLOAD may ask for a program that was saved.
## The ROM must be in place.
func tapeTraps()
    trapped = {}
    plantTrap(GETSYNC)
    plantTrap(READBYTE)
    plantTrap(PUTBYTE)
    trapHook = tapeTrap
    recBytes = []
    recMark = nil
    recTotal = nil
end

## Puts a tape in the drive, at its start.
func tapeInsert(bytes)
    tapeBytes = bytes
    tapePos = 1
end

func tapeEject()
    tapeBytes = nil
end

## Whether the tape has been read to its end.
func tapeFinished()
    return tapeBytes <> nil and tapePos > #tapeBytes
end
