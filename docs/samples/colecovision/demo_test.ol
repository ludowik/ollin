## The demo written here (programs/ollin.asm), on the console's own BIOS: the name in five colours, the net of lines, the circles, the tune, and again.

import "session.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"

const FIVE = [9, 11, 2, 7, 13]
const MIDDLE_C = 427            ## its period

## Whether the dot is lit, and the colour of its cell's line.
func dotAt(x, y)
    return (vdpRam[(y >> 3) * 256 + (x & 0xF8) + (y & 7) + 1] >> (7 - (x & 7))) & 1
end

func colourAt(x, y)
    return vdpRam[0x2000 + (y >> 3) * 256 + (x & 0xF8) + (y & 7) + 1] >> 4
end

func image()
    runSession(FRAME_T)
end

func runUntil(done, images)
    return waitFor(done, images, image)
end

func bandColours()
    return [60, 84, 108, 132, 156].map(func(y) return colourAt(0, y) end).join(",")
end

powerOn(file.read("roms/bios.rom"), file.read(menuEntries()[1][2]))
vdpRam.overwrite(1, [0x55].repeat(#vdpRam))    ## a console's RAM holds anything when it is switched on
check("the BIOS starts the cartridge", runUntil(func() return not booting() end, 100), true)
check("the name is drawn to its last block", runUntil(func() return dotAt(29 * 8, 40) == 1 end, 60), true)
check("there are no sprites: the first ends their list", vdpRam[0x1B00 + 1], 0xD0)
check("a letter to a colour", [16, 56, 104, 152, 200].map(func(x) return colourAt(x, 40) end).join(","), FIVE.join(","))
check("a gap between two letters is dark", dotAt(48, 40), 0)

check("the net is complete: its last line goes up the right side", runUntil(func() return dotAt(255, 100) == 1 and dotAt(0, 139) == 1 end, 300), true)
var whole = true
for x = 0, 255 do
    whole = whole and dotAt(x, 175) == 1 and dotAt(x, 64) == 1
end
check("its first line and that line turned upside down go from side to side", whole, true)
check("a line that rises: from (90, 175) to (255, 136)", [dotAt(90, 175), dotAt(172, 155) | dotAt(172, 156), dotAt(255, 136)].join(","), "1,1,1")
check("the bands have the five colours", bandColours(), FIVE.join(","))

check("the largest circle", runUntil(func() return dotAt(181, 119) == 1 and dotAt(0, 64) == 0 end, 400), true)
runSession(3 * FRAME_T)         ## its first dots were seen: the rest of it
var round = true
for step = 0, 15 do
    var x, y = math.round(127 + 54 * math.cos(step * math.PI / 8)), math.round(119 + 54 * math.sin(step * math.PI / 8))
    round = round and (dotAt(x, y) | dotAt(x + 1, y) | dotAt(x - 1, y) | dotAt(x, y + 1) | dotAt(x, y - 1)) == 1
end
check("is round: a dot of it, or its neighbour, at every sixteenth of a turn", round, true)

func period()
    return snTone[1]
end
check("the tune begins on the middle C", runUntil(func() return period() == MIDDLE_C end, 60), true)
var bands = {}
var notes = valuesOf(period, 200, func()
    image()
    bands[bandColours()] = true
end)
check("and goes on: C D E C, C D E C, E F G", notes.join(",").startsWith("427,381,339,427,381,339,427,339,320,285"), true)
check("the bands change colour with it", bands.len() > 10, true)
check("then it all begins again", runUntil(func() return dotAt(100, 175) == 1 end, 600), true)
print("colecovision demo: ALL GREEN")
