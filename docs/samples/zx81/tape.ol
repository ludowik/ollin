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
import "video.ol"

const SAVE_LEADER = 0x02FC
const SAVE_BYTE = 0x031E
const LOAD_WAIT = 0x0347
const LOAD_BYTE = 0x034C
const LOAD_NAME_RETURN = 0x0369      ## where the routine that reads a byte returns to when it reads the name,
const LOAD_DATA_RETURN = 0x037F      ## and when it reads the program
const SAVE_NAME_RETURN = 0x030E      ## where the routine that sends a byte returns to when it sends the name
const SAVE_DATA_START = 0x4009
const D_FILE = 0x400C
const E_LINE = 0x4014
const NEXT_LINE = 0x4029        ## NXTLIN

global tapeBytes = nil          ## the .P file in the drive (an array of bytes), or nil
global tapeLibrary = nil        ## function(name) -> the bytes of a program of that name, or nil
global tapeWritten = nil        ## function(name, bytes): a program was saved
global tapeCurrent = nil        ## the file being read
global tapePos = 1
global recName = ""             ## the name of the SAVE in progress, and the bytes of the program it has sent so far
global recBytes = []

## The name a program was given on the ZX81 keyboard, which is in memory at `at`, as text: up to the character that has bit 7.
func nameAt(at)
    var name = ""
    for a = at, at + 63 do
        var c = read8(a)
        name += zxChar(c)
        if (c & 0x80) <> 0 then
            break
        end
    end
    return name
end

## Returns from the routine the machine took over: the caller's address off the stack.
func returnFromTrap()
    regPC = pop16()
end

## The LOAD in progress has no name: it reads the tape in the drive, and not one of the library.
func fromDrive()
    return tapeCurrent <> nil and tapeCurrent == tapeBytes
end

func chooseTape()
    tapeCurrent = tapeBytes
    if (rg[3] & 0x80) == 0 then
        tapeCurrent = tapeLibrary?(nameAt(getDE()))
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
        var c = 0x80
        if from == LOAD_DATA_RETURN and tapePos <= #tapeCurrent then
            c = tapeCurrent[tapePos]
            tapePos += 1
        elseif from <> LOAD_NAME_RETURN then
            return nil
        elseif not fromDrive() then
            c = read8(getHL())
        end
        rg[2] = c
        rg[1] = 0
        rg[7] = FC
        returnFromTrap()
        return 40
    case SAVE_LEADER
        recName = nameAt(getHL())
        recBytes = []
        rg[3] = 0
        rg[4] = 0
        rg[1] = 0
        rg[8] = 0
        rg[7] = FZ
        regPC = 0x030B
        return 20
    case SAVE_BYTE
        if read16(regSP) <> SAVE_NAME_RETURN then
            recBytes.push(read8(getHL()))
            if #recBytes == read16(E_LINE) - SAVE_DATA_START then
                tapeWritten?(recName, recBytes)
            end
        end
        rg[4] = 0
        rg[7] = FZ | FC
        returnFromTrap()
        return 40
    end
end

for a in [SAVE_LEADER, SAVE_BYTE, LOAD_WAIT, LOAD_BYTE] do
    trapTab[a + 1] = true
end
trapHook = tapeTrap

## Whether `bytes` are a program as a SAVE makes it: from the system variables up to the end that E_LINE says, or a little more.
func isProgramFile(bytes)
    return #bytes > NEXT_LINE + 2 - SAVE_DATA_START and bytes[1] == 0 and word16(bytes, E_LINE - SAVE_DATA_START + 1) - SAVE_DATA_START <= #bytes
end

## Whether a program starts once it is loaded: the next line to run (NXTLIN) is one of its lines, which end where the display file begins. It is when the SAVE was in the program.
func startsItself(bytes)
    return word16(bytes, NEXT_LINE - SAVE_DATA_START + 1) < word16(bytes, D_FILE - SAVE_DATA_START + 1)
end

## Puts a tape in the drive, at its start (nil: takes out the one that is there).
func tapeInsert(bytes)
    tapeBytes = bytes
    tapeCurrent = nil
    tapePos = 1
end
