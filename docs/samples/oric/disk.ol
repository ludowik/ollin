## The Microdisc, the disk drive of the Oric: its controller chip (a WD1793) and the few gates around it, at 0310-0318, and the disk images (.dsk) it reads. The drive also
## frees the 16 KB of RAM that the ROM hides at C000 (bus.ol). Registers:
##  - 0310 command (write) and status (read), 0311 track, 0312 sector, 0313 data;
##  - 0314 write: bit 0 lets the end of a command raise the IRQ, bit 1 shows the BASIC ROM (0: the RAM under it), bit 4 is the side, bits 5 and 6 the drive (only the first is there), bit 7 hides the drive's ROM; read: bit 7 is 0 when a command has ended;
##  - 0318 read: bit 7 is 0 when a byte is waited for or ready.
##
## The drive's own 8 KB ROM is not here: a ROM of traps is in its place (`driveRom`). What the real one does at power-on is done by `diskBoot`, and the programs that restart the machine
## jump to its first instruction, which `romTrap` (session.ol) takes for a restart. A program that calls anything else in it is stopped with a message.
##
## What a program writes changes the image in memory and is noted sector by sector (`diskChanges`), for whoever keeps it; the formatting of a track is not done.
##
## The drive waits for the program: the next byte comes BYTE_CYCLES after the last one was taken, so none is ever lost, and the head moves at once.

import "cpu6502.ol"
import "../lib/keep.ol"

const DISK_MARK = "MFM_DISK"
const DISK_HEADER = 256
const TRACK_BYTES = 6400
const BYTE_CYCLES = 32
const START_CYCLES = 60         ## from a command to its first byte
const END_CYCLES = 32           ## from the last byte, or a move of the head, to the end of the command
const TURN_CYCLES = 200000      ## a turn of the disk
const HOLE_CYCLES = 4000        ## the part of it when the index hole is seen

const ST_BUSY = 0x01
const ST_DRQ = 0x02
const ST_INDEX = 0x02           ## for a move of the head
const ST_TRACK0 = 0x04
const ST_NOT_FOUND = 0x10
const ST_HEAD = 0x20

const DISK_REGS = 0x0310
const DISK_CONTROL = 0x0314
const DISK_REQUEST = 0x0318

global diskBytes = nil          ## the image in the drive, or nil: there is no drive then
global diskTracks = 0
global diskSides = 0

global fdStatus = 0             ## what the status is once the command has ended; until then it is busy
global fdTrack = 0
global fdSector = 0
global fdData = 0
global fdControl = 0
global fdHead = 0               ## the track the head is on, which the track register only follows
global fdStepIn = false
global fdMoved = false          ## the last command moved the head: the status then has other bits
global fdEnded = false          ## INTRQ, the line to the processor when bit 0 of the control register lets it through
global fdOp = ""                ## "read", "write" or "" for none
global fdMany = false           ## the command goes on with the sectors that follow
global fdAt = 0                 ## where the next byte is in the image
global fdLeft = 0
global fdByteDue = NEVER        ## when the next byte is there, and when the command ends
global fdStart = 0              ## where the sector being read or written begins
global diskChanges = {}         ## place of a sector in the image -> its size, for every sector that is not as in the file
global diskChanged = nil        ## when the last one was written (totalCycles), nil once it is kept
global keptRam = nil            ## what the RAM of the program held before the start that is going on, nil outside one
global fdSectors = {}           ## track of the image -> its sectors: number -> [place of the header, place of the data, size]

func isDisk(bytes)
    if #bytes < DISK_HEADER + TRACK_BYTES then
        return false
    end
    for i = 1, #DISK_MARK do
        if bytes[i] <> DISK_MARK.code(i) then
            return false
        end
    end
    return true
end

func diskInsert(bytes)
    diskBytes = bytes
    diskSides = word16(bytes, 9)
    diskTracks = word16(bytes, 13)
    fdSectors = {}
    diskChanges = {}
    diskChanged = nil
end

func diskEject()
    diskBytes = nil
    fdSectors = {}
    banks = nil
    keptRam = nil
end

func controllerIdle(ended)
    fdOp = ""
    fdEnded = ended
    fdByteDue = NEVER
    extraDue = NEVER
end

func diskReset()
    fdStatus = 0
    fdTrack = 0
    fdSector = 1
    fdData = 0
    fdControl = 0x02
    fdHead = 0
    fdStepIn = false
    fdMoved = true
    controllerIdle(false)
end

func markAt(at, kind)
    return diskBytes[at] == 0xA1 and diskBytes[at + 1] == 0xA1 and diskBytes[at + 2] == 0xA1 and diskBytes[at + 3] == kind
end

## The sectors under the head: a track is raw, each sector being a header (A1 A1 A1 FE, track, side, number, size) then its data (A1 A1 A1 FB).
func sectorsOf(track, side)
    var n = side * diskTracks + track
    if track >= diskTracks or side >= diskSides or (fdControl & 0x60) <> 0 then
        return {}
    end
    if fdSectors[n] == nil then
        var found = {}
        var at = DISK_HEADER + n * TRACK_BYTES + 1
        var last = math.min(at + TRACK_BYTES, #diskBytes) - 8
        var header = nil
        while at <= last do
            if markAt(at, 0xFE) then
                header = at + 4
                at += 10
            elseif header <> nil and (markAt(at, 0xFB) or markAt(at, 0xF8)) then
                var size = 128 << (diskBytes[header + 3] & 3)
                found[diskBytes[header + 2]] = [header, at + 4, size]
                header = nil
                at += 4 + size
            else
                at += 1
            end
        end
        fdSectors[n] = found
    end
    return fdSectors[n]
end

func sideNow()
    return (fdControl >> 4) & 1
end

func endSoon(status)
    fdOp = ""
    fdByteDue = NEVER
    fdStatus = status
    extraDue = totalCycles + END_CYCLES
end

## The end of the command, when it is due.
func diskSync()
    if totalCycles >= extraDue then
        controllerIdle(true)
    end
end

func moveHead(track, command)
    fdMoved = true
    fdHead = math.clamp(track, 0, math.max(diskTracks - 1, 0))
    endSoon((command & 8) <> 0 and ST_HEAD or 0)
end

func openSector()
    var s = sectorsOf(fdHead, sideNow())[fdSector]
    if s == nil then
        return false
    end
    fdStart = s[2]
    fdAt = fdStart
    fdLeft = s[3]
    return true
end

func diskCommand(v)
    controllerIdle(false)
    var kind = v >> 4
    if kind < 8 then
        if kind == 0 then
            fdTrack = 0
            moveHead(0, v)
        elseif kind == 1 then
            fdTrack = fdData
            moveHead(fdData, v)
        else
            if kind >= 4 then
                fdStepIn = kind < 6
            end
            var step = fdStepIn and 1 or -1
            if (kind & 1) <> 0 then
                fdTrack = (fdTrack + step) & 0xFF
            end
            moveHead(fdHead + step, v)
        end
        return
    end
    if kind == 0xD then
        fdMoved = true
        fdStatus = 0
        fdEnded = (v & 0xF) <> 0
        return
    end
    fdMoved = false
    if kind < 0xC then
        fdMany = (kind & 1) <> 0
        if not openSector() then
            endSoon(ST_NOT_FOUND)
            return
        end
        fdOp = kind < 0xA and "read" or "write"
    elseif kind == 0xC then
        var under = sectorsOf(fdHead, sideNow()).values()
        if #under == 0 then
            endSoon(ST_NOT_FOUND)
            return
        end
        fdAt = under[1 + (totalCycles // 6000) % #under][1]
        fdLeft = 6
        fdMany = false
        fdOp = "read"
    else
        endSoon(ST_NOT_FOUND)
        return
    end
    fdByteDue = totalCycles + START_CYCLES
end

## A byte has been taken or given: the next one, the next sector or the end.
func byteDone()
    fdAt += 1
    fdLeft -= 1
    fdByteDue = totalCycles + BYTE_CYCLES
    if fdLeft == 0 then
        if fdOp == "write" then
            diskChanges[fdStart] = fdAt - fdStart
            diskChanged = totalCycles
        end
        if fdMany then
            fdSector = (fdSector + 1) & 0xFF
            if openSector() then
                return
            end
        end
        endSoon(0)
    end
end

func byteWaits()
    return totalCycles >= fdByteDue
end

func statusNow()
    var s = (fdOp <> "" or extraDue <> NEVER) and ST_BUSY or fdStatus
    if fdMoved then
        if fdHead == 0 then
            s = s | ST_TRACK0
        end
        if totalCycles % TURN_CYCLES < HOLE_CYCLES then
            s = s | ST_INDEX
        end
    elseif byteWaits() then
        s = s | ST_DRQ
    end
    return s
end

func diskRead(a)
    diskSync()
    if a == DISK_REGS then
        fdEnded = false
        return statusNow()
    elseif a == DISK_REGS + 1 then
        return fdTrack
    elseif a == DISK_REGS + 2 then
        return fdSector
    elseif a == DISK_REGS + 3 then
        if fdOp == "read" and byteWaits() then
            fdData = diskBytes[fdAt]
            byteDone()
        end
        return fdData
    elseif a == DISK_CONTROL then
        return fdEnded and 0x7F or 0xFF
    elseif a == DISK_REQUEST then
        return byteWaits() and 0x7F or 0xFF
    end
    return 0xFF
end

func controlWrite(v)
    fdControl = v
    showBanks((v & 2) <> 0, (v & 0x80) == 0)
end

func diskWrite(a, v)
    diskSync()
    if a == DISK_REGS then
        diskCommand(v)
    elseif a == DISK_REGS + 1 then
        fdTrack = v
    elseif a == DISK_REGS + 2 then
        fdSector = v
    elseif a == DISK_REGS + 3 then
        fdData = v
        if fdOp == "write" and byteWaits() then
            diskBytes[fdAt] = v
            byteDone()
        end
    elseif a == DISK_CONTROL then
        controlWrite(v)
    end
end

## The sectors that are not as in the file: [place, bytes] each.
func changedSectors()
    var list = []
    for at, size in diskChanges do
        list.push([at, blockOf(diskBytes, at, size)])
    end
    return list
end

## Puts back in the image what `changedSectors` gave.
func applySectors(list)
    for s in list do
        if s[1] > DISK_HEADER and s[1] + #s[2] - 1 <= #diskBytes then
            diskBytes.overwrite(s[1], s[2])
            diskChanges[s[1]] = #s[2]
        end
    end
end

## The controller, for a snapshot of the machine; the disk itself is not part of it: going back to a snapshot does not undo what was written since.
func diskState()
    return {status: fdStatus, track: fdTrack, sector: fdSector, data: fdData, control: fdControl, head: fdHead, stepIn: fdStepIn, moved: fdMoved, ended: fdEnded, op: fdOp,
            many: fdMany, start: fdStart, at: fdAt, left: fdLeft, byteDue: fdByteDue, due: extraDue}
end

func diskStateValid(s)
    var byte = [0, 0xFF]
    var place = [0, #diskBytes + 1]
    var moment = [0, NEVER]
    return isShaped(s, ["stepIn", "moved", "ended", "many"], {status: byte, track: byte, sector: byte, data: byte, control: byte, head: byte, start: place, at: place,
        left: [0, 0x400], byteDue: moment, due: moment}, {}) and isOneOf(s.op, ["", "read", "write"])
        and (s.op == "" or s.at > DISK_HEADER and s.left > 0 and s.at + s.left <= #diskBytes + 1 and s.start <= s.at)
end

func diskRestore(s)
    fdStatus = s.status
    fdTrack = s.track
    fdSector = s.sector
    fdData = s.data
    fdHead = s.head
    fdStepIn = s.stepIn
    fdMoved = s.moved
    fdEnded = s.ended
    fdOp = s.op
    fdMany = s.many
    fdStart = s.start
    fdAt = s.at
    fdLeft = s.left
    fdByteDue = s.byteDue
    extraDue = s.due
    controlWrite(s.control)
    keptRam = nil
end

const KEPT_FROM = 0x0600         ## the RAM of a program, between the start of a BASIC program and the characters of the screen
const KEPT_TO = 0xB3FF

## BASIC runs first, to get the machine ready for the disk. It tests the memory, and so writes over it, which the drive's ROM does not do: a program can leave a word there for its next
## start. What was there is kept, and `diskBoot` puts it back.
func keepRam()
    keptRam = memCopy(KEPT_FROM, KEPT_TO - KEPT_FROM + 1)
end

## The program jumped to the entry of the drive's ROM: the machine starts again from the BASIC ROM, its RAM being kept.
func diskRestart()
    keepRam()
    diskReset()
    showBanks(true, false)
    fI = 1
    regPC = read16(0xFFFC)
    for a = 0xBB80, 0xBFDF do       ## the text screen: its "Ready" would pass for the one the boot ends with
        write8(a, 0x20)
    end
end

const BOOT_SECTOR = 2
const BOOT_HEADER = 21          ## what comes before the program in that sector
const BOOT_AT = 0xB900
const BOOT_START = 0xB902
const PRINT_COUNT = 0x88        ## a cell of BASIC's that the drive finds at 0, since it starts the disk before BASIC has printed anything; loaders take it for 256

const DRIVE_CELLS = 0x100       ## the first page of the RAM under the ROM
const MODEL_CELL = 7            ## there, the ROM of the machine: 0 for an Oric-1, 1 for an Atmos

## What the drive's ROM does once BASIC is ready: the second sector of the disk is put in memory and run. The system goes on with the variables the ROM leaves at C000 (the number of the
## drive, 0, is the first), which a program that restarts the machine has written over.
func diskBoot()
    var s = sectorsOf(0, 0)[BOOT_SECTOR]
    if s == nil then
        throw "this disk does not start by itself"
    end
    if keptRam <> nil then
        mem.overwrite(KEPT_FROM + 1, keptRam)
        keptRam = nil
    end
    mem.overwrite(BOOT_AT + 1, diskBytes, s[2] + BOOT_HEADER, s[3] - BOOT_HEADER)
    write8(PRINT_COUNT, 0)
    banks[BANK_RAM].overwrite(1, [0].repeat(DRIVE_CELLS))
    banks[BANK_RAM][MODEL_CELL + 1] = 1
    regPC = BOOT_START
end

const DRIVE_ENTRY = 0xEB7E
const DRIVE_TRAP = 0x02         ## an opcode that halts the 6502: `trapHook` is told

## The 16 KB from C000 with the traps in the upper half, whose reset vector is the entry.
func driveRom()
    var rom = [DRIVE_TRAP].repeat(0x4000)
    rom[0x3FFD] = DRIVE_ENTRY & 0xFF
    rom[0x3FFE] = DRIVE_ENTRY >> 8
    return rom
end
