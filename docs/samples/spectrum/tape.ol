## The cassette, at the level of its blocks. A .TAP file is the stream of the blocks the Spectrum's ROM sends to the tape, without the pulses that carry them: each
## block is a length (2 bytes, low first) and that many bytes, which are a flag (0 for a header, 0xFF for data), the data and a parity byte that makes the XOR of the
## whole block 0. A header holds the type, the name (10 characters), the length of the data and two parameters. The ROM reads a block with one routine, LD-BYTES (0556),
## which waits for the pulses of a real tape, and writes one with SA-BYTES (04C2). The real tape being a signal on the port that this machine does not make, the two are
## done here instead ("turbo tape", which is how the other emulators load a .tap too): when the processor reaches the first address of one, the machine does what the
## routine would have, from the bytes, and returns to its caller. The ROM's LOAD and SAVE do the rest: the names, the messages, the headers, the program in memory.
##
## Both routines end, in the ROM, at 053F: the border is put back from BORDCR, BREAK is looked for (SPACE with CAPS SHIFT), the interrupts are turned on and the routine
## returns. The machine does the same but for the look at BREAK: the block was read or written at once, and a key still down from before (the one that started
## a SAVE) would be taken for it.
##
## One call of LD-BYTES is one block: with the flag it was asked for (A), and for LOAD (the carry set) or VERIFY (reset), at IX for DE bytes. It ends with the carry
## set when all went well, reset when the flag is not the block's, the length not the block's or the parity wrong, which is how a ROM loop that looks for a header
## goes on to the next block. A tape that has no block left makes the real routine wait for the pulses for ever (until BREAK), and so it does here.

import "machine.ol"
import "../lib/textscreen.ol"

const LD_BYTES = 0x0556
const SA_BYTES = 0x04C2
const BORDCR = 0x5C48           ## the system variable the ROM puts the border from at the end of a tape routine

global tapeBytes = nil          ## the .TAP file in the drive (an array of bytes), or nil
global tapeBlocks = []          ## where each block starts in it: its first byte (the flag), and its length
global tapePos = 1              ## the next block (1-based)
global tapeWritten = nil        ## function(name, bytes): something was saved, under what `tapeKey` makes of its name
global tapeLibrary = nil        ## function(name) -> the .TAP file that was saved under that name, or nil
global tapeDrive = nil          ## while a file of the library is read in its place: the tape in the drive, and the block it was at ([bytes, position]), nil otherwise
global recHeader = nil          ## the header a SAVE has sent (flag, data, parity), until the data after it come

## The blocks of a .TAP file: [first byte (1-based), length] each; a file cut short stops at the last whole block.
func tapeParse(bytes)
    var blocks = []
    var at = 1
    while at + 1 <= #bytes do
        var n = word16(bytes, at)
        if at + 1 + n > #bytes then
            break
        end
        blocks.push([at + 2, n])
        at += 2 + n
    end
    return blocks
end

## The name at `at` (1-based), without the spaces that fill it up to 10: those it begins with are its own, and the ROM looks for them.
func headerName(bytes, at)
    return ("|" + asciiRows(bytes, at, 1, 10, 0xFF)[1]).trim().substr(2)
end

## What a tape holds, block by block: [type, name, length] for each header ("Program", "Number array", "Character array", "Bytes" are types 0 to 3).
## `from` is the first block looked at.
func tapeInfo(bytes, from = 1)
    var list = []
    for i, b in tapeParse(bytes) do
        if i >= from and b[2] == 19 and bytes[b[1]] == 0 then
            list.push([bytes[b[1] + 1], headerName(bytes, b[1] + 2), word16(bytes, b[1] + 12)])
        end
    end
    return list
end

## Puts a tape in the drive, at its start (nil: takes out the one that is there).
func tapeInsert(bytes)
    tapeDrive = nil
    tapeRead(bytes)
    recHeader = nil
end

func tapeRead(bytes)
    tapeBytes = bytes
    tapeBlocks = tapeParse(bytes or [])
    tapePos = 1
end

## The tape in the drive goes on from where it was, if a file of the library had taken its place.
func returnToDrive()
    if tapeDrive <> nil then
        var bytes, at = tapeDrive[1], tapeDrive[2]
        tapeDrive = nil
        tapeRead(bytes)
        tapePos = at
    end
end

## Where the tape in the drive is.
func drivePos()
    return tapeDrive <> nil and tapeDrive[2] or tapePos
end

## What a program (type 0) or something else (arrays and bytes, types 1 to 3) is saved under: a program and its data often have the same name, which is two files of a tape.
func tapeKey(type, name)
    return type == 0 and name or name + string.fromCode(10) + type
end

func isProgramKey(key)
    return key.find(string.fromCode(10)) == nil
end

## Whether a tape starts by itself: it does not begin with a program, or with one that was saved to start (with a LINE, which is less than 32768).
func startsItself(bytes)
    var info = tapeInfo(bytes)
    return #info == 0 or info[1][1] <> 0 or word16(bytes, tapeParse(bytes)[1][1] + 14) < 0x8000
end

## The ROM looks for a header, the one it was asked for being in memory at `wanted` (a type, and a name that begins with FF when none was given). A name the tape in the drive does not
## have ahead of where it is, and that something of its type was saved under, is read from the library.
func chooseTape(wanted)
    returnToDrive()
    if tapeLibrary == nil or read8(wanted + 1) == 0xFF then
        return
    end
    var type = read8(wanted)
    var name = headerName(mem, wanted + 2)
    for info in tapeInfo(tapeBytes or [], tapePos) do
        if info[1] == type and info[2] == name then
            return
        end
    end
    var found = tapeLibrary(tapeKey(type, name))
    if found <> nil then
        tapeDrive = [tapeBytes, tapePos]
        tapeRead(found)
    end
end

## Whether the tape in the drive has been read to its end (true with no tape).
func tapeFinished()
    return tapePos > #tapeBlocks
end

## Ends a routine of the tape as the ROM's end of it does, and returns to its caller.
func tapeReturn()
    beeperEdge(totalCycles, 0)
    border = (read8(BORDCR) >> 3) & 7
    iff1 = 1
    iff2 = 1
    regPC = pop16()
    regWZ = regPC
end

## The flags after the ROM's own `CP 1` on a parity register that is 0 (all went well) or not: what a caller of LD-BYTES sees.
const LOAD_OK = 0x93            ## S, H, N and C
const LOAD_BAD = 0x42           ## Z and N: carry reset

func loadTrap()
    if rg[8] == 0 and getDE() == 17 and (rg[7] & FC) <> 0 then
        chooseTape(xy[1] - 17)
    end
    if tapeFinished() then
        return nil
    end
    var block = tapeBlocks[tapePos]
    tapePos += 1
    var first = block[1]
    var n = block[2]
    var flag = rg[8]
    var load = (rg[7] & FC) <> 0
    var ix = xy[1]
    var de = getDE()
    var ok = n >= 1 and tapeBytes[first] == flag
    var parity = flag
    var done = 0
    if ok then
        var count = math.min(de, n - 1)
        while done < count do
            var b = tapeBytes[first + 1 + done]
            if load then
                write8(ix + done, b)
            elseif read8(ix + done) <> b then
                break
            end
            parity = parity ~ b
            done += 1
        end
        ## All that was asked for has come, and a byte is left, which is the parity.
        ok = done == de and done < n - 1 and tapeBytes[first + 1 + done] == parity
    end
    xy[1] = (ix + done) & 0xFFFF
    setDE(de - done)
    if ok then
        rg[8] = 0
        rg[7] = LOAD_OK
    else
        rg[8] = 1
        rg[7] = LOAD_BAD
    end
    tapeReturn()
    return 100
end

## A block the ROM sends: the machine keeps it, and once a header and the data after it are in, calls `tapeWritten(name, bytes)` with the .TAP file that holds them.
func saveTrap()
    var flag = rg[8]
    var ix = xy[1]
    var de = getDE()
    var block = [flag]
    var parity = flag
    for i = 0, de - 1 do
        var b = read8(ix + i)
        block.push(b)
        parity = parity ~ b
    end
    block.push(parity)
    var header = recHeader
    recHeader = nil
    if header == nil and flag == 0 and #block == 19 then
        recHeader = block
    elseif header <> nil and tapeWritten <> nil then
        var bytes = []
        for b in [header, block] do
            bytes = bytes.concat([#b & 0xFF, #b >> 8], b)
        end
        var info = tapeInfo(bytes)[1]
        tapeWritten(tapeKey(info[1], info[2]), bytes)
    end
    rg[7] = FC
    tapeReturn()
    return 100
end

func tapeTrap(pc)
    if pc == LD_BYTES then
        return loadTrap()
    end
    if pc == SA_BYTES then
        return saveTrap()
    end
    return nil
end

for a in [LD_BYTES, SA_BYTES] do
    trapTab[a + 1] = true
end
trapHook = tapeTrap
