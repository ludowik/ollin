## The boot ROM written here (roms/boot.asm), run by the console: the name comes down the screen, two notes ring, and the cartridge begins with the registers the maker's ROM leaves.

import "session.ol"
import "roms_testlib.ol"

bootRom = file.read("roms/boot.rom")
check("it has the size of the console's", #bootRom, 256)

## A cartridge that loops at its first instruction, with a byte of its own at 0000.
func loopRom()
    var r = blankRom()
    put(r, 0, [0x5A])
    put(r, 0x100, [0x18, 0xFE])
    return r
end

## The first and the last line of the picture that has a dark dot, -1 for none; and the first and the last column.
func inked()
    syncTo(clockT)
    var top, bottom, left, right = -1, -1, 160, -1
    for y = 0, 143 do
        for x = 0, 159 do
            if lcd[y * 160 + x + 1] <> 0 then
                if top < 0 then
                    top = y
                end
                bottom = y
                left = math.min(left, x)
                right = math.max(right, x)
            end
        end
    end
    return top, bottom, left, right
end

powerOn(loopRom(), "boot test", true)
check("the processor begins at 0", regPC, 0)
check("where the boot ROM is, over the cartridge", read8(0), bootRom[1])
check("and the cartridge is there after it", read8(0x100), 0x18)
check("the screen is off", ppuOn, false)

var images = 0
var tops = []
var pitches = []
while booting and images < 300 do
    machineFrame()
    images += 1
    var top = inked()
    if ppuOn and top >= 0 then
        tops.push(top)
    end
    if chOn[1] and not pitches.has(chFreq[1]) then
        pitches.push(chFreq[1])
    end
end
check("it ends by itself in about two seconds ({images} images)", images > 90 and images < 150, true)
check("the name came in at the top", tops[1] <= 2, true)
var down = true
for i = 2, #tops do
    down = down and tops[i] >= tops[i - 1]
end
check("and only went down", down, true)
var top, bottom, left, right = inked()
check("it is in the middle of the screen: {top} {bottom} {left} {right}", math.abs(top + bottom - 143) <= 2 and math.abs(left + right - 159) <= 2, true)
check("two notes were played, an octave apart", pitches.map(func(f) return math.round(131072 / (2048 - f)) end).join(","), "1049,2081")

check("the cartridge has its first bytes back", read8(0), 0x5A)
check("and runs", regPC, 0x100)
var left_by_it = rg.copy()
var sp = regSP
var control, pal = read8(0xFF40), read8(0xFF47)
machineReset(loopRom())
check("the registers are those of a console started without it", left_by_it.join(","), rg.join(","))
check("so is the stack", sp, regSP)
check("and the picture chip", [control, pal].join(","), [read8(0xFF40), read8(0xFF47)].join(","))

## Cut short, and kept in a snapshot
powerOn(loopRom(), "boot test", true)
for i = 1, 30 do
    machineFrame()
end
var state = sessionState()
check("a snapshot can be taken during it", sessionStateValid(state), true)
skipBoot()
check("cut short, the console is at the cartridge's start", [regPC, booting, read8(0), ppuOn].join(","), "256,false,90,true")
sessionRestore(state)
check("the snapshot brings it back", [booting, read8(0)].join(","), "true,{bootRom[1]}")
for i = 1, 200 do
    machineFrame()
end
check("and it goes on to its end", [booting, regPC].join(","), "false,256")
bootRom = nil
check("a snapshot of it is refused without the ROM", sessionStateValid(state), false)
powerOn(loopRom(), "boot test")
check("without it, the cartridge begins at once", [regPC, booting].join(","), "256,false")

print("gameboy boot: ALL GREEN")
