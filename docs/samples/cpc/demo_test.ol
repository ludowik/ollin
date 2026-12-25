## The demo written here (programs/ollin.asm), loaded from its disk by the machine's own system: the name in five colours, the net of lines, the circles, the tune, and again.

import "cpc_testlib.ol"
import "programs.ol"

const FIVE = [12, 10, 18, 19, 13]       ## red, yellow, green, cyan and magenta, by their numbers in the gate array
const MIDDLE_C = 239                    ## its period

## The Color, as a number of the gate array, of the picture's pixel (x, y).
func colourAt(x, y)
    var code = shownPicture[y * CODES + (x >> 3) + 1]
    return COLOURS.indexOf(shownColours[y + 1][CODE_RUNS[shownModes[y + 1] + 1][code][(x & 7) + 1]]) - 1
end

## Whether the dot (x, y) of the demo is lit: it is 256 wide and 200 high, a dot being two of the picture's pixels wide.
const DEMO_X = 128
const DEMO_Y = 38
func lit(x, y)
    return colourAt(DEMO_X + 2 * x, DEMO_Y + y) <> 20
end

func bandColours()
    return [70, 96, 122, 148, 174].map(func(y) return COLOURS.indexOf(shownColours[DEMO_Y + y + 1][2]) - 1 end).join(",")
end

func runUntil(done, images)
    return waitFor(done, images, func() frames(1) end)
end

powerOn(rom, entryFile(PROGRAMS[2]), "")
check("the name is drawn to its last block", runUntil(func() return shownModes[DEMO_Y + 45] == 0 and colourAt(DEMO_X + 29 * 16, DEMO_Y + 44) == FIVE[5] end, 400), true)
check("a letter to a colour", [16, 56, 104, 152, 200].map(func(x) return colourAt(DEMO_X + 2 * x, DEMO_Y + 44) end).join(","), FIVE.join(","))
check("a gap between two letters is dark", lit(48, 40), false)
check("the border is black", colourAt(2, 100), 20)

check("the net is complete: its last line goes up the right side", runUntil(func() return lit(255, 100) and lit(0, 150) end, 400), true)
var whole = true
for x = 0, 255 do
    whole = whole and lit(x, 189) and lit(x, 62)
end
check("its first line and that line turned upside down go from side to side", whole, true)
check("the bands have the five colours", bandColours(), FIVE.join(","))
check("and the first begins with the first line", [colourAt(DEMO_X, DEMO_Y + 62), colourAt(DEMO_X, DEMO_Y + 189)].join(","), "12,13")

check("the largest circle", runUntil(func() return lit(187, 125) and not lit(0, 62) end, 500), true)
frames(3)
var round = true
for step = 0, 15 do
    var x, y = math.round(127 + 60 * math.cos(step * math.PI / 8)), math.round(125 + 60 * math.sin(step * math.PI / 8))
    round = round and (lit(x, y) or lit(x + 1, y) or lit(x - 1, y) or lit(x, y + 1) or lit(x, y - 1))
end
check("is round: a dot of it, or its neighbour, at every sixteenth of a turn", round, true)

func period()
    return psgRegs[1] | (psgRegs[2] << 8)
end
check("the tune begins on the middle C", runUntil(func() return period() == MIDDLE_C end, 60), true)
var bands = {}
var notes = valuesOf(period, 200, func()
    frames(1)
    bands[bandColours()] = true
end)
check("and goes on: C D E C, C D E C, E F G", notes.join(",").startsWith("239,213,189,239,213,189,239,189,179,159"), true)
check("the bands change colour with it", bands.len() > 10, true)
check("then it all begins again", runUntil(func() return lit(0, 189) end, 600), true)
print("cpc demo: ALL GREEN")
