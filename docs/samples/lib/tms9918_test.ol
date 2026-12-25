## The video chip (docs/samples/lib/tms9918.ol), against what TI's data manual and Programmer's Guide say of it. The model is the author's own reading of those
## documents: this checks the code against that model, not the model against a console.

import "tms9918.ol"
import "emu_testlib.ol"

## Writes a register the way a program does: the value, then the register number with bit 7.
func setReg(n, v)
    vdpWriteControl(v)
    vdpWriteControl(0x80 | n)
end

## Sets the write address.
func writeAt(a)
    vdpWriteControl(a & 0xFF)
    vdpWriteControl(0x40 | (a >> 8))
end

func readAt(a)
    vdpWriteControl(a & 0xFF)
    vdpWriteControl(a >> 8)
end

## ── The ports ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
vdpReset()
writeAt(0x0123)
vdpWriteData(0xAB)
vdpWriteData(0xCD)
check("a write goes to the address", vdpRam[0x0123 + 1], 0xAB)
check("and the address moves on", vdpRam[0x0124 + 1], 0xCD)
readAt(0x0123)
check("a read gives the byte at the address that was set", vdpReadData(), 0xAB)
check("and the next", vdpReadData(), 0xCD)
check("each read moves the address on, the fetch having taken the first step", vdpAddr, 0x0126)
writeAt(0x3FFF)
vdpWriteData(1)
check("the address wraps at 16 KB", vdpAddr, 0)
setReg(1, 0xE0)
check("a register is written by a pair of bytes with bit 7 set", vdpReg[2], 0xE0)
check("and a register write is not an address", vdpAddr, 0)
vdpWriteControl(0x55)
vdpReadStatus()
vdpWriteControl(0x80 | 2)
check("reading the status puts the pair back at its first byte, so the next byte was taken as a first", vdpReg[3], 0)
vdpWriteControl(0x34)
vdpWriteData(7)
vdpWriteControl(0x80 | 3)
check("so does an access to the data port", vdpReg[4], 0)
vdpReset()
readAt(0x0200)
check("setting a read address does not move it more than the fetch", vdpAddr, 0x0201)

## The read ahead: what was written last is what the buffer holds, as a read of the next byte shows.
vdpReset()
vdpRam[0x10 + 1] = 0x11
vdpRam[0x11 + 1] = 0x22
writeAt(0x0010)
vdpWriteData(0x99)
readAt(0x0010)
check("a read address fetches at once: the byte now at 0x0010", vdpReadData(), 0x99)

## ── The registers and the tables ─────────────────────────────────────────────────────────────────────────────────────────────────
vdpReset()
setReg(2, 0x06)
setReg(3, 0x80)
setReg(4, 0x00)
setReg(5, 0x36)
setReg(6, 0x07)
setReg(7, 0xF4)
check("the name table is register 2 times 0x400", vdpNameBase, 0x1800)
check("the sprite attributes are register 5 times 0x80", vdpSprAttr, 0x1B00)
check("the sprite patterns are register 6 times 0x800", vdpSprPat, 0x3800)
check("the backdrop is the low nibble of register 7", vdpBackdrop(), 4)
check("Graphics I is the mode with no mode bit", vdpMode, VDP_MODE_G1)
check("in it the pattern table is register 4 times 0x800", vdpPatBase, 0)
check("and the colour table register 3 times 0x40", vdpColBase, 0x80 << 6)
setReg(0, 0x02)
check("Graphics II is bit 1 of register 0", vdpMode, VDP_MODE_G2)
setReg(4, 0x07)
setReg(3, 0xFF)
check("in it bit 2 of register 4 picks the upper pattern table", vdpPatBase, 0x2000)
check("and bit 7 of register 3 the upper colour table", vdpColBase, 0x2000)
check("whole tables (the masks all ones) are not folded", vdpTableMask, true)
setReg(4, 0x00)
check("a mask that is not all ones folds the thirds", vdpTableMask, false)
setReg(0, 0)
setReg(1, 0x10)
check("the text mode is bit 4 of register 1", vdpMode, VDP_MODE_TEXT)
setReg(1, 0x08)
check("the multicolor mode is bit 3", vdpMode, VDP_MODE_MULTI)
check("the display is off until bit 6 of register 1", vdpDisplayOn(), false)
setReg(1, 0x48)
check("and on after", vdpDisplayOn(), true)

## ── Graphics I and II ────────────────────────────────────────────────────────────────────────────────────────────────────────────
vdpReset()
setReg(0, 0)
setReg(1, 0x40)
setReg(2, 0x06)         ## names at 0x1800
setReg(3, 0x80)         ## colours at 0x2000
setReg(4, 0x00)         ## patterns at 0
vdpRam[0x1800 + 1 + 33] = 65                  ## cell 33 (row 1, column 1) shows pattern 65
vdpRam[0 + 65 * 8 + 3 + 1] = 0xA5
vdpRam[0x2000 + (65 >> 3) + 1] = 0x1F          ## colours of patterns 64 to 71: ink 1, paper 15
var bits, ink, paper = vdpTileRow(33, 3)
check("a line of a Graphics I cell has its pattern byte", bits, 0xA5)
check("its ink is the high nibble of the colour of its group of eight patterns", ink, 1)
check("its paper the low nibble", paper, 15)
check("a cell has as many lines as the pattern has bytes: the next is empty", vdpTileRow(33, 4), 0)
check("the pattern of a cell is its name", vdpPatIndex(33), 65)

vdpReset()
setReg(0, 0x02)
setReg(1, 0x40)
setReg(2, 0x06)
setReg(3, 0xFF)         ## colours at 0x2000, every third apart
setReg(4, 0x07)         ## patterns at 0x2000, every third apart
vdpRam[0x1800 + 1 + 256 + 5] = 9                ## cell 261, in the second third, shows name 9
vdpRam[0x2000 + (256 + 9) * 8 + 2 + 1] = 0x3C
bits, ink, paper = vdpTileRow(261, 2)
check("in Graphics II a name is a pattern of its third of the screen", vdpPatIndex(261), 256 + 9)
check("and the pattern byte comes from the table above", bits, 0x3C)

## Graphics II with the pattern table 0x0000 and the colour table 0x2000, each line with its own colours.
vdpReset()
setReg(0, 0x02)
setReg(2, 0x06)
setReg(3, 0xFF)
setReg(4, 0x03)
vdpRam[0x1800 + 1 + 2] = 7
vdpRam[0 + 7 * 8 + 5 + 1] = 0xF0
vdpRam[0x2000 + 7 * 8 + 5 + 1] = 0x4A
vdpRam[0x2000 + 7 * 8 + 6 + 1] = 0x61
bits, ink, paper = vdpTileRow(2, 5)
check("a line of Graphics II has its own ink and paper", ink * 16 + paper, 0x4A)
bits, ink, paper = vdpTileRow(2, 6)
check("and the next line another", ink * 16 + paper, 0x61)

## A mask that folds the table: the 3 thirds share the first (register 4 low bits 0).
vdpReset()
setReg(0, 0x02)
setReg(2, 0x06)
setReg(3, 0xFF)
setReg(4, 0x00)
vdpRam[0x1800 + 1 + 520] = 3                    ## cell 520, third 2
check("folded, the third of the screen does not count in the pattern", vdpPatIndex(520), 3)
setReg(4, 0x03)
check("whole, it does", vdpPatIndex(520), 512 + 3)

## ── The text mode and the multicolor mode ────────────────────────────────────────────────────────────────────────────────────────
vdpReset()
setReg(1, 0x50)
setReg(2, 0x02)
setReg(4, 0x01)
setReg(7, 0xE1)
vdpRam[0x0800 + 1 + 41] = 66
vdpRam[0x0800 + 66 * 8 + 2 + 1] = 0xFC
bits, ink, paper = vdpTileRow(41, 2)
check("the text mode takes its pattern from a name", bits, 0xFC)
check("its ink is the high nibble of register 7", ink, 14)
check("its paper the low nibble", paper, 1)
check("it has 960 cells of 6 pixels", vdpCellCount() * 100 + vdpCellWidth(), 96006)

vdpReset()
setReg(1, 0x48)
setReg(2, 0x02)
setReg(4, 0x01)
vdpRam[0x0800 + 1 + 64] = 5                     ## cell 64 is row 2, column 0
vdpRam[0x0800 + 5 * 8 + (2 & 3) * 2 + 0 + 1] = 0x4F
vdpRam[0x0800 + 5 * 8 + (2 & 3) * 2 + 1 + 1] = 0xB2
var left, right = vdpMultiRow(64, 1)
check("a multicolor block takes its colours from the top byte of its pair, left then right", left * 16 + right, 0x4F)
left, right = vdpMultiRow(64, 5)
check("and the bottom four lines from the second", left * 16 + right, 0xB2)

## ── What changed ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
vdpReset()
setReg(0, 0)
setReg(1, 0x40)
setReg(2, 0x06)
setReg(3, 0x80)
setReg(4, 0x00)
vdpCellDirty = [false].repeat(960)
vdpPatDirty = [false].repeat(768)
vdpAllDirty = false
writeAt(0x1800 + 40)
vdpWriteData(1)
check("a name written marks its cell", vdpCellDirty[40 + 1], true)
check("and no other", vdpCellDirty[41 + 1], false)
vdpCellDirty = [false].repeat(960)
writeAt(0x1800 + 40)
vdpWriteData(1)
check("the same byte written again changes nothing on the screen", vdpCellDirty[40 + 1], false)
writeAt(0x1800 + 40)
vdpWriteData(2)
check("another byte does", vdpCellDirty[40 + 1], true)
writeAt(0x0000 + 8 * 9 + 3)
vdpWriteData(1)
check("a pattern byte marks its pattern", vdpPatDirty[9 + 1], true)
check("and not the one before", vdpPatDirty[8 + 1], false)
writeAt((0x80 << 6) + 2)
vdpWriteData(0xF0)
check("a colour byte marks the eight patterns it colours", vdpPatDirty[16 + 1] and vdpPatDirty[23 + 1], true)
check("and not the ninth", vdpPatDirty[24 + 1], false)
vdpAllDirty = false
setReg(7, 0x01)
check("a register that changes the colours marks all", vdpAllDirty, true)
vdpAllDirty = false
setReg(5, 0x30)
check("one that does not (the sprites) marks nothing", vdpAllDirty, false)

## ── The status and the interrupt ──────────────────────────────────────────────────────────────────────────────────────────────────
vdpReset()
setReg(1, 0x40)
check("no interrupt before the end of the picture", vdpIntLine(), false)
vdpFrameEnd()
check("the end of the picture raises the flag F", vdpStatus & 0x80, 0x80)
check("but the line stays up only if the chip is allowed to say so", vdpIntLine(), false)
setReg(1, 0x60)
check("allowed after (the level rises with the permission)", vdpIntLine(), true)
check("reading the status gives the flag", vdpReadStatus() & 0x80, 0x80)
check("and clears it", vdpStatus & 0x80, 0)
check("so the line goes down", vdpIntLine(), false)

## ── The sprites ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
## One 8 by 8 sprite whose pattern is a column of its leftmost bit, at (x, y): the attribute table is at 0x1B00 and the patterns at 0x3800.
func sprites()
    vdpReset()
    setReg(0, 0)
    setReg(1, 0x40)
    setReg(5, 0x36)
    setReg(6, 0x07)
    for i = 0, 31 do
        vdpRam[0x1B00 + i * 4 + 1] = 0xD0
    end
    for r = 0, 7 do
        vdpRam[0x3800 + r + 1] = 0x80
    end
end

func place(p, y, x, name, colour)
    vdpRam[0x1B00 + p * 4 + 1] = y
    vdpRam[0x1B00 + p * 4 + 2] = x
    vdpRam[0x1B00 + p * 4 + 3] = name
    vdpRam[0x1B00 + p * 4 + 4] = colour
end

sprites()
place(0, 9, 40, 0, 6)
vdpFrameEnd()
check("a sprite has a row for each line of its pattern", #vdpSpriteRows, 8)
check("it begins on the line after its Y", vdpSpriteRows[1][1], 10)
check("at its X", vdpSpriteRows[1][2], 40)
check("in its colour", vdpSpriteRows[1][3], 6)
checkHex("its bits are placed at the top of 32", vdpSpriteRows[1][4], 0x80000000)
check("the list ends where a Y of 208 says", vdpStatus & 0x1F, 1)
check("nothing overlaps, nothing is a fifth", vdpStatus & 0x60, 0)

sprites()
place(0, 0xFF, 40, 0, 6)
vdpFrameEnd()
check("a Y of 255 puts the first line at the top of the picture", vdpSpriteRows[1][1], 0)

sprites()
place(0, 0xF8, 40, 0, 6)
vdpFrameEnd()
check("a Y above 224 is above the picture, so only the last line of the pattern shows", #vdpSpriteRows, 1)
check("on the first line", vdpSpriteRows[1][1], 0)

sprites()
place(0, 9, 4, 0, 6 | 0x80)
vdpFrameEnd()
check("the early-clock bit moves the sprite 32 pixels left", vdpSpriteRows[1][2], 4 - 32)

sprites()
setReg(1, 0x42)
for r = 0, 7 do
    vdpRam[0x3800 + 16 + r + 1] = 0x01
end
place(0, 9, 40, 3, 6)
vdpFrameEnd()
check("a 16 by 16 sprite has sixteen rows", #vdpSpriteRows, 16)
checkHex("its left byte and its right byte are 16 bytes apart in the pattern", vdpSpriteRows[1][4], 0x80010000)
checkHex("the lower half takes the next eight bytes of each", vdpSpriteRows[9][4], 0)

sprites()
setReg(1, 0x41)
vdpRam[0x3800 + 1 + 1] = 0x40
place(0, 9, 40, 0, 6)
vdpFrameEnd()
check("a doubled sprite has twice the rows", #vdpSpriteRows, 16)
checkHex("and twice the width: each bit is two", vdpSpriteRows[1][4], 0xC0000000)
checkHex("each line is shown twice", vdpSpriteRows[2][4], 0xC0000000)
checkHex("then the next", vdpSpriteRows[3][4], 0x30000000)
checkHex("twice too", vdpSpriteRows[4][4], 0x30000000)

## The fifth sprite of a line is not drawn and is named in the status; it does not make a coincidence.
sprites()
for p = 0, 4 do
    place(p, 19, 10 * p, 0, 5)
end
vdpFrameEnd()
check("four sprites on a line are drawn: 4 sprites of 8 rows", #vdpSpriteRows, 32)
check("the fifth sets 5S", vdpStatus & 0x40, 0x40)
check("and its number is in the status", vdpStatus & 0x1F, 4)
check("it is not in the list of what is drawn", vdpSpriteRows[#vdpSpriteRows][2], 30)
check("nothing was reported as a coincidence, the pixels being apart", vdpStatus & 0x20, 0)
vdpReadStatus()
check("reading clears 5S", vdpStatus & 0x40, 0)

sprites()
for p = 0, 3 do
    place(p, 19, 10 * p, 0, 5)
end
place(4, 19, 0, 0, 5)
vdpFrameEnd()
check("a fifth sprite on top of the first makes no coincidence", vdpStatus & 0x20, 0)
check("but is a fifth", vdpStatus & 0x40, 0x40)

## The chip scans the picture from the top: the fifth sprite it names is the one that overflows the highest line, not the lowest plane.
sprites()
for p = 0, 3 do
    place(p, 49, 10 * p, 0, 5)
end
place(4, 53, 50, 0, 5)
place(5, 51, 60, 0, 5)
vdpFrameEnd()
check("the fifth sprite is the one met first from the top: plane 5, from line 52, before plane 4, from line 54", vdpStatus & 0x1F, 5)

## A coincidence is one pixel in common, whatever the colours (even the transparent one) and wherever they are on the line, a word boundary of the check included.
sprites()
place(0, 9, 40, 0, 6)
place(1, 9, 60, 0, 6)
vdpFrameEnd()
check("two sprites apart do not coincide", vdpStatus & 0x20, 0)
sprites()
place(0, 9, 40, 0, 6)
place(1, 9, 40, 0, 0)
vdpFrameEnd()
check("two on the same pixel do, one of them transparent", vdpStatus & 0x20, 0x20)
vdpReadStatus()
check("reading clears C", vdpStatus & 0x20, 0)
sprites()
for r = 0, 7 do
    vdpRam[0x3800 + r + 1] = 0x81
end
place(0, 9, 31, 0, 6)
place(1, 9, 24, 0, 6)
vdpFrameEnd()
check("a pixel that falls on either side of a multiple of 32 is still found: 31 and 31", vdpStatus & 0x20, 0x20)
sprites()
for r = 0, 7 do
    vdpRam[0x3800 + r + 1] = 0x81
end
place(0, 9, 30, 0, 6)
place(1, 9, 24, 0, 6)
vdpFrameEnd()
check("pixels 30 and 37 against 24 and 31 do not meet", vdpStatus & 0x20, 0)
sprites()
for r = 0, 7 do
    vdpRam[0x3800 + r + 1] = 0x81
end
place(0, 9, 4, 0, 6 | 0x80)
place(1, 9, 0, 0, 6)
vdpFrameEnd()
check("a sprite partly left of the picture is clipped without harm", #vdpSpriteRows, 16)

sprites()
setReg(1, 0x50)
place(0, 9, 40, 0, 6)
vdpFrameEnd()
check("the text mode has no sprites", #vdpSpriteRows, 0)
setReg(1, 0x00)
vdpFrameEnd()
check("neither has a blank picture", #vdpSpriteRows, 0)
check("but both raise the flag F", vdpStatus & 0x80, 0x80)

## ── A snapshot ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
sprites()
place(0, 9, 40, 0, 6)
vdpFrameEnd()
var kept = vdpState()
check("the state of the chip is valid", vdpStateValid(kept), true)
vdpReset()
vdpRestore(kept)
check("restored, the video RAM is back", vdpRam[0x1B00 + 1 + 1], 40)
check("and the registers", vdpReg[6], 0x36)
check("and the status", vdpStatus & 0x80, 0x80)
check("a state with a RAM of another size is refused", vdpStateValid({ram: [0], reg: kept.reg, status: 0, addr: 0, latch: false, first: 0, buf: 0}), false)
check("so is one that is not a map", vdpStateValid(5), false)

print("tms9918: ALL GREEN")
