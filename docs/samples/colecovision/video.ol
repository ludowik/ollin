## The picture of the ColecoVision on the host's screen: the video chip's tables (../lib/tms9918.ol) drawn into an image of 256 by 192 pixels when the picture ends,
## and the sprites drawn over it. Only the cells that changed since the last picture are drawn again; the sprites are drawn every frame, row by row, from the rows the
## chip worked out (`vdpSpriteRows`).

import "../lib/tms9918.ol"
import "../lib/bitruns.ol"

const PIC_W = 256
const PIC_H = 192

global vidImage = nil
global vdpColours = []          ## the sixteen colours as the engine has them: index 1 is colour 0, and so on
for c in VDP_PALETTE do
    vdpColours.push(Color(c[1] / 255, c[2] / 255, c[3] / 255))
end

global RUNS8 = bitRuns(8)
global RUNS6 = bitRuns(6)
global shownOn = false          ## the picture as it was when the last one ended: whether the display was on, and the backdrop
global shownBackdrop = 1

## What a colour index shows: 0 is transparent and shows the backdrop, which is black when it is transparent too.
func shade(c)
    if c == 0 then
        c = shownBackdrop
    end
    return vdpColours[c + 1]
end

## `height` identical lines of a cell: their background and their ink as runs of pixels from x, y.
func paintRows(x, y, bits, ink, paper, width, height)
    gfx.fill(shade(paper))
    gfx.rect(x, y, width, height)
    if bits <> 0 then
        gfx.fill(shade(ink))
        var runs = width == 8 and RUNS8[bits + 1] or RUNS6[(bits >> 2) + 1]
        var i = 1
        while i <= #runs do
            gfx.rect(x + runs[i], y, runs[i + 1], height)
            i += 2
        end
    end
end

## Draws cell `cell` into the image.
func paintCell(cell)
    if vdpMode == VDP_MODE_MULTI then
        var x = (cell & 31) * 8
        var y = (cell >> 5) * 8
        var top1, top2 = vdpMultiRow(cell, 0)
        var low1, low2 = vdpMultiRow(cell, 4)
        gfx.fill(shade(top1))
        gfx.rect(x, y, 4, 4)
        gfx.fill(shade(top2))
        gfx.rect(x + 4, y, 4, 4)
        gfx.fill(shade(low1))
        gfx.rect(x, y + 4, 4, 4)
        gfx.fill(shade(low2))
        gfx.rect(x + 4, y + 4, 4, 4)
        return
    end
    var width = vdpCellWidth()
    var x = (cell & 31) * 8
    var y = (cell >> 5) * 8
    if vdpMode == VDP_MODE_TEXT then
        x = 8 + (cell % 40) * 6
        y = (cell // 40) * 8
    end
    var from = 0
    var bits, ink, paper = vdpTileRow(cell, 0)
    for line = 1, 8 do
        var b2, i2, p2 = 0, 0, 0
        if line < 8 then
            b2, i2, p2 = vdpTileRow(cell, line)
        end
        if line == 8 or b2 <> bits or i2 <> ink or p2 <> paper then
            paintRows(x, y + from, bits, ink, paper, width, line - from)
            from = line
            bits, ink, paper = b2, i2, p2
        end
    end
end

## The picture ends: what changed in the tables is drawn into the image, with the backdrop and the display as they stand now.
func renderTiles()
    var backdrop = vdpBackdrop()
    var on = vdpDisplayOn()
    var all = vdpAllDirty or on <> shownOn or backdrop <> shownBackdrop
    shownOn = on
    shownBackdrop = backdrop
    image.beginDraw(vidImage)
    gfx.noStroke()
    if all then
        gfx.fill(shade(0))
        gfx.rect(0, 0, PIC_W, PIC_H)
    end
    if on then
        var cells = vdpCellCount()
        for cell = 0, cells - 1 do
            if all or vdpCellDirty[cell + 1] or vdpPatDirty[vdpPatIndex(cell) + 1] then
                paintCell(cell)
            end
        end
    end
    image.endDraw()
    vdpAllDirty = false
    for i = 1, 960 do
        vdpCellDirty[i] = false
    end
    for i = 1, 768 do
        vdpPatDirty[i] = false
    end
end

## The sprites over the picture, drawn from the origin of the picture at (x, y) with one picture pixel a side of `scale`.
func drawSprites(x, y, scale)
    gfx.push()
    gfx.translate(x, y)
    gfx.scale(scale)
    gfx.noStroke()
    var rows = vdpSpriteRows
    var i = #rows
    while i >= 1 do
        var r = rows[i]
        if r[3] <> 0 then
            gfx.fill(vdpColours[r[3] + 1])
            var bits = r[4]
            var line = r[1]
            var x0 = r[2]
            for part = 0, 3 do
                var byte = (bits >> (24 - 8 * part)) & 255
                if byte <> 0 then
                    var runs = RUNS8[byte + 1]
                    var k = 1
                    while k <= #runs do
                        var rx = x0 + part * 8 + runs[k]
                        var rw = runs[k + 1]
                        if rx < 0 then
                            rw += rx
                            rx = 0
                        end
                        if rx + rw > PIC_W then
                            rw = PIC_W - rx
                        end
                        if rw > 0 then
                            gfx.rect(rx, line, rw, 1)
                        end
                        k += 2
                    end
                end
            end
        end
        i -= 1
    end
    gfx.pop()
end
