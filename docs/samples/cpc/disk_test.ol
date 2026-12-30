## The disk drive of the CPC (disk.ol): the controller, command by command, then the system's own ROM saving, listing and loading a program.

import "disk.ol"
import "cpc_testlib.ol"

func command(bytes)
    for b in bytes do
        check("the controller takes the byte", mainStatus() & 0xC0, 0x80)
        diskPortOut(0xFB7F, b)
    end
end
func result()
    var list = []
    while (diskPortIn(0xFB7E) & 0x70) == 0x50 do
        list.push(diskPortIn(0xFB7F))
    end
    return list.map(func(b) return "{b:02X}" end).join(" ")
end
func take(n)
    var list = []
    while #list < n and (diskPortIn(0xFB7E) & 0x60) == 0x60 do
        list.push(diskPortIn(0xFB7F))
    end
    return list
end
func give(bytes)
    for b in bytes do
        check("a byte is asked for", mainStatus(), 0xB0)
        diskPortOut(0xFB7F, b)
    end
end

machineReset()
data.delete("disk.test")
diskInsert(blankDisk(), "test")
check("a blank disk has 40 tracks of 9 sectors of 512 bytes", [#diskTracks, #diskTracks[40], diskTracks[40][9].size, diskTracks[40][9].at + 511 == #diskBytes].join(","), "40,9,512,true")

command([0x1F])
check("a command that is none", result(), "80")
command([0x08])
check("nothing to say after no move", result(), "80")
command([0x46, 0, 0, 0, 0xC1, 2, 0xC1, 0x2A, 0xFF])
check("with the motor off the drive is not ready", result(), "48 00 00 00 00 00 00")
diskPortOut(0xFA7E, 1)
command([0x04, 0])
check("the drive: ready, on the track 0, one side", result(), "30")
command([0x46, 1, 0, 0, 0xC1, 2, 0xC1, 0x2A, 0xFF])
check("there is no second drive", result(), "49 00 00 00 00 00 00")
command([0x0F, 0, 5])
command([0x08])
check("the head goes to a track", result(), "20 05")
command([0x4A, 0])
check("whose headers go by in their order", result(), "00 00 00 05 00 C1 02")
command([0x4A, 0])
check("one after the other", result(), "00 00 00 05 00 C6 02")
command([0x0F, 1, 20])
command([0x08])
check("a move of the second drive, which is not there, is refused and leaves the first where it is", [result(), fdHead].join(" "), "69 05 5")
command([0x07, 0])
command([0x08])
check("and back", result(), "20 00")

command([0x45, 0, 0, 0, 0xC2, 2, 0xC3, 0x2A, 0xFF])
var written = []
for i = 1, 1024 do
    written.push((i * 7 + i // 256) & 0xFF)
end
give(written)
check("two sectors are written", result(), "40 80 00 00 00 C3 02")
check("they will be kept", [#changedSectors(), diskChanged <> nil].join(","), "2,true")
command([0x46, 0, 0, 0, 0xC2, 2, 0xC3, 0x2A, 0xFF])
check("and read", take(2000).join(",") == written.join(","), true)
check("up to the last one", result(), "40 80 00 00 00 C3 02")
command([0x46, 0, 0, 0, 0xD0, 2, 0xD0, 0x2A, 0xFF])
check("a sector that is not there", result(), "40 04 00 00 00 D0 02")
command([0x46, 0, 3, 0, 0xC1, 2, 0xC1, 0x2A, 0xFF])
check("or on another track", result(), "40 04 10 03 00 C1 02")
command([0x46, 0, 0, 0, 0xC1, 2, 0xC1, 0x2A, 0xFF])
take(10)
totalCycles += LATE_T + 1
check("a program that stops reading has lost the end", result(), "40 10 00 00 00 C1 02")

command([0x42, 0, 0, 0, 0xC1, 2, 3, 0x2A, 0xFF])
check("the whole track is read by the count of its sectors", take(9000).len(), 1536)
result()

func formatWith(first)
    command([0x4D, 0, 2, 9, 0x52, 0x11])
    var ids = []
    for i = 0, 8 do
        ids = ids.concat([0, 0, first + i, 2])
    end
    give(ids)
    return result()
end
check("a track is formatted as it was", formatWith(0xC1), "00 00 00 02 09 52 11")
check("and is empty", [diskBytes[diskTracks[1][1].at], diskBytes[diskTracks[1][9].at + 511]].join(","), "17,17")
check("in another way it is refused", formatWith(0x41), "40 02 00 02 09 52 11")

## A protected disk: sectors that are odd, faulty, deleted, weak. Each is [r, n, st1, st2, its bytes in the image].
func protectedDisk(sectors)
    var bytes = blockOf(blankDisk(), 1, DISK_HEADER)
    bytes[49] = 1
    var track = [0].repeat(TRACK_HEADER)
    track[22] = #sectors
    var data = []
    for i, s in sectors do
        track.overwrite(1 + SECTOR_INFO + 8 * (i - 1), [0, 0, s[1], s[2], s[3], s[4], #s[5] & 0xFF, #s[5] >> 8])
        data = data.concat(s[5])
    end
    data = data.concat([0].repeat(-#data & 0xFF))
    bytes[53] = (#data + TRACK_HEADER) // 256
    return bytes.concat(track, data)
end
diskInsert(protectedDisk([[1, 0, 0, 0, [1].repeat(128)], [2, 2, 0x20, 0x20, [2].repeat(512)], [3, 2, 0, 0x40, [3].repeat(512)], [4, 1, 0x20, 0x20, [4].repeat(256).concat([5].repeat(256), [6].repeat(256))], [5, 3, 0, 0, [7].repeat(600)]]), "")
command([0x46, 0, 0, 0, 1, 0, 1, 0x2A, 0x80])
check("a sector of 128 bytes", [#take(1000), result()].join(" "), "128 40 80 00 00 00 01 00")
command([0x46, 0, 0, 0, 2, 2, 3, 0x2A, 0xFF])
check("a faulty one is read, and stops the reading", [#take(2000), result()].join(" "), "512 40 20 20 00 00 02 02")
command([0x46, 0, 0, 0, 3, 2, 3, 0x2A, 0xFF])
check("a deleted one is told", [#take(2000), result()].join(" "), "512 40 00 40 00 00 03 02")
command([0x4C, 0, 0, 0, 3, 2, 3, 0x2A, 0xFF])
check("and is what the other command reads", [#take(2000), result()].join(" "), "512 40 80 00 00 00 03 02")
command([0x66, 0, 0, 0, 3, 2, 3, 0x2A, 0xFF])
check("or passed over", [#take(2000), result()].join(" "), "0 40 80 00 00 00 03 02")
var seen = {}
for i = 1, 60 do
    command([0x46, 0, 0, 0, 4, 1, 4, 0x2A, 0xFF])
    seen[take(256)[1]] = true
    result()
end
check("a weak one does not read twice the same", #seen, 3)
command([0x46, 0, 0, 0, 5, 3, 5, 0x2A, 0xFF])
var short = take(5000)
check("one that is cut short goes on with the gap", [#short, short[600], short[601]].join(","), "1024,7,78")
result()

command([0x46, 0, 0, 0, 1, 0, 1, 0x2A, 0])
check("no byte of a sector of 128", [#take(1000), result()].join(" "), "0 40 80 00 00 00 01 00")
command([0x45, 0, 0, 0, 4, 1, 4, 0x2A, 0xFF])
give([9].repeat(256))
result()
seen = {}
for i = 1, 30 do
    command([0x46, 0, 0, 0, 4, 1, 4, 0x2A, 0xFF])
    seen[take(256)[1]] = true
    result()
end
check("a weak one that was written reads as it was written", [#seen, seen[9]].join(","), "1,true")

## The two sides of a disk, one after the other
var sides = protectedDisk([[1, 2, 0, 0, [1].repeat(512)], [2, 2, 0, 0, [2].repeat(512)]])
sides[50] = 2
sides[54] = sides[53]
sides = sides.concat(blockOf(sides, DISK_HEADER + 1, #sides - DISK_HEADER))
diskInsert(sides, "")
for s in diskTracks[2] do
    s.h = 1
end
command([0xC6, 0, 0, 0, 1, 2, 2, 0x2A, 0xFF])
check("a command goes on with the other side when it says so", [#take(9000), result()].join(" "), "2048 44 80 00 00 01 02 02")
diskInsert(protectedDisk([[5, 3, 0, 0, [7].repeat(600)]]), "")

## The state in the middle of a reading
command([0x46, 0, 0, 0, 5, 3, 5, 0x2A, 0xFF])
take(100)
var kept = diskState()
check("a snapshot in the middle of a sector is accepted", diskStateValid(kept), true)
var broken = diskState()
broken.command = []
check("one without its command is not", diskStateValid(broken), false)
var rest = take(5000)
result()
diskRestore(kept)
check("and goes on from there", [#take(5000) == #rest, result()].join(" "), "true 40 80 00 00 00 05 03")

## The system
data.delete("disk.test")
start()
enter("10 print " + QUOTE + "from the disk" + QUOTE)
enter("save " + QUOTE + "hello" + QUOTE)
frames(200)
enter("cls:cat")
frames(150)
check("a program saved on the blank disk is in its catalogue", onScreen("HELLO   .BAS   1K") and onScreen("177K free"), true)
check("the disk is kept", hasGameSave(), true)
check("the catalogue is read the same here", catalogue().join(","), "HELLO.BAS")
var shownAt = diskTracks[1].filter(func(s) return s.r == DATA_SECTORS end)[1].at
diskBytes[shownAt + 10] += 0x80
check("a disk with nothing but a hidden program shows it", catalogue().join(","), "HELLO.BAS")
diskBytes.overwrite(shownAt + 32, diskBytes.copy().filter(func(b, i) return i >= shownAt and i < shownAt + 32 end))
diskBytes[shownAt + 32 + 10] -= 0x80
diskBytes[shownAt + 32 + 1] += 1
check("a hidden program is left out when another is shown, even first", catalogue().join(","), "IELLO.BAS")
diskBytes.overwrite(shownAt + 32, [0xE5].repeat(32))
diskBytes[shownAt + 10] -= 0x80
check("and what would start it", startCommand(), "run" + QUOTE + "HELLO.BAS")
start()
enter("run " + QUOTE + "hello")
frames(150)
check("the next time the machine is started it is still there, and runs", onScreen("from the disk"), true)

var bytes = diskBytes
powerOn(rom, bytes, "")
while booting do
    frames(1)
end
frames(8)
var early = sessionState()
frames(3)
sessionRestore(early)
frames(300)
check("a disk is started by itself, though a snapshot was taken and put back while its name was being typed", onScreen("from the disk"), true)
data.delete("disk.test")

print("cpc disk: ALL GREEN")
