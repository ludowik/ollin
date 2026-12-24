## The disk drive (disk.ol) and the RAM under the ROM (bus.ol): the controller register by register, then a small disk made here that starts, reads a sector and restarts the machine.
import "session.ol"
import "saves.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"

const TRACKS = 3
const SIDES = 2
const SECTORS = 4

func dataByte(track, side, sector, i)
    return (track * 64 + side * 32 + sector * 8 + i) & 0xFF
end

## An image in the raw format of the .dsk files; `boot` is the program of the second sector.
func makeDisk(boot)
    var bytes = [0].repeat(256)
    var mark = "MFM_DISK"
    for i = 1, 8 do
        bytes[i] = mark.code(i)
    end
    bytes[9] = SIDES
    bytes[13] = TRACKS
    bytes[17] = 1
    for side = 0, SIDES - 1 do
        for track = 0, TRACKS - 1 do
            var raw = [0x4E].repeat(6400)
            var at = 60
            for sector = 1, SECTORS do
                var head = [0xA1, 0xA1, 0xA1, 0xFE, track, side, sector, 1, 0x12, 0x34]
                for i = 1, #head do
                    raw[at + i] = head[i]
                end
                at += 40
                var mark = [0xA1, 0xA1, 0xA1, 0xFB]
                for i = 1, 4 do
                    raw[at + i] = mark[i]
                end
                for i = 0, 255 do
                    var v = dataByte(track, side, sector, i)
                    if track == 0 and side == 0 and sector == 2 then
                        v = i >= 23 and boot[i - 22] or 0
                    end
                    raw[at + 5 + i] = v or 0
                end
                at += 320
            end
            bytes = bytes.concat(raw)
        end
    end
    return bytes
end

const ROM = file.read("roms/atmos.rom")

func waitFor(ready)
    var n = 0
    while not ready() and n < 2000 do
        totalCycles += 4
        diskSync()
        n += 1
    end
    return n * 4
end
func byteReady()
    return ioRead(0x0318) < 0x80
end
func ended()
    return ioRead(0x0314) < 0x80
end

## The bytes a command gives until it ends.
func takeAll()
    var got = []
    while true do
        waitFor(func() return byteReady() or ended() end)
        if not byteReady() then
            return got
        end
        got.push(ioRead(0x0313))
        if #got > 5000 then
            return got
        end
    end
end
func command(v)
    ioWrite(0x0310, v)
end
func seek(track)
    ioWrite(0x0313, track)
    command(0x18)
    waitFor(ended)
end

check("a tape is not a disk", isDisk(file.read("programs/colours.tap")), false)
check("nor is a short file with the mark", isDisk([77, 70, 77, 95, 68, 73, 83, 75]), false)
powerOn(ROM, nil)
check("without a drive its registers are the open bus", ioRead(0x0314), 0xFF)
ioWrite(0x0314, 0)
check("and writing them shows no RAM", basicShown(), true)

var disk = makeDisk([0x4C, 0x02, 0xB9])
check("the image is known", isDisk(disk), true)
powerOn(ROM, disk)
check("the drive takes it", [diskSides, diskTracks].join(","), "2,3")

## ── The head ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
seek(2)
check("a seek moves the head", fdHead, 2)
check("the track register follows it", ioRead(0x0311), 2)
check("the end is told", ended(), true)
var st = ioRead(0x0310)
check("the status is neither busy nor on track 0", st & (ST_BUSY | ST_TRACK0), 0)
check("reading it takes the end away", ended(), false)
command(0x68)
check("a step out is busy", ioRead(0x0310) & ST_BUSY, 1)
waitFor(ended)
check("without the update bit the register stays", [fdHead, fdTrack].join(","), "1,2")
command(0x38)
waitFor(ended)
check("a step goes the same way, and the register with it", [fdHead, fdTrack].join(","), "0,1")
check("track 0 is seen", ioRead(0x0310) & ST_TRACK0, ST_TRACK0)
command(0x58)
waitFor(ended)
check("a step in", [fdHead, fdTrack].join(","), "1,2")
seek(200)
check("the head stops at the last track", fdHead, 2)
command(0x08)
waitFor(ended)
check("a restore goes back to track 0", [fdHead, fdTrack].join(","), "0,0")

## ── Reading ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
func expected(track, side, sector)
    var b = []
    for i = 0, 255 do
        b.push(dataByte(track, side, sector, i))
    end
    return b.join(",")
end
ioWrite(0x0312, 3)
command(0x88)
check("no byte is there at once", byteReady(), false)
check("a sector is read", takeAll().join(","), expected(0, 0, 3))
check("the end of a read has nothing wrong", ioRead(0x0310), 0)
seek(1)
ioWrite(0x0314, 0x96)
ioWrite(0x0312, 1)
command(0x88)
check("the control register chooses the side", takeAll().join(","), expected(1, 1, 1))
ioWrite(0x0314, 0x86)
ioWrite(0x0312, 3)
command(0x98)
check("a read of several goes on to the last", takeAll().join(","), expected(1, 0, 3) + "," + expected(1, 0, 4))
check("and leaves the sector after it", fdSector, SECTORS + 1)
ioWrite(0x0312, 9)
command(0x88)
check("a sector that is not there gives nothing", #takeAll(), 0)
check("and says so", ioRead(0x0310) & ST_NOT_FOUND, ST_NOT_FOUND)
ioWrite(0x0312, 1)
ioWrite(0x0314, 0xA6)
command(0x88)
check("the second drive has no disk", #takeAll(), 0)
ioWrite(0x0314, 0x86)
command(0xC0)
var id = takeAll()
check("the address of a sector has six bytes, the track first", [#id, id[1], id[2], id[4]].join(","), "6,1,0,1")

## ── Writing ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
func writeSector(number)
    ioWrite(0x0312, number)
    command(0xA8)
    for i = 0, 255 do
        waitFor(byteReady)
        ioWrite(0x0313, 255 - i)
    end
    waitFor(ended)
end

var asInFile = diskBytes.copy()
writeSector(2)
check("a write ends after the sector", ended() and fdOp == "", true)
ioWrite(0x0312, 2)
command(0x88)
var back = takeAll()
check("what was written is read back", [back[1], back[2], back[256]].join(","), "255,254,0")
ioWrite(0x0312, 3)
command(0x88)
check("and the next sector is as it was", takeAll().join(","), expected(1, 0, 3))

## ── What was written is kept ────────────────────────────────────────────────────────────────────────────────────────────────
var kept = nil
diskKept = func(w)
    kept = w
    saveDisk("test", w)
end
writeSector(2)
booting = false
machineRun(DISK_QUIET // 2)
runSession(0)
check("a disk is not kept at once: the program may still be writing", kept, nil)
machineRun(DISK_QUIET)
runSession(0)
check("it is a moment later, the sector that was written alone", [kept.count, #kept.sectors, #kept.sectors[1][2]].join(","), "1,1,256")
kept = nil
machineRun(DISK_QUIET * 2)
runSession(0)
check("once", kept, nil)
powerOn(ROM, asInFile, savedDisk("test"))
ioWrite(0x0313, 1)
command(0x18)
waitFor(ended)
ioWrite(0x0312, 2)
command(0x88)
back = takeAll()
check("the disk that is started again holds it", [back[1], back[2], back[256], diskCount].join(","), "255,254,0,1")
check("and it will be kept again with what is written next", #changedSectors(), 1)
data.set("disk.test", {count: 1, sectors: [[300, "0G"]]})
check("what is not bytes is not put back", savedDisk("test"), nil)
data.set("disk.test", {count: 1, sectors: ["x"]})
check("nor what is not a sector", savedDisk("test"), nil)
powerOn(ROM, makeDisk([0x4C, 0x02, 0xB9]), {count: 1, sectors: [[#disk, [1, 2]], [9, [7]]]})
check("a place that is not in the tracks is left out", [#diskBytes, diskBytes[9], #changedSectors()].join(","), "{#disk},2,0")
forgetDisk("test")
check("and it can be forgotten", [savedDisk("test") == nil, diskWritten("test")].join(","), "true,false")
powerOn(ROM, disk)

## ── The interrupt ───────────────────────────────────────────────────────────────────────────────────────────────────────────
command(0x88)
command(0xD0)
check("a command can be stopped without a word", [fdOp == "", ended()].join(","), "true,false")
ioWrite(0x0314, 0x87)
command(0x08)
check("no interrupt before the end", irqLine, false)
fastCpu = true
regPC = 0x0400
fI = 1
for i = 0, 200 do
    mem[0x0400 + i + 1] = 0xEA
end
machineRun(200)
check("the end raises it, though the program does not look at the drive", irqLine, true)
ioRead(0x0310)
check("reading the status lowers it", irqLine, false)
command(0x08)
fI = 0
machineRun(200)
check("the program is interrupted at that moment, not when the run is over", [fI, regPC < 0x0400 or regPC >= 0xC000].join(","), "1,true")
ioRead(0x0310)
ioWrite(0x0314, 0x86)
command(0x08)
machineRun(200)
check("and it is not raised when it is not asked for", irqLine, false)

## ── The RAM under the ROM ───────────────────────────────────────────────────────────────────────────────────────────────────
var romByte = read8(0xC000)
var romTop = read8(0xFFFC)
write8(0xC000, romByte ^ 0xFF)
check("the ROM is not written", read8(0xC000), romByte)
ioWrite(0x0314, 0x84)
write8(0xC000, 0x5A)
write8(0xFFFC, 0xA5)
check("the RAM is", [read8(0xC000), read8(0xFFFC)].join(","), "90,165")
ioWrite(0x0314, 0x86)
check("the ROM comes back", [read8(0xC000), read8(0xFFFC)].join(","), "{romByte},{romTop}")
ioWrite(0x0314, 0x04)
check("the drive's ROM covers the upper half only", [read8(0xC000), read16(0xFFFC)].join(","), "90,{0xEB7E}")
ioWrite(0x0314, 0x84)
check("and the RAM is found as it was left", [read8(0xC000), read8(0xFFFC)].join(","), "90,165")

## ── A disk that starts ──────────────────────────────────────────────────────────────────────────────────────────────────────
## It counts its starts at 9FFF, keeps what it finds in the variables of the drive, writes over them, and restarts the machine through the ROM of the drive the first time.
const STARTS = 0x9FFF
var program = [
    0x78,                       ## SEI
    0xA9, 0x84, 0x8D, 0x14, 0x03,   ## LDA #84, STA 0314: the RAM
    0xAD, 0x00, 0xC0, 0x8D, 0x00, 0x90,     ## C000 to 9000
    0xAD, 0x07, 0xC0, 0x8D, 0x01, 0x90,     ## C007 to 9001
    0xA5, 0x88, 0x8D, 0x02, 0x90,   ## 88 to 9002
    0xA9, 0x77, 0x8D, 0x00, 0xC0, 0x8D, 0x07, 0xC0,
    0xEE, 0xFF, 0x9F,           ## INC 9FFF
    0xAD, 0xFF, 0x9F, 0xC9, 0x02, 0xF0, 0x08,   ## twice: to the end
    0xA9, 0x04, 0x8D, 0x14, 0x03,   ## the ROM of the drive
    0x6C, 0xFC, 0xFF,           ## JMP (FFFC)
    0x4C, 0x33, 0xB9]           ## for ever
powerOn(ROM, makeDisk(program))
func runUntilStarts(n)
    for i = 1, 60 do
        runSession(FRAME_CYCLES)
        psgDiscard()
        if mem[STARTS + 1] == n and not booting then
            return true
        end
    end
    return false
end
check("the machine starts the disk by itself", runUntilStarts(1) or mem[STARTS + 1] > 0, true)
check("the drive is number 0, on an Atmos, and BASIC has printed nothing", [mem[0x9001], mem[0x9002], mem[0x9003]].join(","), "0,1,0")
mem[0x9002] = 0xEE
check("it starts again through the ROM of the drive, and the memory of the program is kept", runUntilStarts(2), true)
check("the variables of the drive are made again", [mem[0x9001], mem[0x9002], mem[0x9003]].join(","), "0,1,0")

## ── A snapshot ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
quickOpen("disk test")
ioWrite(0x0314, 0x84)
write8(0xD000, 0x11)
fI = 1
ioWrite(0x0312, 3)
command(0x88)
var head = [0, 0, 0]
for i = 1, 3 do
    waitFor(byteReady)
    head[i] = ioRead(0x0313)
end
quickSave()
check("a snapshot in the middle of a sector is good", quickValid(quick), true)
var rest = takeAll().join(",")
write8(0xD000, 0x22)
write8(0xE000, 0x33)
ioWrite(0x0314, 0x86)
quickLoad()
check("the RAM is seen again, as it was", [basicShown(), read8(0xD000)].join(","), "false,17")
check("and the sector goes on from where it was", takeAll().join(","), rest)
ioWrite(0x0314, 0x86)
check("the ROM is still there", read8(0xC000), romByte)
quickLoad()
check("nothing was saved on the disk since", savedSinceQuick(), false)
writeSector(3)
quickLoad()
check("a snapshot does not undo what the disk holds, and it is told that it is older", [savedSinceQuick(), diskChanged == nil].join(","), "true,true")
var state = data.get(quickKey())
state.machine.disk.left += #diskBytes
check("more bytes than there can be in a sector are not trusted", quickValid(state), false)
state = data.get(quickKey())
state.machine.disk.at = #diskBytes
check("nor a sector that goes past the end of the disk", quickValid(state), false)
state.machine.disk.at = 0
check("nor one that is before its start", quickValid(state), false)
state.machine.disk = nil
check("nor a snapshot without the drive", quickValid(state), false)
quickForget()

ioWrite(0x0314, 0x04)
regPC = 0xE000
var said = ""
try
    machineRun(10)
catch e
    said = "{e}"
end
check("another call of that ROM is told", said.find("needs the ROM of the drive") <> nil, true)

powerOn(ROM, file.read("programs/colours.tap"))
ioWrite(0x0311, 5)
check("a tape afterwards finds no drive", ioRead(0x0311), 0xFF)
quickSave()
check("nor has its snapshot", [quick.machine.disk == nil, quickValid(quick), savedSinceQuick()].join(","), "true,true,false")
check("and the ROM in its place", [basicShown(), read8(0xC000)].join(","), "true,{romByte}")
## ── The disks of the menu start ─────────────────────────────────────────────────────────────────────────────────────────────
const START_IMAGES = 400
for entry in DISKS do
    powerOn(file.read("roms/atmos.rom"), file.read(entry[2]))
    for i = 1, START_IMAGES do
        runSession(FRAME_CYCLES)
        psgDiscard()
    end
    check("{entry[1]} loads itself from its disk", not booting and fdHead > 0 and not onScreen("Ready"), true)
end
powerOn(ROM, nil)

print("oric disk: ALL GREEN")
