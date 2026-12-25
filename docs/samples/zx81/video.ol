## What the picture is made of, as data: the text of a character code, the 24 rows of text of the display file, and the last whole picture as rectangles of paper and
## ink, for whoever draws it. The picture itself is made by the processor, which runs the display file (machine.ol).

import "machine.ol"
import "../lib/bitruns.ol"
import "../lib/textscreen.ol"

## The characters of the ZX81, which are not ASCII: the letters are 26 to 3F, the digits 1C to 25, 0 is a space and the signs are in `ZX_SIGNS`; the inverse-video
## bit (7) is ignored, and a character with no text of its own (a graphic, a keyword) is "?".
const ZX_SIGNS = {[0x0B]: QUOTE, [0x0D]: "$", [0x0E]: ":", [0x0F]: "?", [0x10]: "(", [0x11]: ")", [0x14]: "=", [0x15]: "+", [0x16]: "-", [0x17]: "*", [0x18]: "/", [0x19]: ";", [0x1A]: ",", [0x1B]: "."}

func zxChar(code)
    var v = code & 0x7F
    if v >= 0x26 and v <= 0x3F then
        return string.fromCode(65 + v - 0x26)
    elseif v >= 0x1C and v <= 0x25 then
        return string.fromCode(48 + v - 0x1C)
    elseif v == 0 then
        return " "
    end
    return ZX_SIGNS[v] or "?"
end

## The display file as text: the 24 rows of 32 characters the ZX81 shows, a character it has no equivalent of as "?". The first byte of the file is
## a NEWLINE, and each row ends with one, so a row shorter than 32 is a row the screen did not fill.
func screenRows()
    var rows = []
    var a = read16(0x400C)
    if a < 0x4000 or a > 0x7FFF then
        return rows
    end
    var row = ""
    for at = a + 1, a + 1000 do
        var c = read8(at)
        if c == 0x76 then
            rows.push(row)
            row = ""
            if #rows == 24 then
                break
            end
        else
            row += zxChar(c)
        end
    end
    return rows
end

## For each value of the 8 pixels of a byte (the leftmost is bit 7), the runs of ink: x1, w1, x2, w2...
const RUNS = bitRuns(8)

## The lines the picture has: 24 rows of 8, as the ROM makes it, or more rows when the program's display file has them (ZX Chess has 31), whole rows.
func pictureLines()
    return math.clamp((shownLines + 7) // 8 * 8, PIC_NORMAL, PIC_H)
end

## Whether a line of the picture has changed since it was last drawn.
func pictureDirty()
    for l = 1, pictureLines() do
        if dirtyLines[l] then
            return true
        end
    end
    return false
end

global drawn = [0].repeat(PIC_W * PIC_H)       ## the bytes of the picture as they were last drawn

## Has the whole picture drawn again, on a surface that is all paper.
func pictureRedraw()
    drawn = [0].repeat(PIC_W * PIC_H)
    dirtyLines = [true].repeat(PIC_H)
end

## Draws the bytes that changed since the last time, the paper where there was ink then the runs of ink over it: `paint(x, y, w, h, ink)`, `ink` being false for the paper.
func pictureRender(paint)
    for l = 1, pictureLines() do
        if not dirtyLines[l] then
            continue
        end
        dirtyLines[l] = false
        var y = l - 1
        var base = y * PIC_W
        for c = 0, PIC_W - 1 do
            var v = shown[base + c + 1]
            var was = drawn[base + c + 1]
            if v <> was then
                drawn[base + c + 1] = v
                if was <> 0 then
                    paint(c * 8, y, 8, 1, false)
                end
                var runs = RUNS[v + 1]
                for i = 1, #runs, 2 do
                    paint(c * 8 + runs[i], y, runs[i + 1], 1, true)
                end
            end
        end
    end
end
