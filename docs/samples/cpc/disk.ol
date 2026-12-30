## The disk drive of the CPC: its controller, a NEC 765, and the disk images (.dsk, the plain and the extended kind) it reads. The first drive is the only one there is.
## Ports: FA7E starts and stops the motor (bit 0); FB7E reads the status of the controller; FB7F is where the bytes of a command, of the data and of the result go by.
##
## A command is a few bytes that the program sends, then the data, then a few bytes of result that it reads. The chip is never told that the program has had enough (the line for it is not wired on the
## CPC), so a reading always ends as an error, "end of cylinder" (EN), which every program takes for a success.
##
## The drive waits for the program: a byte is there as soon as it is asked for and the head moves at once. But a program that stops taking bytes for LATE_T finds the command ended by an overrun, as it
## would have been: some protections ask for more than they read.
##
## Protected disks have sectors with odd numbers and sizes, marked as faulty, or weak ones that never read twice the same: the extended images say so, and it is given back as it is.
## What a program writes is kept sector by sector (../lib/diskstore.ol). A track can be formatted only as it already is, and the marks of a faulty or of a deleted
## sector that a program writes last until the disk is put in again.

import "../lib/diskstore.ol"

const PLAIN_MARK = "MV - CPC"
const EXTENDED_MARK = "EXTENDED"
const DISK_HEADER = 256
const TRACK_HEADER = 256
const SECTOR_INFO = 24          ## where the list of the sectors is in the header of a track
const BOTH_SIDES = 0x80         ## in the first byte of a command: it goes on with the other side
const GAP_BYTE = 0x4E           ## what lies between the sectors
const LATE_T = 20000

const MAIN_READY = 0x80         ## the main status: a byte can go by
const MAIN_TO_CPU = 0x40        ## towards the processor
const MAIN_DATA = 0x20          ## it is one of the data
const MAIN_BUSY = 0x10

const ABNORMAL = 0x40           ## first byte of a result: the command did not end by itself, or
const INVALID = 0x80
const SEEK_END = 0x20
const NOT_READY = 0x08
const END_OF_TRACK = 0x80       ## the second
const DATA_ERROR = 0x20
const OVERRUN = 0x10
const NO_DATA = 0x04
const NOT_WRITABLE = 0x02
const NO_MARK = 0x01
const DELETED = 0x40            ## the third
const WRONG_TRACK = 0x10

## How many bytes each command has, by its five low bits (1 for the ones that do not exist).
const COMMAND_SIZES = {[2]: 9, [3]: 3, [4]: 2, [5]: 9, [6]: 9, [7]: 2, [8]: 1, [9]: 9, [10]: 2, [12]: 9, [13]: 6, [15]: 3}

global diskTracks = []          ## track * sides + side -> its sectors, in the order they go by: {c, h, r, n (the header of the sector), st1, st2, at, size (in the image)}
global diskSides = 1

global fdMotor = false
global fdHead = 0               ## the track the head is on
global fdNext = 0               ## the sector that will go by next
global fdPhase = "command"      ## then "read", "write" or "format", then "result"
global fdCommand = []           ## the bytes received
global fdResult = []            ## the bytes of the result still to be read
global fdBuffer = []            ## the data of the sector that goes by
global fdAt = 0
global fdSector = nil           ## it: an entry of `diskTracks`
global fdSeek = 0               ## what the last move of the head has to say, until the program asks; 0 for nothing
global fdDone = 0               ## how many sectors the command has gone through
global fdTaken = false          ## the program has begun to take them, or to give them
global fdTouched = 0            ## when a byte of the data last went by

## ── The image ─────────────────────────────────────────────────────────────────────────────────

func isDisk(bytes)
    return #bytes > DISK_HEADER and (holdsText(bytes, 1, PLAIN_MARK) or holdsText(bytes, 1, EXTENDED_MARK))
end

## The bytes of a sector whose header says `n`.
func sectorSize(n)
    return 128 << math.min(n, 7)
end

func readTrack(bytes, at, extended)
    var sectors = []
    var data = at + TRACK_HEADER
    for s = 0, bytes[at + 21] - 1 do
        var info = at + SECTOR_INFO + 8 * s
        var size = sectorSize(bytes[info + 3])
        if extended then
            size = word16(bytes, info + 6)
        elseif bytes[info + 3] >= 6 then
            size = 0x1800               ## the plain kind has no more of a sector of 8 KB, which no track can hold
        end
        size = math.clamp(#bytes - data + 1, 0, size)
        sectors.push({c: bytes[info], h: bytes[info + 1], r: bytes[info + 2], n: bytes[info + 3], st1: bytes[info + 4], st2: bytes[info + 5], at: data, size: size})
        data += size
    end
    return sectors
end

func diskInsert(bytes, name)
    if not isDisk(bytes) then
        throw "not the image of a CPC disk"
    end
    insertDisk(bytes, DISK_HEADER + 1, name)
    var extended = holdsText(bytes, 1, EXTENDED_MARK)
    diskSides = math.clamp(bytes[50], 1, 2)
    diskTracks = []
    var at = DISK_HEADER + 1
    for t = 0, bytes[49] * diskSides - 1 do
        var size = word16(bytes, 51)
        if extended then
            size = bytes[53 + t] * 256
        end
        diskTracks.push(if size > 0 and at + TRACK_HEADER <= #bytes then readTrack(bytes, at, extended) else [])
        at += size
    end
end

const DATA_SECTORS = 0xC1       ## the number of the first sector of a track, on a disk that keeps no track for a system
const BLANK_TRACKS = 40
const BLANK_SECTORS = 9
const BLANK_FILLER = 0xE5

## A disk as the CPC formats them for data: 178 KB free, the sectors numbered from C1, every other one first so that the system has the time to use one before the next goes by.
func blankDisk()
    var size = TRACK_HEADER + BLANK_SECTORS * 512
    var bytes = [0].repeat(DISK_HEADER)
    putText(bytes, 1, EXTENDED_MARK + " CPC DSK File")
    bytes[49] = BLANK_TRACKS
    bytes[50] = 1
    for t = 0, BLANK_TRACKS - 1 do
        bytes[53 + t] = size // 256
        var track = [0].repeat(TRACK_HEADER)
        putText(track, 1, "Track-Info")
        track[17] = t
        track[22] = BLANK_SECTORS
        for s = 0, BLANK_SECTORS - 1 do
            track.overwrite(1 + SECTOR_INFO + 8 * s, [t, 0, DATA_SECTORS + (s * 5) % BLANK_SECTORS, 2, 0, 0, 0, 2])
        end
        bytes = bytes.concat(track, [BLANK_FILLER].repeat(BLANK_SECTORS * 512))
    end
    return bytes
end

func putText(bytes, at, text)
    for i = 1, text.len() do
        bytes[at + i - 1] = text.code(i)
    end
end

## ── The controller ────────────────────────────────────────────────────────────────────────────

func diskReset()
    fdMotor = false
    fdHead = 0
    fdNext = 0
    fdCommand = []
    fdResult = []
    fdPhase = "command"
    fdSeek = 0
end

func sectorsNow()
    var side = (fdCommand[2] >> 2) & 1
    if side >= diskSides or fdHead * diskSides + side >= #diskTracks then
        return []
    end
    return diskTracks[fdHead * diskSides + side + 1]
end

func unitReady()
    return fdMotor and diskBytes <> nil and (fdCommand[2] & 3) == 0
end

## The sector that goes by next, nil on a track without any.
func nextSector()
    var sectors = sectorsNow()
    if #sectors == 0 then
        return nil
    end
    var s = sectors[1 + fdNext % #sectors]
    fdNext = (fdNext + 1) % #sectors
    return s
end

## The sector that has the header the command asks for: one turn of the disk to find it.
func findSector()
    for i = 1, #sectorsNow() do
        var s = nextSector()
        if s.c == fdCommand[3] and s.h == fdCommand[4] and s.r == fdCommand[5] and s.n == fdCommand[6] then
            return s
        end
    end
    return nil
end

func giveResult(bytes)
    fdResult = bytes
    fdPhase = if #bytes > 0 then "result" else "command"
    fdCommand = []
end

## The end of a command that goes by sectors: the three bytes of status, and the header it stopped at.
func endCommand(st1, st2)
    var st0 = fdCommand[2] & 7
    if st1 <> 0 or st2 <> 0 then
        st0 = st0 | ABNORMAL
    end
    giveResult([st0, st1, st2, fdCommand[3], fdCommand[4], fdCommand[5], fdCommand[6]])
end

## The size of a sector as the command has it.
func askedSize()
    if fdCommand[6] == 0 then
        return fdCommand[9]
    end
    return sectorSize(fdCommand[6])
end

## The bytes a reading of the sector gives. An image that has the sector several times over is that of a weak one: each reading is one of them. One that has less than was asked for goes on with the gap.
func bytesOf(s, size)
    var bytes = [GAP_BYTE].repeat(size)
    bytes.overwrite(1, diskBytes, s.at + sectorSize(s.n) * math.randInt(0, copiesOf(s) - 1), math.min(size, s.size))
    return bytes
end

## How many times the image has the sector.
func copiesOf(s)
    return math.max(1, s.size // sectorSize(s.n))
end

func startData(phase, s, bytes)
    fdPhase = phase
    fdSector = s
    fdBuffer = bytes
    fdAt = 0
    if #bytes == 0 then
        dataDone()
    end
end

## Opens the next sector of a reading or of a writing.
func openSector()
    var kind = fdCommand[1] & 31
    var s = if kind == 2 then nextSector() else findSector()
    if s == nil then
        endCommand(if #sectorsNow() == 0 then NO_MARK else NO_DATA, if trackDiffers() then WRONG_TRACK else 0)
        return
    end
    if kind == 5 or kind == 9 then
        startData("write", s, [0].repeat(askedSize()))
        return
    end
    ## a sector of the other kind than the one the command reads (deleted or not) is passed over, when the command says so
    if (fdCommand[1] & 0x20) <> 0 and ((s.st2 & DELETED) <> 0) <> (kind == 12) then
        sectorDone(0, 0)
        return
    end
    startData("read", s, bytesOf(s, askedSize()))
end

## Whether the headers of the track are of another one than the command asks for.
func trackDiffers()
    for s in sectorsNow() do
        if s.c == fdCommand[3] then
            return false
        end
    end
    return #sectorsNow() > 0
end

## A sector is over: an error ends the command, and so does the last one it asks for.
func sectorDone(st1, st2)
    fdDone += 1
    var last = fdCommand[5] == fdCommand[7]
    if (fdCommand[1] & 31) == 2 then
        last = fdDone >= fdCommand[7]           ## the whole track is read by the count, whatever the numbers
    end
    if st1 <> 0 or st2 <> 0 then
        endCommand(st1, st2)
    elseif last and (fdCommand[1] & BOTH_SIDES) <> 0 and (fdCommand[2] & 4) == 0 and diskSides == 2 then
        fdCommand[2] = fdCommand[2] | 4
        fdCommand[4] = 1
        fdCommand[5] = 1
        openSector()
    elseif last then
        endCommand(END_OF_TRACK, 0)
    else
        fdCommand[5] = (fdCommand[5] + 1) & 0xFF
        openSector()
    end
end

## The last byte of `fdBuffer` has gone by.
func dataDone()
    if fdPhase == "format" then
        formatTrack()
        return
    end
    var s = fdSector
    if fdPhase == "write" then
        var size = math.min(#fdBuffer, s.size)
        for copy = 0, copiesOf(s) - 1 do
            diskBytes.overwrite(s.at + copy * sectorSize(s.n), fdBuffer, 1, size)
        end
        s.st1 = 0
        s.st2 = if (fdCommand[1] & 31) == 9 then DELETED else 0
        sectorWritten(s.at, s.size)
        sectorDone(0, 0)
        return
    end
    var other = if (fdCommand[1] & 31) == 12 then DELETED else 0          ## the mark is an error for the command that does not expect it
    sectorDone(s.st1 & (DATA_ERROR | NO_DATA | NO_MARK), (s.st2 & (DELETED | DATA_ERROR | NO_MARK)) ~ other)
end

## Only the numbers of the sectors come from the program: they must be those the track has already, and it is filled.
func formatTrack()
    var sectors = sectorsNow()
    var count = fdCommand[4]
    var known = #sectors == count
    for i = 0, count - 1 do
        var r = fdBuffer[4 * i + 3]
        known = known and sectors.filter(func(s) return s.r == r and s.n == fdBuffer[4 * i + 4] end).len() == 1
    end
    if known then
        for s in sectors do
            diskBytes.overwrite(s.at, [fdCommand[6]].repeat(s.size))
            sectorWritten(s.at, s.size)
        end
    end
    endCommand(if not known then NOT_WRITABLE else 0, 0)
end

func seekTo(track)
    var unit = fdCommand[2] & 3
    if unit == 0 then
        fdHead = track
        fdNext = 0
        fdSeek = SEEK_END
    else
        fdSeek = ABNORMAL | SEEK_END | NOT_READY | unit
    end
    giveResult([])
end

func runCommand()
    var unit = if #fdCommand > 1 then fdCommand[2] & 7 else 0
    var kind = fdCommand[1] & 31
    if [2, 5, 6, 9, 10, 12, 13].has(kind) and not unitReady() then
        giveResult([ABNORMAL | NOT_READY | unit, 0, 0, 0, 0, 0, 0])
        return
    end
    switch kind
    case 3                      ## the times of the head, which has none
        giveResult([])
    case 4                      ## what the drive is like: ready, two sides, on the track 0
        giveResult([unit | (if unitReady() then 0x20 else 0) | (if fdHead == 0 then 0x10 else 0) | (if diskSides == 2 then 8 else 0)])
    case 7
        seekTo(0)
    case 15
        seekTo(fdCommand[3])
    case 8
        if fdSeek <> 0 then
            var seek = fdSeek
            fdSeek = 0
            giveResult([seek, fdHead])
        else
            giveResult([INVALID])
        end
    case 10                     ## the header that goes by
        var s = nextSector()
        if s == nil then
            giveResult([ABNORMAL | unit, NO_MARK, 0, 0, 0, 0, 0])
        else
            giveResult([unit, 0, 0, s.c, s.h, s.r, s.n])
        end
    case 13
        fdTaken = false
        startData("format", nil, [0].repeat(4 * fdCommand[4]))
    case 2, 5, 6, 9, 12
        fdTaken = false
        fdDone = 0
        if kind == 2 then
            fdNext = 0
        end
        openSector()
    else
        giveResult([INVALID])
    end
end

func inData()
    return fdPhase <> "command" and fdPhase <> "result"
end

## A program that has left the data for too long, once it has begun to take them, has lost them.
func checkLate()
    if inData() and fdTaken and totalCycles - fdTouched > LATE_T then
        endCommand(OVERRUN, 0)
    end
end

func nextByte()
    fdTaken = true
    fdTouched = totalCycles
    fdAt += 1
end

func mainStatus()
    checkLate()
    switch fdPhase
    case "command"
        return MAIN_READY | (if #fdCommand > 0 then MAIN_BUSY else 0)
    case "result"
        return MAIN_READY | MAIN_TO_CPU | MAIN_BUSY
    case "read"
        return MAIN_READY | MAIN_TO_CPU | MAIN_DATA | MAIN_BUSY
    end
    return MAIN_READY | MAIN_DATA | MAIN_BUSY
end

func dataRead()
    checkLate()
    if fdPhase == "read" then
        nextByte()
        var v = fdBuffer[fdAt]
        if fdAt == #fdBuffer then
            dataDone()
        end
        return v
    elseif fdPhase == "result" then
        var v = fdResult.dequeue()
        if #fdResult == 0 then
            fdPhase = "command"
        end
        return v
    end
    return 0xFF
end

func dataWrite(v)
    checkLate()
    if fdPhase == "command" then
        fdCommand.push(v)
        if #fdCommand >= (COMMAND_SIZES[fdCommand[1] & 31] or 1) then
            runCommand()
        end
    elseif fdPhase == "write" or fdPhase == "format" then
        nextByte()
        fdBuffer[fdAt] = v
        if fdAt == #fdBuffer then
            dataDone()
        end
    end
end

func diskPortIn(port)
    if (port & 0x100) == 0 then
        return 0xFF
    end
    if (port & 1) == 0 then
        return mainStatus()
    end
    return dataRead()
end

func diskPortOut(port, v)
    if (port & 0x100) == 0 then
        fdMotor = (v & 1) <> 0
    elseif (port & 1) <> 0 then
        dataWrite(v)
    end
end

## The controller, for a snapshot of the machine; the disk itself is not part of it: going back to a snapshot does not undo what was written since.
func diskState()
    return {motor: fdMotor, head: fdHead, next: fdNext, phase: fdPhase, command: fdCommand.copy(), result: fdResult.copy(), buffer: fdBuffer.copy(), at: fdAt,
            sector: sectorIndex(), seek: fdSeek, done: fdDone, taken: fdTaken, touched: fdTouched}
end

## The place of the sector that goes by on its track, from 1; 0 for none.
func sectorIndex()
    if fdPhase <> "read" and fdPhase <> "write" then
        return 0
    end
    return sectorsNow().indexOf(fdSector) or 0
end

func isByteList(list, most)
    return typeof(list) == "array" and #list <= most and isBytes(list, #list)
end

func diskStateValid(s)
    if not (isShaped(s, ["motor", "taken"], {head: [0, 255], seek: [0, 255], done: [0, 255], next: [0, 255], at: [0, 0x4000], sector: [0, 255], touched: [0, 1 << 60]}, {})
        and isOneOf(s.phase, ["command", "read", "write", "format", "result"]) and isByteList(s.command, 9) and isByteList(s.result, 7) and isByteList(s.buffer, 0x4000)) then
        return false
    end
    if s.phase == "command" then
        return #s.command < (#s.command > 0 and COMMAND_SIZES[s.command[1] & 31] or 1)
    elseif s.phase == "result" then
        return #s.result > 0
    end
    if #s.command == 0 or #s.command <> COMMAND_SIZES[s.command[1] & 31] or s.at >= #s.buffer then
        return false
    end
    var place = s.head * diskSides + ((s.command[2] >> 2) & 1) + 1
    return s.phase == "format" or (place <= #diskTracks and s.sector >= 1 and s.sector <= #diskTracks[place])
end

func diskRestore(s)
    fdMotor = s.motor
    fdHead = s.head
    fdNext = s.next
    fdPhase = s.phase
    fdCommand = s.command.copy()
    fdResult = s.result.copy()
    fdBuffer = s.buffer.copy()
    fdAt = s.at
    fdSector = if s.sector > 0 then sectorsNow()[s.sector] else nil
    fdSeek = s.seek
    fdDone = s.done
    fdTaken = s.taken
    fdTouched = s.touched
end

## ── What starts a disk ────────────────────────────────────────────────────────────────────────

const SYSTEM_SECTORS = 0x41     ## the number of the first sector says how the disk is laid out: with two tracks for a system, or DATA_SECTORS with none
const ENTRY_BYTES = 32
const RUN_TEXT = "run" + string.fromCode(34)

## The names of the catalogue of the disk, "NAME.EXT", in its order, without the hidden ones unless there are no others.
func catalogue()
    var first = if #diskTracks > 0 and #diskTracks[1] > 0 then diskTracks[1].reduce(func(a, s) return math.min(a, s.r) end, 255) else 0
    var track = if first == SYSTEM_SECTORS then 2 else 0
    var shown = []
    var hidden = []
    for i = 0, 3 do
        var found = if #diskTracks > track * diskSides then diskTracks[track * diskSides + 1].filter(func(s) return s.r == first + i end) else []
        if #found == 1 and found[1].size >= 512 then
            for at = found[1].at, found[1].at + 511, ENTRY_BYTES do
                var name = entryName(at)
                if name <> nil then
                    var list = if (diskBytes[at + 10] & 0x80) <> 0 then hidden else shown
                    if not list.has(name) then
                        list.push(name)
                    end
                end
            end
        end
    end
    return if #shown > 0 then shown else hidden
end

## The name of a file from its entry of the catalogue, nil for an entry that is free, or not the first of its file, or that is a line without a name, or that holds something else.
func entryName(at)
    if diskBytes[at] > 15 or diskBytes[at + 12] <> 0 then
        return nil
    end
    var name = ""
    for i = 1, 11 do
        var c = diskBytes[at + i] & 0x7F
        if c < 32 or c == 127 then
            return nil
        end
        name += (if i == 9 then "." else "") + string.fromCode(c)
    end
    name = name.replace(" ", "")
    return if name <> "." then name else nil
end

## What the player of the time would have typed to start the disk: RUN and the file that looks like its first one, or |CPM for a disk that starts by itself. nil when nothing does.
func startCommand()
    var names = catalogue()
    for kind in [".BAS", ".", ".BIN"] do
        var those = names.filter(func(n) return n.endsWith(kind) end)
        for wanted in ["DISC", "DISK", "-"] do
            for n in those do
                if n.startsWith(wanted) then
                    return RUN_TEXT + n
                end
            end
        end
        if #those > 0 then
            return RUN_TEXT + those[1]
        end
    end
    if #diskTracks > 0 and diskTracks[1].filter(func(s) return s.r == SYSTEM_SECTORS end).len() > 0 then
        return "|cpm"
    end
    return nil
end

