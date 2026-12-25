## The picture of the CPC (video.ol): the text of the BASIC, and lines whose place, mode and colours change on the way down.

import "video.ol"
import "cpc_testlib.ol"

## A screen without the processor: the registers are set, then the time goes by.
func frame()
    var last = frameCount + 1
    while frameCount < last do
        totalCycles += lineLength
        rasterSync(totalCycles)
    end
end
## The code at the byte `x` of the line `y` of the last picture.
func codeAt(x, y)
    return shownPicture[y * CODES + x + 1]
end
func setCrtc(reg, v)
    ioOutCpc(0xBC00 | reg, reg)
    ioOutCpc(0xBD00 | v, v)
end
func rowOf(y, from, n)
    return blockOf(shownPicture, y * CODES + from + 1, n).join(",")
end

machineReset()
videoReset()
selectView(0)
for i = 0, 0x3FFF do
    write8(0xC000 + i, i & 0xFF)
end
gateWrite(BORDER)
gateWrite(0x40 | 11)
frame()
frame()
const B = BORDER_CODE
check("the border is above the screen", rowOf(37, 0, 96), [B].repeat(96).join(","))
check("and beside it", [codeAt(7, 38), codeAt(8, 38), codeAt(87, 38), codeAt(88, 38)].join(","), "{B},0,79,{B}")
check("the lines of a row are 2 KB apart, and the rows follow", [codeAt(8, 45), codeAt(8, 46), codeAt(8, 237), codeAt(8, 238)].join(","), "0,80,128,{B}")

## The start of the screen moves: a line goes round its block of 2 KB.
setCrtc(13, 0xF0)
setCrtc(12, 0x33)
frame()
frame()
check("a line that reaches the end of the 2 KB goes on at their start", rowOf(38, 8, 80), blockOf(blockOf(ramView, 0xC7E1, 32).concat(blockOf(ramView, 0xC001, 48)), 1, 80).join(","))
setCrtc(13, 0)
setCrtc(12, 0x0F)
write8(0x4000, 0x99)
frame()
frame()
check("a screen of 32 KB goes on in the next bank", codeAt(8, 38 + 8 * 6 + 0), mem[0x3800 + 6 * 80 + 1])

## Nothing is lost at the edges of a screen that is wider than the television.
setCrtc(12, 0x30)
setCrtc(1, 50)
setCrtc(2, 50)
frame()
frame()
check("a wide screen begins at the left edge", codeAt(0, 38), 0)
setCrtc(2, 52)
frame()
frame()
check("or before it", codeAt(0, 38), 4)
check("and fills the line", codeAt(95, 38), 99)

## Colours and modes on the way down
machineReset()
videoReset()
frame()
func advanceTo(line, character)
    totalCycles = totalCycles + (TOP + line - lineY) * lineLength + character * T_CHAR - (totalCycles - lineT)
    rasterSync(totalCycles)
end
advanceTo(100, 5)
gateWrite(BORDER)
gateWrite(0x40 | 6)
advanceTo(150, 45)
gateWrite(0x40 | 9)
gateWrite(1)
gateWrite(0x40 | 7)
gateWrite(0x80)
frame()
## The Color, as a number, of the border on the line `y`, and of its pen 1.
func seen(y)
    return [COLOURS.indexOf(shownColours[y + 1][BORDER + 1]) - 1, COLOURS.indexOf(shownColours[y + 1][2]) - 1].join("/")
end
check("a border set at the start of a line is that of the line", [seen(99), seen(100)].join(" "), "0/0 6/0")
check("one set at its end is that of the next, and so is a pen", [seen(150), seen(151)].join(" "), "6/0 9/7")
var bands = []
eachBand(func(codes, runs, row, colours) bands.push([row, #codes // CODES, runs[0x88].join(""), #colours]) end)
check("the lines are drawn by groups of the same mode", bands.map(func(b) return b.join(",") end).join(" "), "0,151,44111111,151 151,121,44441111,121")
var before = penColours
gateWrite(0x40 | 7)
check("a pen that is set again to its colour changes nothing", penColours == before, true)

## The number of rows is changed when more of them have gone by: the screen goes on, as on the chip, which looks for that very row.
machineReset()
videoReset()
frame()
advanceTo(120, 5)
setCrtc(6, 8)
frame()
check("a height under the row that goes by comes too late", [codeAt(8, 237) == BORDER_CODE, codeAt(8, 238) == BORDER_CODE].join(","), "false,false")
frame()
check("and is that of the next picture", [codeAt(8, 101) == BORDER_CODE, codeAt(8, 102) == BORDER_CODE].join(","), "false,true")

## The pixels of a byte in each mode: 8 of the picture
func pensOf(mode, v)
    return PEN_RUNS[mode + 1][v + 1].join("")
end
check("mode 0 has 2 pixels of 16 pens", [pensOf(0, 0x80), pensOf(0, 0x08), pensOf(0, 0x20), pensOf(0, 0x02), pensOf(0, 0x40)].join(" "), "11110000 22220000 44440000 88880000 00001111")
check("mode 1 has 4 of 4", [pensOf(1, 0x80), pensOf(1, 0x08), pensOf(1, 0x11)].join(" "), "11000000 22000000 00000033")
check("mode 2 has 8 of 2", pensOf(2, 0xA5), "10100101")
check("mode 3 has 2 of 4", [pensOf(3, 0x88), pensOf(3, 0x44), pensOf(3, 0x33)].join(" "), "33330000 00003333 00000000")
check("the colours: black, bright white and orange", [21, 12, 15].map(func(n) return "{COLOURS[n].r}/{COLOURS[n].g}/{COLOURS[n].b}" end).join(" "), "0/0/0 1/1/1 1/0.5/0")

## The BASIC
machineReset()
videoReset()
machineRun(100 * FRAME_T)
var rows = screenRows()
check("the BASIC's message is on the screen", rows[2] + rows[7] + rows[9], " Amstrad 128K Microcomputer  (v3)       " + " BASIC 1.1                              " + "Ready                                   ")

## A program that writes over the screen while it goes by: what comes behind the beam is not in this picture, at full speed as one instruction at a time.
func pictureOf(fast)
    fastPaths = fast
    machineReset()
    videoReset()
    selectView(0)
    ## ld a,1 / ld hl,C000 / loop: ld (hl),a / inc a / inc hl / set 7,h / set 6,h / jr loop
    for i, b in [0x3E, 0x01, 0x21, 0x00, 0xC0, 0x77, 0x3C, 0x23, 0xCB, 0xFC, 0xCB, 0xF4, 0x18, 0xF7] do
        write8(i - 1, b)
    end
    regPC = 0
    machineRun(4 * FRAME_T)
    fastPaths = true
    return hashOf(shownPicture, 1, #shownPicture)
end
check("the picture of a program that draws all the time is the same at full speed", pictureOf(true), pictureOf(false))

## A snapshot in the middle of a picture goes on from its line.
machineRun(100 * 256)
var kept = sessionState()
var y = lineY
machineRun(70 * 256)
sessionRestore(kept)
check("the line of a snapshot", lineY, y)
kept.machine.total += 1 << 32
check("one whose video chip is late is refused", machineStateValid(kept.machine), false)

print("cpc video: ALL GREEN")
