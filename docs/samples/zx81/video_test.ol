## The picture of the ZX81 as data (docs/samples/zx81/video.ol): the text of the character codes, and the last whole picture drawn line by line, which must come out the
## same whether it is drawn whole or only where it changed.

import "video.ol"
import "tape.ol"
import "../lib/emu_testlib.ol"

## The characters

check("a letter", zxChar(0x26), "A")
check("the last letter", zxChar(0x3F), "Z")
check("a digit", zxChar(0x1C), "0")
check("a space", zxChar(0), " ")
check("a sign", zxChar(0x1B), ".")
check("inverse video does not change the text", zxChar(0x80 + 0x26), "A")
check("a code with no text is a question mark", zxChar(0x40), "?")
machineReset()
mem.overwrite(0x5000 + 1, [0x26, 0x1B, 0x16, 0x80 + 0x1D, 0x26])
check("a name keeps its signs, and ends with the character that has bit 7", nameAt(0x5000), "A.-1")

## The picture

global grid = [0].repeat(PIC_W * 8 * PIC_H)        ## the pixels painted: 1 for ink, 0 for paper
global painted = 0

func paint(x, y, w, h, ink)
    painted += 1
    for px = x, x + w - 1 do
        grid[y * PIC_W * 8 + px + 1] = if ink then 1 else 0
    end
end

func render()
    painted = 0
    pictureRender(paint)
end

## How many pixels of the lines of the picture are not what the machine shows.
func wrongPixels()
    var wrong = 0
    for l = 0, pictureLines() - 1 do
        for x = 0, PIC_W * 8 - 1 do
            if grid[l * PIC_W * 8 + x + 1] <> ((shown[l * PIC_W + (x >> 3) + 1] >> (7 - (x & 7))) & 1) then
                wrong += 1
            end
        end
    end
    return wrong
end

## The processor has drawn a picture of `lines` lines, the byte of line l and column c being `byteAt(l, c)`, and it is shown.
func drawPicture(lines, byteAt)
    dispLine = lines
    for l = 0, lines - 1 do
        curEnds[l + 1] = PIC_W
        for c = 0, PIC_W - 1 do
            var at = l * PIC_W + c + 1
            pix[at] = byteAt(l, c)
            if pix[at] <> shown[at] then
                changing[l + 1] = true
            end
        end
    end
    presentFrame()
end

machineReset()
check("a machine that was just switched on has the 192 lines of the ROM's picture", pictureLines(), PIC_NORMAL)
check("all of it is still to be drawn", pictureDirty(), true)
render()
check("which is blank: there is nothing to paint on the paper", "{painted},{wrongPixels()}", "0,0")
check("once it is drawn there is nothing left to draw", pictureDirty(), false)

drawPicture(PIC_NORMAL, func(l, c) return (l * 37 + c * 11) & 0xFF end)
render()
check("every run of ink is where the bytes of the picture have it", wrongPixels(), 0)
drawPicture(PIC_NORMAL, func(l, c) return if l == 100 then 0x18 else (l * 37 + c * 11) & 0xFF end)
render()
check("a line that changed is drawn alone, and in each byte the paper then the run", "{painted},{wrongPixels()}", "64,0")

drawPicture(248, func(l, c) return 0xFF end)
check("a program may draw more lines than the ROM", pictureLines(), 248)
drawPicture(241, func(l, c) return 0xFF end)
check("the picture is whole rows", pictureLines(), 248)
drawPicture(100, func(l, c) return 0xFF end)
for i = 1, 2 do
    dispLine = 1
    presentFrame()
end
check("a picture starts blank, whatever the ones before it had", "{shown[1]},{shown[99 * PIC_W + 1]}", "0,0")
drawPicture(100, func(l, c) return 0xFF end)
check("and never fewer than the 24 of the ROM", pictureLines(), PIC_NORMAL)
render()
grid = [0].repeat(#grid)
pictureRedraw()
render()
check("asked for, the whole picture is drawn again", wrongPixels(), 0)

drawPicture(248, func(l, c) return 0xFF end)
machineReset()
render()
check("the picture of the program before is gone when the machine is switched on again, its height too", "{pictureLines()},{wrongPixels()}", "192,0")

print("zx81 video: ALL GREEN")
