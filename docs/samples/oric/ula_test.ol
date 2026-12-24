## The video chip (docs/samples/oric/ula.ol), checked against the rules of the Oric's screen as they are written in its header: serial attributes,
## inverse video, the character sets, double height, flashing, hires and the lines that are drawn again. The memory is set by hand, a line is
## rendered into a grid of colours, and the colours are read back.

import "ula.ol"
import "../lib/emu_testlib.ol"

## A frame of the grid: SCREEN_H lines of SCREEN_W colours; `paint` writes into it.
var grid = []
for y = 1, SCREEN_H do
    grid.push([-1].repeat(SCREEN_W))
end
func paint(x, y, w, h, colour)
    for i = 0, w - 1 do
        grid[y + 1][x + i + 1] = colour
    end
end

func clearScreen()
    for i = TEXT_SCREEN, 0xBFDF do
        mem[i + 1] = 0x20
    end
    for i = HIRES_SCREEN, 0xBF3F do
        mem[i + 1] = 0
    end
    for i = CHARSET_HIRES, 0x9FFF do
        mem[i + 1] = 0
    end
    for i = CHARSET_STD, 0xBB7F do
        mem[i + 1] = 0
    end
    ulaReset()
    vidFrames = 0x10
    for y = 1, SCREEN_H do
        grid[y] = [-1].repeat(SCREEN_W)
    end
end

## Renders what needs it into the grid, which keeps what was drawn before, like the picture does; returns the lines drawn.
func render()
    return ulaRender(paint)
end

## The colours of the 6 pixels of cell `c` on line `y`.
func cell(y, c)
    var s = []
    for x = 0, 5 do
        s.push(grid[y + 1][c * 6 + x + 1])
    end
    return s
end

## The colours of a cell against the six expected.
func cells(name, got, want)
    for i = 1, 6 do
        assert(got[i] == want[i], "{name}: pixel {i} is {got[i]}, expected {want[i]}")
    end
end

func same(name, got, colour)
    for v in got do
        assert(v == colour, "{name}: got {got}, expected all {colour}")
    end
end

## The glyph of character 0x41 in the standard set: the first line is 0b101010 (pixels 0, 2, 4), the others empty.
func setGlyphA(base)
    for k = 0, 7 do
        mem[base + 0x41 * 8 + k + 1] = 0
    end
    mem[base + 0x41 * 8 + 1] = 0b101010
end

## Text
clearScreen()
check("every line is drawn the first time", render(), SCREEN_H)
check("and none when nothing changed", render(), 0)
same("a blank screen is black paper", cell(0, 0), 0)
check("every pixel of the line is painted", grid[1].has(-1), false)

clearScreen()
setGlyphA(CHARSET_STD)
mem[TEXT_SCREEN + 1] = 0x41
render()
cells("a character is white ink on black paper: its pixels", cell(0, 0), [7, 0, 7, 0, 7, 0])
cells("and its other lines are paper", cell(1, 0), [0, 0, 0, 0, 0, 0])

clearScreen()
setGlyphA(CHARSET_STD)
mem[TEXT_SCREEN + 1] = 0x01        ## ink red
mem[TEXT_SCREEN + 2] = 0x41
mem[TEXT_SCREEN + 3] = 0x12        ## paper green
mem[TEXT_SCREEN + 4] = 0x41
render()
same("an attribute is a cell of paper", cell(0, 0), 0)
cells("ink red", cell(0, 1), [1, 0, 1, 0, 1, 0])
same("the paper attribute is a cell of the new paper", cell(0, 2), 2)
cells("and the characters after it have it", cell(0, 3), [1, 2, 1, 2, 1, 2])
cells("attributes end with the line: the next starts white on black", cell(8, 0), [0, 0, 0, 0, 0, 0])
mem[TEXT_SCREEN + 40 + 1] = 0x41
ulaWrite(TEXT_SCREEN + 40)
render()
cells("the line below has the default colours again", cell(8, 0), [7, 0, 7, 0, 7, 0])

## Inverse video turns ink and paper into their complements, a cell and an attribute alike.
clearScreen()
setGlyphA(CHARSET_STD)
mem[TEXT_SCREEN + 1] = 0x41 | 0x80
mem[TEXT_SCREEN + 2] = 0x01
mem[TEXT_SCREEN + 3] = 0x41 | 0x80
mem[TEXT_SCREEN + 4] = 0x10 | 0x80
render()
cells("an inverse cell: ink 0 on paper 7", cell(0, 0), [0, 7, 0, 7, 0, 7])
cells("with an ink of 1, the complement is 6", cell(0, 2), [6, 7, 6, 7, 6, 7])
same("an inverse attribute is paper, complemented", cell(0, 3), 7)

## The alternate set is 1 KB above the standard one, and the text attributes pick it (bit 0).
clearScreen()
setGlyphA(CHARSET_STD)
for k = 0, 7 do
    mem[CHARSET_STD + 1024 + 0x41 * 8 + k + 1] = 0
end
mem[CHARSET_STD + 1024 + 0x41 * 8 + 1] = 0b111000
mem[TEXT_SCREEN + 1] = 0x09
mem[TEXT_SCREEN + 2] = 0x41
render()
cells("the alternate set", cell(0, 1), [7, 7, 7, 0, 0, 0])

## Double height: the character's lines are used twice, the upper half on an even row and the lower half on an odd one.
clearScreen()
for k = 0, 7 do
    mem[CHARSET_STD + 0x41 * 8 + k + 1] = k + 1
end
mem[TEXT_SCREEN + 1] = 0x0A
mem[TEXT_SCREEN + 2] = 0x41
mem[TEXT_SCREEN + 40 + 1] = 0x0A
mem[TEXT_SCREEN + 40 + 2] = 0x41
render()
cells("line 0 of a double height character", cell(0, 1), [0, 0, 0, 0, 0, 7])
cells("line 1 is the same data", cell(1, 1), cell(0, 1))
cells("line 2 is the next", cell(2, 1), [0, 0, 0, 0, 7, 0])
cells("the lower row starts at line 4 of the glyph", cell(8, 1), [0, 0, 0, 7, 0, 7])

## Flashing text shows for 16 frames and hides for 16.
clearScreen()
setGlyphA(CHARSET_STD)
mem[TEXT_SCREEN + 1] = 0x0C
mem[TEXT_SCREEN + 2] = 0x41
vidFrames = 0
render()
same("flashing text is hidden when bit 4 of the frame count is 0", cell(0, 1), 0)
for i = 1, 16 do
    ulaFrame()
end
check("and the lines that flash are drawn again when it changes", vidDirty[1], true)
render()
cells("flashing text shows when it is 1", cell(0, 1), [7, 0, 7, 0, 7, 0])

## Hires
## A frame starts in the mode the previous one ended in, as on the machine: the ROM puts the mode attribute at the start of every hires line,
## and the first of them is only read once the ULA is already in hires.
clearScreen()
vidModeOut[SCREEN_H] = 6
mem[HIRES_SCREEN + 1] = 0x1E        ## the video mode attribute: hires
mem[HIRES_SCREEN + 1 + 1] = 0b110011
mem[HIRES_SCREEN + 40 + 1] = 0x1E
mem[HIRES_SCREEN + 40 + 1 + 1] = 0b1001100   ## bit 6 marks a byte of pixels: with bits 5 and 6 both clear it would be an attribute
render()
cells("a hires cell is its six pixels", cell(0, 1), [7, 7, 0, 0, 7, 7])
cells("the next line reads the next 40 bytes", cell(1, 1), [0, 0, 7, 7, 0, 0])
cells("the cell of the mode attribute is paper", cell(0, 0), [0, 0, 0, 0, 0, 0])
cells("the last 24 lines are text again", cell(200, 0), [0, 0, 0, 0, 0, 0])
check("the mode is kept at the end of the frame", vidModeOut[SCREEN_H], 6)

## A line that changes the video mode makes the ones after it be drawn again, since they read from elsewhere.
clearScreen()
render()
mem[TEXT_SCREEN + 5 * 40 + 1] = 0x1E
ulaWrite(TEXT_SCREEN + 5 * 40)
check("a write to the text screen marks the 8 lines of its row", vidDirty[5 * 8 + 1] and vidDirty[5 * 8 + 8], true)
check("and not the one above", vidDirty[5 * 8], false)
var drawn = render()
check("a mode change draws the lines that follow it too", drawn, SCREEN_H - 5 * 8)

## A frame that ends in another mode than it began in: the next one starts from that mode, so the lines above the attribute are drawn again too.
clearScreen()
render()
check("a text screen starts in text mode", vidModeOut[SCREEN_H], 2)
mem[TEXT_SCREEN + 27 * 40 + 39 + 1] = 0x1E
ulaWrite(TEXT_SCREEN + 27 * 40 + 39)
mem[HIRES_SCREEN + 1] = 0b111111
ulaWrite(HIRES_SCREEN)
render()
check("the frame ends in hires", vidModeOut[SCREEN_H], 6)
render()
cells("and the next frame draws its first line from the hires screen", cell(0, 0), [7, 7, 7, 7, 7, 7])

## The writes that mark lines.
clearScreen()
render()
ulaWrite(HIRES_SCREEN + 40 * 7 + 3)
ulaWrite(0x9812)
check("a write to the hires screen, or to its character set, marks nothing in a picture of text", ulaDirty(), false)
ulaWrite(CHARSET_STD + 5)
check("a write to the character set marks every line", render(), SCREEN_H)
ulaWrite(TEXT_SCREEN + 27 * 40 + 39)
check("the last text row is lines 216 to 223", vidDirty[217] and vidDirty[224] and not vidDirty[216], true)
mem[TEXT_SCREEN + 27 * 40 + 39 + 1] = 0x1E
ulaWrite(TEXT_SCREEN + 27 * 40 + 39)
render()
render()
ulaWrite(HIRES_SCREEN + 40 * 7 + 3)
check("a write to a hires line marks that line", vidDirty[8], true)
check("and only it", render(), 1)
ulaWrite(CHARSET_STD + 5)
check("the standard set is lines of the bitmap then", [vidDirty[129], render()].join(","), "true,1")
ulaWrite(TEXT_SCREEN + 5)
check("and so is the top of the text screen", [vidDirty[177], render()].join(","), "true,1")
mem[HIRES_SCREEN + 40 * 9 + 10 + 1] = 0x1A
ulaWrite(HIRES_SCREEN + 40 * 9 + 10)
render()
ulaWrite(HIRES_SCREEN + 40 * 9 + 3)
check("a line that goes from the bitmap to the text half-way is marked by both", vidDirty[10], true)
mem[HIRES_SCREEN + 40 * 9 + 10 + 1] = 0
ulaWrite(HIRES_SCREEN + 40 * 9 + 10)
render()
render()
ulaWrite(0x9812)
check("a write to the hires character set marks the lines of text under the bitmap", [render(), vidDirty[1]].join(","), "24,false")

print("oric ula: ALL GREEN")
