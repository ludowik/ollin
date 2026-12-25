## The demo written here (programs/ollin.asm), on the console's own ROM: the solids it draws, at what rate, the button that changes them, and its tune.

import "session.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"

const SOLID = 0xC887            ## as in the source
const NAME_LINES = 14
const EDGES = [12, 12, 24, 30]
const MIDDLE_C = 358            ## its period, in sixteenths of the chip's clock

func images(n)
    for i = 1, n do
        runSession(30000)
    end
end

func imagesDrawn()
    return (read8(0xC825) << 8) | read8(0xC826)
end

loadBios(file.read("roms/bios.rom"))
powerOn(entryBytes(menuEntries()[2]))
var waited = 0
while (regPC >= CART_END or imagesDrawn() == 0) and waited < 3000 do
    images(1)
    waited += 1
end
check("the ROM accepts the cartridge and starts it", waited < 3000, true)
images(20)

for i = 1, 4 do
    check("solid {i} is up", read8(SOLID), 2 * (i - 1))
    var before = imagesDrawn()
    beamForget(0)
    var drawn = 0
    for k = 1, 50 do
        beamLines = []
        runSession(30000)
        drawn += #beamLines
    end
    var made = imagesDrawn() - before
    check("solid {i} is drawn at 50 images a second, one or two less at most ({made})", made >= 48, true)
    var lines = drawn / made
    check("with all its edges, and the name ({lines} lines)", math.abs(lines - EDGES[i] - NAME_LINES) < 2, true)
    button(1, 1, true)
    images(2)
    button(1, 1, false)
    images(3)
end
check("after the last, the first again", read8(SOLID), 0)

var heard = false
for i = 1, 1200 do
    runSession(30000)
    heard = heard or (psgRegs[1] | (psgRegs[2] << 8)) == MIDDLE_C or (psgRegs[3] | (psgRegs[4] << 8)) == MIDDLE_C or (psgRegs[5] | (psgRegs[6] << 8)) == MIDDLE_C
end
check("its tune has a middle C", heard, true)
check("and is played again and again: the console still draws, and the tune is on", #beamLines > 0 and read8(0xC856) <> 0, true)
print("vectrex demo: ALL GREEN")
