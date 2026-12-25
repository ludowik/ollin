## The demo written here (programs/ollin.asm): the name in three greys, the net of lines, the circles, the tune, and again.

import "session.ol"
import "programs.ol"
import "../lib/emu_testlib.ol"

## The picture is four dots from the corner of the screen, and the net and the circles begin 48 lines under the name. A dot of the screen is a grey, 3 being black.
func grey(x, y)
    return lcd[(y + 4) * 160 + x + 4 + 1]
end

func net(x, y)
    return grey(x, y + 48)
end

func image()
    machineFrame()
    syncTo(clockT)
end

func runUntil(done, images)
    return waitFor(done, images, image)
end

powerOn(file.read(menuEntries()[1][2]), "demo test")
wram.overwrite(1, [0x55].repeat(#wram))        ## a console's RAM holds anything when it is switched on
check("the name is drawn to its last block", runUntil(func() return ppuOn and grey(148, 36) == 1 and grey(0, 24) == 0 end, 60), true)
check("in three greys, on black", [[3, 20], [43, 20], [75, 20], [107, 20], [123, 20], [35, 20]].map(func(p) return grey(p[1], p[2]) end).join(","), "0,1,2,0,1,3")
check("the net is complete: its last line goes up the right side", runUntil(func() return net(150, 70) <> 3 and net(1, 21) <> 3 end, 300), true)
var whole = true
for x = 0, 151 do
    whole = whole and net(x, 91) <> 3 and net(x, 0) <> 3
end
check("its first line and that line turned upside down go from side to side", whole, true)

check("the largest circle", runUntil(func() return net(121, 46) <> 3 and net(0, 0) == 3 end, 400), true)
for i = 1, 3 do                 ## its first dots were seen: the rest of it
    image()
end
check("is round: its three other ends", [[76, 1], [76, 91], [31, 46]].map(func(p) return net(p[1], p[2]) <> 3 end).join(","), "true,true,true")

const MIDDLE_C = 1547
check("the tune begins on the middle C", runUntil(func() return chFreq[1] == MIDDLE_C end, 60), true)
var greys = {}
var notes = valuesOf(func() return chFreq[1] end, 200, func()
    image()
    greys[read8(0xFF47)] = true
end)
check("and goes on: C D E C, C D E C, E F G", notes.join(",").startsWith("1547,1602,1651,1547,1602,1651,1547,1651,1673,1714"), true)
check("the three greys turn with it", greys.keys().sort().join(","), "39,75,147")
check("then it all begins again", runUntil(func() return net(5, 91) <> 3 end, 600), true)
print("gameboy demo: ALL GREEN")
