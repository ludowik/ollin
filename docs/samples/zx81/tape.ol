## The cassette, at the level of its bytes. A .P file is what the ZX81 keeps of a program: its memory from 4009 (the system variables) up to the
## end of the program and its variables (E_LINE), with no name. The ROM's routines for the tape time pulses of the signal on the keyboard port, which
## this machine does not make; so, as the other emulators do, the machine takes four routines of the ROM over (the addresses are the 8 KB ROM's,
## this file's `zx81.rom`) and does what they would have done, from the bytes:
##  - LOAD: the wait for the start of the tape (0347) is over at once, and the routine that reads a byte (034C) gives the next byte of the file. The
##    name the ROM compares is made to match (what is typed is what the "tape" holds), and a name left out accepts any program. The ROM does the
##    rest itself: it stops when it has read up to the E_LINE the file carries.
##  - SAVE: the five seconds of silence before the tape (02FC) are skipped, and the routine that sends a byte (031E) hands it to the machine, which
##    keeps the name and the bytes of the program, and calls `tapeWritten(name, bytes)` once the program is whole.
## A LOAD with no tape that has the name waits, as it does on the machine without a tape, until the break key.

import "machine.ol"

const SAVE_LEADER = 0x02FC
const SAVE_BYTE = 0x031E
const LOAD_WAIT = 0x0347
const LOAD_BYTE = 0x034C
const LOAD_NAME_RETURN = 0x0369      ## where the routine that reads a byte returns to when it reads the name,
const LOAD_DATA_RETURN = 0x037F      ## and when it reads the program
const SAVE_DATA_START = 0x4009
const E_LINE = 0x4014

global tapeBytes = nil          ## the .P file in the drive (an array of bytes), or nil
global tapeLibrary = nil        ## function(name) -> the bytes of a program of that name, or nil
global tapeWritten = nil        ## function(name, bytes): a program was saved
global tapeCurrent = nil        ## the file being read
global tapePos = 1
global tapeNamed = false        ## the LOAD in progress has a name
global recName = nil            ## what a SAVE has sent so far: the name once it is whole (nil while it is being sent), then the bytes
global recNameCodes = []
global recBytes = []
global recTotal = 0

## The name a program was given on the ZX81 keyboard, as text: its character codes are not ASCII (the letters are 26 to 3F, the digits 1C to 25).
func zxName(codes)
    var s = ""
    for c in codes do
        var v = c & 0x7F
        if v >= 0x26 and v <= 0x3F then
            s += string.fromCode(65 + v - 0x26)
        elseif v >= 0x1C and v <= 0x25 then
            s += string.fromCode(48 + v - 0x1C)
        elseif v == 0 then
            s += " "
        else
            s += "?"
        end
    end
    return s
end

## The name in memory at `at`, up to the character that has bit 7.
func nameAt(at)
    var codes = []
    var a = at
    while #codes < 64 do
        var c = read8(a)
        codes.push(c)
        if (c & 0x80) <> 0 then
            break
        end
        a += 1
    end
    return zxName(codes)
end

## Returns from the routine the machine took over: the caller's address off the stack.
func returnFromTrap()
    regPC = pop16()
end

func chooseTape()
    var de = getDE()
    tapeNamed = (rg[3] & 0x80) == 0
    tapeCurrent = tapeBytes
    if tapeNamed then
        tapeCurrent = nil
        if tapeLibrary <> nil then
            tapeCurrent = tapeLibrary(nameAt(de))
        end
    end
    tapePos = 1
end

func tapeTrap(pc)
    switch pc
    case LOAD_WAIT
        chooseTape()
        if tapeCurrent == nil then
            return nil
        end
        regPC = 0x0364
        return 20
    case LOAD_BYTE
        if tapeCurrent == nil then
            return nil
        end
        var from = read16(regSP)
        var c = 0
        if from == LOAD_NAME_RETURN then
            if tapeNamed then
                c = read8(getHL())
            else
                c = 0x80
            end
        elseif from == LOAD_DATA_RETURN and tapePos <= #tapeCurrent then
            c = tapeCurrent[tapePos]
            tapePos += 1
        else
            return nil
        end
        rg[2] = c
        rg[1] = 0
        rg[7] = FC
        returnFromTrap()
        return 40
    case SAVE_LEADER
        recName = nil
        recNameCodes = []
        recBytes = []
        recTotal = 0
        rg[3] = 0
        rg[4] = 0
        rg[1] = 0
        rg[8] = 0
        rg[7] = FZ
        regPC = 0x030B
        return 20
    end
    var b = read8(getHL())
    if recName == nil then
        recNameCodes.push(b)
        if (b & 0x80) <> 0 then
            recName = zxName(recNameCodes)
            recTotal = read16(E_LINE) - SAVE_DATA_START
        end
    else
        recBytes.push(b)
        if #recBytes == recTotal and tapeWritten <> nil then
            tapeWritten(recName, recBytes)
        end
    end
    rg[4] = 0
    rg[7] = FZ | FC
    returnFromTrap()
    return 40
end

## The four routines of the ROM are the machine's from power-on.
func tapeTraps()
    for i = 1, 0x400 do
        trapTab[i] = false
    end
    for a in [SAVE_LEADER, SAVE_BYTE, LOAD_WAIT, LOAD_BYTE] do
        trapTab[a + 1] = true
    end
    trapHook = tapeTrap
    recName = nil
    recBytes = []
end

## Puts a tape in the drive, at its start.
func tapeInsert(bytes)
    tapeBytes = bytes
    tapeCurrent = nil
    tapePos = 1
end

func tapeEject()
    tapeBytes = nil
    tapeCurrent = nil
    tapePos = 1
end

## Whether the tape in the drive has been read to its end (true with no tape).
func tapeFinished()
    return tapeBytes == nil or (tapeCurrent <> nil and tapePos > #tapeCurrent)
end
