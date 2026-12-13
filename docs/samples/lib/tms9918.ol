## The video chip of the ColecoVision (and of the TI-99/4A, the MSX and the SG-1000), a Texas Instruments TMS9918A, EMULATED: its 16 KB of video RAM behind two
## ports, its eight registers, its status register, its four display modes, its 32 sprites with their limit of four to a line, its two flags of coincidence and fifth
## sprite, and the interrupt it raises at the end of the picture. A machine talks to it as the processor does: `vdpWriteData`, `vdpReadData`, `vdpWriteControl` and
## `vdpReadStatus` are the four things that can be done at its two ports, and `vdpFrameEnd` is what the chip does when the last line of the picture has been drawn.
##
## Checked against TI's "TMS9918A/TMS9928A/TMS9929A Video Display Processors" data manual (1982) and its Programmer's Guide (SPPU004); README.md of the
## ColecoVision says what is verified and what is not. What the model assumes:
##  - a write to the control port is two bytes, the low byte of an address or the value of a register first. The second byte says what the first was: bit 7 set, a
##    register (its number in bits 0-2); else an address (bits 0-5 are its high part), and bit 6 says whether the data port will write there (set) or read (clear).
##    Setting a read address fetches the byte at once, and a read gives the byte that was fetched and fetches the next (the "read ahead" of the chip).
##    Any access to the data port or the status register puts the pair of bytes back at its first.
##  - the address is 14 bits and wraps; the status register is read to clear the flags F (end of picture), C (two sprites overlap) and 5S (a fifth sprite on a line).
##  - the picture is 256 by 192 pixels. Graphics I and Graphics II are 32 by 24 cells of 8 by 8; the text mode is 40 by 24 cells of 6 by 8, with two colours
##    from register 7; the multicolor mode is 64 by 48 blocks of 4 by 4 pixels. Colour 0 is transparent and shows what is behind it, in the end the backdrop of register 7.
##  - a sprite has an attribute of four bytes (Y, X, name, colour with the early-clock bit 7), is 8 by 8 or 16 by 16 pixels (register 1, bit 1) and may be doubled
##    (bit 0); the line a sprite begins on is Y + 1, a Y of 208 ends the list, and a Y above 224 is above the picture. The first four sprites of a line are drawn
##    and the others are not; the fifth sets 5S and its number goes into the status. Two sprites that have a pixel in common on a line set C, whatever their colours,
##    unless one of them is not drawn on that line.
##
## The picture is not drawn here: what a program draws it with is its own. What this file keeps for it is what changed (`vdpCellDirty`, `vdpPatDirty`, `vdpAllDirty`)
## and, once a frame, the rows of the sprites to draw (`vdpSpriteRows`).

import "keep.ol"

const VDP_RAM_SIZE = 16384
const VDP_MODE_G1 = 0
const VDP_MODE_G2 = 1
const VDP_MODE_MULTI = 2
const VDP_MODE_TEXT = 3

## The sixteen colours, [red, green, blue] of 0 to 255 (the colour 0 is transparent: its entry is black).
const VDP_PALETTE = [
    [0, 0, 0], [0, 0, 0], [33, 200, 66], [94, 220, 120], [84, 85, 237], [125, 118, 252], [212, 82, 77], [66, 235, 245],
    [252, 85, 84], [255, 121, 120], [212, 193, 84], [230, 206, 128], [33, 176, 59], [201, 91, 186], [204, 204, 204], [255, 255, 255]
]

global vdpRam = [0].repeat(VDP_RAM_SIZE)
global vdpReg = [0].repeat(8)
global vdpStatus = 0            ## bit 7 F, bit 6 5S, bit 5 C, bits 0-4 the number of the fifth sprite (or of the last sprite looked at)
global vdpAddr = 0
global vdpLatch = false         ## the first byte of a pair has been written to the control port
global vdpFirst = 0
global vdpReadBuf = 0

## Where the tables are, from the registers (`vdpDerive`).
global vdpMode = VDP_MODE_G1
global vdpNameBase = 0
global vdpPatBase = 0
global vdpColBase = 0
global vdpSprAttr = 0
global vdpSprPat = 0
global vdpTableMask = true     ## Graphics II uses its tables whole: three thirds apart, each with its own cells (false: the registers fold them)

## What changed since the picture was drawn: a cell (a write to its name, or to the pattern or the colour it shows) or all of them.
global vdpCellDirty = [true].repeat(960)
global vdpPatDirty = [true].repeat(768)
global vdpAllDirty = true

global vdpSpriteRows = []       ## [line, x, colour, bits] for each sprite row to draw, in plane order (0, the front, first): bits are 8, 16 or 32 wide, the leftmost at bit 31
global DOUBLED = []             ## the bits of a byte, each twice: DOUBLED[v + 1] is 16 bits
for v = 0, 255 do
    var d = 0
    for b = 0, 7 do
        if (v & (1 << b)) <> 0 then
            d = d | (3 << (2 * b))
        end
    end
    DOUBLED.push(d)
end

## ── The registers ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func vdpDerive()
    var r0 = vdpReg[1]
    var r1 = vdpReg[2]
    if (r0 & 2) <> 0 then
        vdpMode = VDP_MODE_G2
    elseif (r1 & 0x10) <> 0 then
        vdpMode = VDP_MODE_TEXT
    elseif (r1 & 8) <> 0 then
        vdpMode = VDP_MODE_MULTI
    else
        vdpMode = VDP_MODE_G1
    end
    vdpNameBase = (vdpReg[3] & 15) << 10
    vdpSprAttr = (vdpReg[6] & 0x7F) << 7
    vdpSprPat = (vdpReg[7] & 7) << 11
    if vdpMode == VDP_MODE_G2 then
        vdpPatBase = (vdpReg[5] & 4) << 11
        vdpColBase = (vdpReg[4] & 0x80) << 6
        vdpTableMask = (vdpReg[5] & 3) == 3 and (vdpReg[4] & 0x7F) == 0x7F
    else
        vdpPatBase = (vdpReg[5] & 7) << 11
        vdpColBase = vdpReg[4] << 6
        vdpTableMask = true
    end
end

## A write to register `n`. What the picture is made of changing (the mode, a table, the colours) draws it all again.
func vdpSetReg(n, v)
    vdpReg[n + 1] = v
    vdpDerive()
    if n <= 4 or n == 7 then
        vdpAllDirty = true
    end
end

## Whether the interrupt line is low: the end of the picture has been reached and the chip is allowed to say so (register 1, bit 5).
func vdpIntLine()
    return (vdpStatus & 0x80) <> 0 and (vdpReg[2] & 0x20) <> 0
end

## Whether the picture is shown (register 1, bit 6): otherwise the backdrop alone is.
func vdpDisplayOn()
    return (vdpReg[2] & 0x40) <> 0
end

## The backdrop colour (0 to 15), which is what a transparent pixel shows in the end.
func vdpBackdrop()
    return vdpReg[8] & 15
end

func vdpReset()
    vdpRam = [0].repeat(VDP_RAM_SIZE)
    vdpReg = [0].repeat(8)
    vdpStatus = 0
    vdpAddr = 0
    vdpLatch = false
    vdpFirst = 0
    vdpReadBuf = 0
    vdpSpriteRows = []
    vdpDerive()
    vdpCellDirty = [true].repeat(960)
    vdpPatDirty = [true].repeat(768)
    vdpAllDirty = true
end

## ── The ports ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A byte written to video RAM at `a` marks what shows it: the cell if it is a name, every cell that uses the pattern if it is a pattern or a colour. Tables that
## overlap are both marked. When the registers fold the tables of Graphics II (three thirds sharing patterns) the cells that share are not worked out: all are drawn.
func vdpTouch(a)
    var cells = vdpMode == VDP_MODE_TEXT and 960 or 768
    var d = a - vdpNameBase
    if d >= 0 and d < cells then
        vdpCellDirty[d + 1] = true
    end
    if vdpMode == VDP_MODE_G2 then
        d = a - vdpPatBase
        if d >= 0 and d < 0x1800 then
            if vdpTableMask then
                vdpPatDirty[(d >> 3) + 1] = true
            else
                vdpAllDirty = true
            end
        end
        d = a - vdpColBase
        if d >= 0 and d < 0x1800 then
            if vdpTableMask then
                vdpPatDirty[(d >> 3) + 1] = true
            else
                vdpAllDirty = true
            end
        end
    else
        d = a - vdpPatBase
        if d >= 0 and d < 0x800 then
            vdpPatDirty[(d >> 3) + 1] = true
        end
        if vdpMode == VDP_MODE_MULTI then
            return
        end
        d = a - vdpColBase
        if d >= 0 and d < 32 then
            for k = 0, 7 do
                vdpPatDirty[d * 8 + k + 1] = true
            end
        end
    end
end

func vdpWriteData(v)
    vdpLatch = false
    vdpRam[vdpAddr + 1] = v
    vdpTouch(vdpAddr)
    vdpReadBuf = v
    vdpAddr = (vdpAddr + 1) & 0x3FFF
end

func vdpReadData()
    vdpLatch = false
    var v = vdpReadBuf
    vdpReadBuf = vdpRam[vdpAddr + 1]
    vdpAddr = (vdpAddr + 1) & 0x3FFF
    return v
end

func vdpWriteControl(v)
    if not vdpLatch then
        vdpFirst = v
        vdpLatch = true
        return
    end
    vdpLatch = false
    if (v & 0x80) <> 0 then
        vdpSetReg(v & 7, vdpFirst)
        return
    end
    vdpAddr = ((v & 0x3F) << 8) | vdpFirst
    if (v & 0x40) == 0 then
        vdpReadBuf = vdpRam[vdpAddr + 1]
        vdpAddr = (vdpAddr + 1) & 0x3FFF
    end
end

## Reads the status register: the flags go back to zero, and the number of the sprite stays.
func vdpReadStatus()
    vdpLatch = false
    var s = vdpStatus
    vdpStatus = s & 0x1F
    return s
end

## ── The picture ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## How many cells the picture has in the current mode, and their width in pixels.
func vdpCellCount()
    return vdpMode == VDP_MODE_TEXT and 960 or 768
end

func vdpCellWidth()
    return vdpMode == VDP_MODE_TEXT and 6 or 8
end

## The index of the pattern that cell `cell` (from 0) shows: its name, and in Graphics II the third of the screen it is in, folded by the registers.
func vdpPatIndex(cell)
    var name = vdpRam[vdpNameBase + cell + 1]
    if vdpMode == VDP_MODE_G2 then
        var third = cell >> 8
        if vdpTableMask then
            return (third << 8) | name
        end
        return (((third << 8) | name) & (((vdpReg[5] & 3) << 8) | 0xFF))
    end
    return name
end

## The line `line` (0 to 7) of cell `cell` in Graphics I, Graphics II or the text mode: the bits of the pattern (the leftmost pixel is bit 7) and the colour of the
## pixels that are set and of those that are clear (0, transparent, shows the backdrop).
func vdpTileRow(cell, line)
    var idx = vdpPatIndex(cell)
    if vdpMode == VDP_MODE_G2 then
        var colIdx = idx
        if not vdpTableMask then
            colIdx = (((cell >> 8) << 8) | vdpRam[vdpNameBase + cell + 1]) & (((vdpReg[4] & 0x7F) << 3) | 7)
        end
        var bits = vdpRam[vdpPatBase + idx * 8 + line + 1]
        var c = vdpRam[vdpColBase + colIdx * 8 + line + 1]
        return bits, c >> 4, c & 15
    end
    var bits = vdpRam[vdpPatBase + idx * 8 + line + 1]
    if vdpMode == VDP_MODE_TEXT then
        return bits, vdpReg[8] >> 4, vdpReg[8] & 15
    end
    var c = vdpRam[vdpColBase + (idx >> 3) + 1]
    return bits, c >> 4, c & 15
end

## The line `line` (0 to 7) of cell `cell` in the multicolor mode: the colours of its left and of its right block of four pixels. A block is 4 lines high, so the line
## picks one of the two bytes of its half of the cell's eight; the cell's four rows of eight take them in turn.
func vdpMultiRow(cell, line)
    var name = vdpRam[vdpNameBase + cell + 1]
    var row = cell >> 5
    var c = vdpRam[vdpPatBase + name * 8 + (row & 3) * 2 + (line >> 2) + 1]
    return c >> 4, c & 15
end

## ── The sprites, once a frame ────────────────────────────────────────────────────────────────────────────────────────────────────

## Looks at the 32 sprites as the chip does while it draws the picture: which rows are drawn (`vdpSpriteRows`), the fifth sprite of a line and the coincidence of two
## sprites. Run at the end of the picture (`vdpFrameEnd`), with the tables as they stand then. Not run when the picture is off or in the text mode, which has no sprites.
func vdpScanSprites()
    vdpSpriteRows = []
    var last = 31
    var big = (vdpReg[2] & 2) <> 0
    var mag = (vdpReg[2] & 1) <> 0
    var size = big and 16 or 8
    var height = mag and size * 2 or size
    var counts = [0].repeat(192)
    var masks = [0].repeat(192 * 8)
    var fifth = -1
    var fifthLine = 192         ## the chip scans from the top and names the sprite that is the fifth on the first line where there is one
    var coincide = false
    for p = 0, 31 do
        var a = vdpSprAttr + p * 4
        var y0 = vdpRam[a + 1]
        if y0 == 0xD0 then
            last = p
            break
        end
        var y = (y0 + 1) & 0xFF
        if y > 224 then
            y -= 256
        end
        var x = vdpRam[a + 2]
        var name = vdpRam[a + 3]
        var attr = vdpRam[a + 4]
        var colour = attr & 15
        if (attr & 0x80) <> 0 then
            x -= 32
        end
        if big then
            name = name & 0xFC
        end
        var pat = vdpSprPat + name * 8
        for r = 0, height - 1 do
            var line = y + r
            if line >= 0 and line < 192 then
                counts[line + 1] += 1
                if counts[line + 1] > 4 then
                    if line < fifthLine then
                        fifth = p
                        fifthLine = line
                    end
                else
                    var src = mag and (r >> 1) or r
                    var bits = 0
                    var width = 8
                    if big then
                        bits = (vdpRam[pat + src + 1] << 8) | vdpRam[pat + 16 + src + 1]
                        width = 16
                    else
                        bits = vdpRam[pat + src + 1]
                    end
                    if mag then
                        if big then
                            bits = (DOUBLED[(bits >> 8) + 1] << 16) | DOUBLED[(bits & 255) + 1]
                        else
                            bits = DOUBLED[bits + 1]
                        end
                        width = width * 2
                    end
                    bits = bits << (32 - width)
                    vdpSpriteRows.push([line, x, colour, bits])
                    var w0 = x >> 5
                    var off = x & 31
                    var hi = bits >> off
                    var lo = (bits << (32 - off)) & 0xFFFFFFFF
                    var m = line * 8 + w0
                    if w0 >= 0 and w0 < 8 then
                        if (masks[m + 1] & hi) <> 0 then
                            coincide = true
                        end
                        masks[m + 1] = masks[m + 1] | hi
                    end
                    if w0 + 1 >= 0 and w0 + 1 < 8 then
                        if (masks[m + 2] & lo) <> 0 then
                            coincide = true
                        end
                        masks[m + 2] = masks[m + 2] | lo
                    end
                end
            end
        end
    end
    if coincide then
        vdpStatus = vdpStatus | 0x20
    end
    if fifth >= 0 then
        if (vdpStatus & 0x40) == 0 then
            vdpStatus = (vdpStatus & 0xE0) | 0x40 | fifth
        end
    elseif (vdpStatus & 0x40) == 0 then
        vdpStatus = (vdpStatus & 0xE0) | last
    end
end

## The end of the last line of the picture: the sprites are looked at, then the flag F is raised (and the interrupt line with it, if it is allowed).
func vdpFrameEnd()
    if vdpDisplayOn() and vdpMode <> VDP_MODE_TEXT then
        vdpScanSprites()
    else
        vdpSpriteRows = []
    end
    vdpStatus = vdpStatus | 0x80
end

## ── The state, for a snapshot of the machine ─────────────────────────────────────────────────────────────────────────────────────

## The chip as it is: the video RAM, the registers and the status. What was drawn is not part of it; the picture is drawn again whole.
func vdpState()
    return {ram: vdpRam.copy(), reg: vdpReg.copy(), status: vdpStatus, addr: vdpAddr, latch: vdpLatch, first: vdpFirst, buf: vdpReadBuf}
end

## Whether `s` is what `vdpState` gives, as far as a program can tell.
func vdpStateValid(s)
    return isShaped(s, ["latch"], {status: [0, 255], addr: [0, VDP_RAM_SIZE - 1], first: [0, 255], buf: [0, 255]}, {})
        and isBytes(s.ram, VDP_RAM_SIZE) and isBytes(s.reg, 8)
end

func vdpRestore(s)
    vdpRam = s.ram.copy()
    vdpReg = s.reg.copy()
    vdpStatus = s.status
    vdpAddr = s.addr
    vdpLatch = s.latch
    vdpFirst = s.first
    vdpReadBuf = s.buf
    vdpSpriteRows = []
    vdpDerive()
    vdpAllDirty = true
end
