## What the picture is made of, as data: where the bytes of a character cell are in the memory, the colours, the runs of pixels of a byte and, for the tests, the
## text on the screen, which has no memory of its own (it is a bitmap): each cell is looked up in the ROM's character set.
##
## The screen is 32 by 24 character cells of 8 by 8 pixels. The cell `c` (0 to 767, row * 32 + column) has its eight lines at 4000 + the third of the screen
## (rows 0 to 7, 8 to 15, 16 to 23) * 2048 + the line * 256 + the row within its third * 32 + the column, and its attribute at 5800 + c: bits 0 to 2 the ink,
## 3 to 5 the paper, 6 the brightness, 7 the flash.

import "bus.ol"

const CELL_COLS = 32
const CELL_ROWS = 24
const CHARS_AT = 0x3D00         ## the character set of the ROM, from the space (32), 8 bytes each, up to 127

## The address of the line `line` (0 to 7) of the cell `cell`.
func cellAddr(cell, line)
    return 0x4000 | ((cell & 0x300) << 3) | (line << 8) | (cell & 0xFF)
end

## Where each bit of a byte begins its run: RUNS[v + 1] is x1, w1, x2, w2... of the bits that are set, the leftmost (bit 7) at 0.
global RUNS = []
for v = 0, 255 do
    var runs = []
    var x = 0
    while x < 8 do
        if (v & (0x80 >> x)) <> 0 then
            var w = 1
            while x + w < 8 and (v & (0x80 >> (x + w))) <> 0 do
                w += 1
            end
            runs.push(x)
            runs.push(w)
            x += w
        else
            x += 1
        end
    end
    RUNS.push(runs)
end

const NORMAL = 205 / 255        ## the level of a colour without brightness
const BRIGHT = 1

## The colour `n` (0 to 7: black, blue, red, magenta, green, cyan, yellow, white), bright or not: 16 values, 1 to 16 in `COLOURS`.
global COLOURS = []
for b = 0, 1 do
    var level = b == 1 and BRIGHT or NORMAL
    for n = 0, 7 do
        COLOURS.push(Color(((n >> 1) & 1) * level, ((n >> 2) & 1) * level, (n & 1) * level))
    end
end

## The glyphs of the ROM's character set by their 8 lines, as a number, to find the character of a cell.
global glyphs = nil

func glyphKey(bytes)
    var k = 0
    for b in bytes do
        k = k * 256 + b
    end
    return k
end

func loadGlyphs()
    glyphs = {}
    for c = 32, 127 do
        var lines = []
        for i = 0, 7 do
            lines.push(mem[CHARS_AT + (c - 32) * 8 + i + 1])
        end
        var ch = c == 127 and "©" or string.fromCode(c)
        glyphs[glyphKey(lines)] = ch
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
            var lines = []
            for i = 0, 7 do
                lines.push(mem[cellAddr(r * 32 + c, i) + 1])
            end
            var ch = glyphs[glyphKey(lines)]
            row += ch <> nil and ch or "?"
        end
        rows.push(row)
    end
    return rows
end

## Whether `text` is on the screen.
func onScreen(text)
    for row in screenRows() do
        if row.find(text) <> nil then
            return true
        end
    end
    return false
end
