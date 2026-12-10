## What the picture is made of (docs/samples/spectrum/video.ol): where the lines of a cell are, the runs of pixels, the colours, and the text the screen shows.

import "video.ol"
import "../lib/emu_testlib.ol"

loadRom(file.read("spectrum.rom"))
busClearRam()

## ── Where a cell's lines are ─────────────────────────────────────────────────────────────────────────────────────────────────
checkHex("the first line of the first cell", cellAddr(0, 0), 0x4000)
checkHex("the next line of a cell is a page on", cellAddr(0, 1), 0x4100)
checkHex("the last line of a cell", cellAddr(0, 7), 0x4700)
checkHex("the cell to the right is a byte on", cellAddr(1, 0), 0x4001)
checkHex("the cell below, a row of 32 bytes on", cellAddr(32, 0), 0x4020)
checkHex("the eighth row is the second third of the screen", cellAddr(256, 0), 0x4800)
checkHex("the sixteenth is the last third", cellAddr(512, 0), 0x5000)
checkHex("the last line of the screen", cellAddr(767, 7), 0x57FF)

## ── The runs of a byte ───────────────────────────────────────────────────────────────────────────────────────────────────────
check("a clear byte has no run", #RUNS[1], 0)
check("a full byte is one run of 8", RUNS[256].join(","), "0,8")
check("the leftmost bit is bit 7", RUNS[0x80 + 1].join(","), "0,1")
check("the rightmost is bit 0", RUNS[0x01 + 1].join(","), "7,1")
check("two runs", RUNS[0xC3 + 1].join(","), "0,2,6,2")
check("a run in the middle", RUNS[0x3C + 1].join(","), "2,4")
check("alternate pixels", RUNS[0xAA + 1].join(","), "0,1,2,1,4,1,6,1")

## ── The colours ──────────────────────────────────────────────────────────────────────────────────────────────────────────────
check("sixteen colours", #COLOURS, 16)
check("black is black", COLOURS[1].r + COLOURS[1].g + COLOURS[1].b, 0)
check("blue has blue only", COLOURS[2].b > 0 and COLOURS[2].r == 0 and COLOURS[2].g == 0, true)
check("red has red only", COLOURS[3].r > 0 and COLOURS[3].g == 0 and COLOURS[3].b == 0, true)
check("green has green only", COLOURS[5].g > 0 and COLOURS[5].r == 0 and COLOURS[5].b == 0, true)
check("white has all three, as much as one another", COLOURS[8].r == COLOURS[8].g and COLOURS[8].g == COLOURS[8].b and COLOURS[8].r > 0, true)
check("bright white is the full level", COLOURS[16].r, 1)
check("a colour without brightness is dimmer", COLOURS[8].r < COLOURS[16].r, true)

## ── The text ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
## A message written into the bitmap with the ROM's own character set is read back.
func putChar(cell, code)
    for i = 0, 7 do
        mem[cellAddr(cell, i) + 1] = mem[CHARS_AT + (code - 32) * 8 + i + 1]
    end
end
var text = "Hello, World 1982"
for i = 1, text.len() do
    putChar(32 * 5 + i - 1, text.substr(i, 1).code())
end
putChar(32 * 23, 127)
check("the screen has 24 rows", #screenRows(), 24)
check("of 32 characters", screenRows()[1].len(), 32)
check("a row of the message", screenRows()[6].substr(1, 17), text)
check("the rest of the row is blank", screenRows()[6].substr(18, 15).trim(), "")
check("a screen with nothing on it is blank", screenRows()[1].trim(), "")
check("the copyright sign is in the set", screenRows()[24].substr(1, 1), "©")
check("onScreen finds a word", onScreen("World"), true)
check("and not one that is not there", onScreen("Mundo"), false)
mem[cellAddr(0, 3) + 1] = 0xAA
check("a cell that is no character of the set is a ?", screenRows()[1].substr(1, 1), "?")

print("spectrum video: ALL GREEN")
