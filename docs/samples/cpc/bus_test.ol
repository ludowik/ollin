## The memory of the CPC (bus.ol): the ROMs over the RAM, and the banks.

import "bus.ol"
import "../lib/emu_testlib.ol"

var system = [0x11].repeat(BANK).concat([0x22].repeat(BANK))
loadRoms(system.concat([0x77].repeat(BANK)))
busReset()

func at(list)
    return list.map(func(a) return "{read8(a):X}" end).join(",")
end

## The first and the last address of each quarter
const EDGES = [0, 0x3FFF, 0x4000, 0x7FFF, 0x8000, 0xBFFF, 0xC000, 0xFFFF]

check("both ROMs are seen at power-on", at(EDGES), "11,11,0,0,0,0,22,22")
for i, a in EDGES do
    write8(a, i)
end
check("a write goes under them", at(EDGES), "11,11,3,4,5,6,22,22")
selectView(0)
check("where the RAM shows it", at(EDGES), "1,2,3,4,5,6,7,8")
selectView(LOWER)
check("the lower ROM alone", at(EDGES), "11,11,3,4,5,6,7,8")
selectView(UPPER)
check("the upper one alone", at(EDGES), "1,2,3,4,5,6,22,22")
selectUpper(DISK_ROM)
check("another upper ROM", at(EDGES), "1,2,3,4,5,6,77,77")
selectUpper(3)
check("one that is not there is BASIC", at(EDGES), "1,2,3,4,5,6,22,22")
checkHex("a word goes round the end of the addresses", read16(0xFFFF), 0x122)

## Every layout, with a mark in each of the 8 banks: the first byte of bank b is B0 + b.
busReset()
selectView(0)
for b = 4, 7 do
    selectLayout(b)
    write8(0x4000, 0xB0 + b)
end
selectLayout(0)
for b = 0, 3 do
    write8(b * BANK, 0xB0 + b)
end
const QUARTERS = [0, 0x4000, 0x8000, 0xC000]
var seen = []
for n = 0, 7 do
    selectLayout(n)
    seen.push(at(QUARTERS))
    for b = 0, 7 do
        var bytes, from = bankAt(b)
        checkHex("bank {b} is found in the layout {n}", bytes[from], 0xB0 + b)
    end
end
check("the layouts", seen.join(" "), "B0,B1,B2,B3 B0,B1,B2,B7 B4,B5,B6,B7 B0,B3,B2,B7 B0,B4,B2,B3 B0,B5,B2,B3 B0,B6,B2,B3 B0,B7,B2,B3")

## What is written in a bank is still there in every other layout, whatever ROMs are seen.
seed = 1
var model = busRam()
for i = 1, 20000 do
    switch rnd(40)
    case 0
        selectLayout(rnd(8))
    case 1
        selectView(rnd(4))
    else
        var a = rnd(0x10000)
        var v = rnd(256)
        write8(a, v)
        model[LAYOUTS[busLayout + 1][(a >> 14) + 1] * BANK + (a & 0x3FFF) + 1] = v
        var b = rnd(0x10000)
        var isRom = b < BANK and (busView & LOWER) <> 0 or b >= 3 * BANK and (busView & UPPER) <> 0
        var want = model[LAYOUTS[busLayout + 1][(b >> 14) + 1] * BANK + (b & 0x3FFF) + 1]
        if isRom then
            want = if b < BANK then 0x11 else 0x22
        end
        assert(read8(b) == want, "{b:X} in the layout {busLayout} and the view {busView}: got {read8(b)}, expected {want}")
    end
end
var ram = busRam()
check("the 128 KB are the same", hashOf(ram, 1, #ram), hashOf(model, 1, #model))
busReset()
check("which a reset clears", hashOf(busRam(), 1, 8 * BANK), 0)
selectLayout(5)
busSetRam(ram)
check("and a snapshot brings back", hashOf(busRam(), 1, 8 * BANK), hashOf(model, 1, #model))

print("cpc bus: ALL GREEN")
