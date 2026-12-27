## The memory of the Amstrad CPC 6128: 128 KB of RAM in 8 banks of 16 KB, and the ROMs that are read over it.
##
## The four quarters of the address space each show one bank (`busBanks`: 0, 1, 2 and 3 at power-on). The system's ROM can be read over the first, and one of the upper ROMs (BASIC, 0; the
## disk's, 7) over the last; a write always goes to the RAM under them.
##
## Programs switch the ROMs hundreds of times in a frame, and the processor (../lib/z80.ol) reads `mem` as a plain 64 KB. So there are four of them, one for each state of the two ROMs, all kept up
## to date by `write8`, and switching is a change of `mem`. The banks change far less often, and are copied. The video chip reads the first four banks whatever the processor sees:
## `bankAt` says where one is.

import "../lib/bytes.ol"
import "../lib/z80bus.ol"

const BANK = 0x4000
const BANKS = 8
const LOWER = 1                 ## the bits that make the number of a view: the ROM is seen
const UPPER = 2
const DISK_ROM = 7

## Which bank each quarter shows, for the 8 values the program can choose.
const LAYOUTS = [[0, 1, 2, 3], [0, 1, 2, 7], [4, 5, 6, 7], [0, 3, 2, 7], [0, 4, 2, 3], [0, 5, 2, 3], [0, 6, 2, 3], [0, 7, 2, 3]]

global views = []               ## the four memories: the RAM alone, with the lower ROM, with the upper, with both
for i = 1, 4 do
    views.push([0].repeat(0x10000 + 1))
end
global ramView = views[1]
global lowView = views[1 + LOWER]
global upView = views[1 + UPPER]
global bothView = views[1 + LOWER + UPPER]
mem = bothView

global banks = []               ## the bytes of the banks that no quarter shows; those of the others are in the views
for i = 1, BANKS do
    banks.push([0].repeat(BANK))
end
global busLayout = 0
global busView = LOWER | UPPER
global upperRoms = {}           ## number -> bytes
global upperRom = 0             ## the one that is read, a number of `upperRoms`

## The system's ROM, BASIC's and the disk's, one after the other.
func loadRoms(bytes)
    requireSize("the CPC's ROM", bytes, 3 * BANK)
    lowView.overwrite(1, bytes, 1, BANK)
    bothView.overwrite(1, bytes, 1, BANK)
    upperRoms = {[0]: blockOf(bytes, BANK + 1, BANK), [DISK_ROM]: blockOf(bytes, 2 * BANK + 1, BANK)}
    showUpper(0)
end

func showUpper(n)
    upperRom = n
    upView.overwrite(3 * BANK + 1, upperRoms[n])
    bothView.overwrite(3 * BANK + 1, upperRoms[n])
end

## The number a program asks for: where there is no ROM, BASIC answers.
func selectUpper(n)
    if not upperRoms.has(n) then
        n = 0
    end
    if n <> upperRom then
        showUpper(n)
    end
end

## `view` is made of LOWER and UPPER.
func selectView(view)
    busView = view
    mem = views[view + 1]
end

## Puts `source` (from the index `from`) in the quarter `q` of the RAM, in every view that shows it.
func fillQuarter(q, source, from)
    var at = q * BANK + 1
    ramView.overwrite(at, source, from, BANK)
    if q <> 0 then
        lowView.overwrite(at, source, from, BANK)
    end
    if q <> 3 then
        upView.overwrite(at, source, from, BANK)
    end
    if q <> 0 and q <> 3 then
        bothView.overwrite(at, source, from, BANK)
    end
end

func selectLayout(n)
    var old = LAYOUTS[busLayout + 1]
    var new = LAYOUTS[n + 1]
    busLayout = n
    for q = 0, 3 do
        if old[q + 1] <> new[q + 1] then
            banks[old[q + 1] + 1].overwrite(1, ramView, q * BANK + 1, BANK)
        end
    end
    for q = 0, 3 do
        if old[q + 1] <> new[q + 1] then
            fillQuarter(q, banks[new[q + 1] + 1], 1)
        end
    end
end

## Where the bytes of a bank are: an array and the index of the first.
func bankAt(b)
    var shown = LAYOUTS[busLayout + 1]
    if b < 4 and shown[b + 1] == b then
        return ramView, b * BANK + 1
    end
    for q = 0, 3 do
        if shown[q + 1] == b then
            return ramView, q * BANK + 1
        end
    end
    return banks[b + 1], 1
end

## The 128 KB, bank after bank, and their way back.
func busRam()
    var ram = [0].repeat(BANKS * BANK)
    for b = 0, BANKS - 1 do
        var source, from = bankAt(b)
        ram.overwrite(b * BANK + 1, source, from, BANK)
    end
    return ram
end

func busSetRam(ram)
    for b = 0, BANKS - 1 do
        banks[b + 1].overwrite(1, ram, b * BANK + 1, BANK)
    end
    for q, b in LAYOUTS[busLayout + 1] do
        fillQuarter(q - 1, banks[b + 1], 1)
    end
end

func busReset()
    busLayout = 0
    busSetRam([0].repeat(BANKS * BANK))
    selectUpper(0)
    selectView(LOWER | UPPER)
end

func write8(a, v)
    var p = (a & 0xFFFF) + 1
    ramView[p] = v
    if p <= BANK then
        upView[p] = v
    elseif p <= 3 * BANK then
        lowView[p] = v
        upView[p] = v
        bothView[p] = v
    else
        lowView[p] = v
    end
end
