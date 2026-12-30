## What the picture is made of, as data: where the bytes of a character cell are in the memory, the colours, the runs of pixels of a byte and, for the tests, the
## text on the screen, which has no memory of its own (it is a bitmap): each cell is looked up in the ROM's character set.
##
## The screen is 32 by 24 character cells of 8 by 8 pixels. The cell `c` (0 to 767, row * 32 + column) has its eight lines at 4000 + the third of the screen
## (rows 0 to 7, 8 to 15, 16 to 23) * 2048 + the line * 256 + the row within its third * 32 + the column, and its attribute at 5800 + c: bits 0 to 2 the ink,
## 3 to 5 the paper, 6 the brightness, 7 the flash.

import "machine.ol"
import "../lib/bitruns.ol"
import "../lib/textscreen.ol"

const CELL_COLS = 32
const CELL_ROWS = 24
const CHARS_AT = 0x3D00         ## the character set of the ROM, from the space (32), 8 bytes each, up to 127

## The address of the line `line` (0 to 7) of the cell `cell`.
func cellAddr(cell, line)
    return 0x4000 | ((cell & 0x300) << 3) | (line << 8) | (cell & 0xFF)
end

## The runs of set bits of a byte, RUNS[v + 1]: x1, w1, x2, w2... with the leftmost bit (bit 7) at 0.
global RUNS = bitRuns(8)

const NORMAL = 205 / 255        ## the level of a colour without brightness
const BRIGHT = 1

## The colour `n` (0 to 7: black, blue, red, magenta, green, cyan, yellow, white), bright or not: 16 values, 1 to 16 in `COLOURS`.
global COLOURS = []
for b = 0, 1 do
    var level = if b == 1 then BRIGHT else NORMAL
    for n = 0, 7 do
        COLOURS.push(Color(((n >> 1) & 1) * level, ((n >> 2) & 1) * level, (n & 1) * level))
    end
end

global drawnFlash = 0           ## the phase of the flash that the picture was last drawn in

## Whether a cell has to be drawn again: the program wrote in it, or it flashes and the phase has turned over.
func pictureDirty()
    var phase = flashPhase()
    if phase <> drawnFlash then
        drawnFlash = phase
        for c = 1, 768 do
            if (mem[ATTR_START + c] & 0x80) <> 0 then
                videoDirty[c] = true
            end
        end
    end
    return videoDirty.has(true)
end

## Hands each of those cells to `paint(cell, x, y, paper, ink)`: its place in the picture and its two entries of `COLOURS`, swapped while a cell that flashes is inverted.
func pictureRender(paint)
    for c = 1, 768 do
        if videoDirty[c] then
            videoDirty[c] = false
            var attr = mem[ATTR_START + c]
            var bright = ((attr >> 6) & 1) * 8 + 1
            var ink = (attr & 7) + bright
            var paper = ((attr >> 3) & 7) + bright
            if (attr & 0x80) <> 0 and drawnFlash == 1 then
                ink, paper = paper, ink
            end
            var cell = c - 1
            paint(cell, (cell & 31) * 8, (cell >> 5) * 8, paper, ink)
        end
    end
end

## The glyphs of the ROM's character set by their 8 lines, as a number, to find the character of a cell.
global glyphs = nil

## The 8 lines of 8 pixels that are `stride` bytes apart from the address `at`, as one number.
func glyphKey(at, stride)
    var k = 0
    for i = 0, 7 do
        k = (k << 8) | mem[at + i * stride + 1]
    end
    return k
end

func loadGlyphs()
    glyphs = {}
    for c = 32, 127 do
        glyphs[glyphKey(CHARS_AT + (c - 32) * 8, 1)] = if c == 127 then "©" else string.fromCode(c)
    end
end

## The 24 rows of text on the screen, as the ROM's character set shows them: a cell that is not a character of the set is a "?", a blank one a space.
func screenRows()
    if glyphs == nil then
        loadGlyphs()
    end
    var rows = []
    for r = 0, CELL_ROWS - 1 do
        var row = ""
        for c = 0, CELL_COLS - 1 do
            row += glyphs[glyphKey(cellAddr(r * CELL_COLS + c, 0), 256)] or "?"
        end
        rows.push(row)
    end
    return rows
end
