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

const LD_BYTES = 0x0556
const SA_BYTES = 0x04C2
const BORDCR = 0x5C48           ## the system variable the ROM puts the border from at the end of a tape routine

global tapeBytes = nil          ## the .TAP file in the drive (an array of bytes), or nil
global tapeBlocks = []          ## where each block starts in it: its first byte (the flag), and its length
global tapePos = 1              ## the next block (1-based)
global tapeLibrary = nil        ## function(name) -> the bytes of a program of that name, or nil
global tapeWritten = nil        ## function(name, bytes): a program was saved
global recBlocks = []           ## what a SAVE has sent so far: one array of bytes (flag, data, parity) per block

## The blocks of a .TAP file: [first byte (1-based), length] each; a file cut short stops at the last whole block.
func tapeParse(bytes)
    var blocks = []
    var at = 1
    while at + 1 <= #bytes do
        var n = bytes[at] | (bytes[at + 1] << 8)
        if at + 1 + n > #bytes then
            break
        end
        blocks.push([at + 2, n])
        at += 2 + n
    end
    return blocks
end

## What a tape holds, block by block: [type, name, length] for each header ("Program", "Number array", "Character array", "Bytes" are types 0 to 3).
func tapeInfo(bytes)
    var list = []
    for b in tapeParse(bytes) do
        if b[2] == 19 and bytes[b[1]] == 0 then
            var name = ""
            for k = 2, 11 do
                name += string.fromCode(bytes[b[1] + k])
            end
            list.push([bytes[b[1] + 1], name.trim(), bytes[b[1] + 12] | (bytes[b[1] + 13] << 8)])
        end
    end
    return list
end

## Puts a tape in the drive, at its start.
func tapeInsert(bytes)
    tapeBytes = bytes
    tapeBlocks = tapeParse(bytes)
    tapePos = 1
end

func tapeEject()
    tapeBytes = nil
    tapeBlocks = []
    tapePos = 1
end

## Whether the tape in the drive has been read to its end (true with no tape).
func tapeFinished()
    return tapeBytes == nil or tapePos > #tapeBlocks
end

## The register pair DE of the core.
func regDE()
    return (rg[3] << 8) | rg[4]
end

## Ends a routine of the tape as the ROM's end of it does, and returns to its caller.
func tapeReturn()
    border = (read8(BORDCR) >> 3) & 7
    iff1 = 1
    iff2 = 1
    regPC = read16(regSP)
    regSP = (regSP + 2) & 0xFFFF
    regWZ = regPC
end

## The flags after the ROM's own `CP 1` on a parity register that is 0 (all went well) or not: what a caller of LD-BYTES sees.
const LOAD_OK = 0x93            ## S, H, N and C
const LOAD_BAD = 0x42           ## Z and N: carry reset

func loadTrap()
    if tapePos > #tapeBlocks then
        return nil
    end
    var block = tapeBlocks[tapePos]
    tapePos += 1
    var first = block[1]
    var n = block[2]
    var flag = rg[8]
    var load = (rg[7] & 1) <> 0
    var ix = xy[1]
    var de = regDE()
    var ok = n >= 1 and tapeBytes[first] == flag
    var parity = flag
    var done = 0
    if ok then
        while done < de do
            if first + done + 1 > first + n - 1 then
                ok = false
                break
            end
            var b = tapeBytes[first + 1 + done]
            if load then
                write8((ix + done) & 0xFFFF, b)
            elseif read8((ix + done) & 0xFFFF) <> b then
                ok = false
                break
            end
            parity = parity ~ b
            done += 1
        end
    end
    if ok then
        if first + done + 1 > first + n - 1 then
            ok = false
        else
            parity = parity ~ tapeBytes[first + 1 + done]
            ok = parity == 0
        end
    end
    xy[1] = (ix + done) & 0xFFFF
    rg[3] = ((de - done) >> 8) & 0xFF
    rg[4] = (de - done) & 0xFF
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
    var de = regDE()
    var block = [flag]
    var parity = flag
    for i = 0, de - 1 do
        var b = read8((ix + i) & 0xFFFF)
        block.push(b)
        parity = parity ~ b
    end
    block.push(parity)
    recBlocks.push(block)
    if #recBlocks >= 2 and recBlocks[#recBlocks - 1][1] == 0 and #recBlocks[#recBlocks - 1] == 19 then
        var header = recBlocks[#recBlocks - 1]
        var name = ""
        for k = 3, 12 do
            name += string.fromCode(header[k])
        end
        var bytes = []
        for b in [header, block] do
            bytes.push(#b & 0xFF)
            bytes.push(#b >> 8)
            for v in b do
                bytes.push(v)
            end
        end
        recBlocks = []
        if tapeWritten <> nil then
            tapeWritten(name.trim(), bytes)
        end
    end
    rg[7] = 0x01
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

## The two routines of the ROM are the machine's from power-on.
func tapeTraps()
    for i = 1, 0x600 do
        trapTab[i] = false
    end
    trapTab[LD_BYTES + 1] = true
    trapTab[SA_BYTES + 1] = true
    trapHook = tapeTrap
    recBlocks = []
end
