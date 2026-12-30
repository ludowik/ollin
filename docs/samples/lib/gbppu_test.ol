## The picture chip of the Game Boy (docs/samples/lib/gbppu.ol): the modes of a line and their times, LY and its coincidence with LYC, the interrupts, the locks on the memory,
## the background, the window, the sprites, and what a register written in the middle of a line does to the pixels after it. The chip is run by hand: `ppuAdvance(t)` to a time,
## then a look at what it holds. Every time below is in dots from the moment the chip was started at 0.

import "sm83_testlib.ol"
import "sm83.ol"
import "gbppu.ol"

import "../lib/emu_testlib.ol"

func start()
    ppuPowerOn()
    regIF = 0
    regIE = 0
end

## Turns the screen on at time 0, the way a game does, with the registers as written first.
func startOn(lcdcValue)
    startWithWindow(lcdcValue, 0, 0)
end

## The same with the window registers set before the screen turns on, as WY is compared with LY from the first line.
func startWithWindow(lcdcValue, wyValue, wxValue)
    start()
    ppuWrite(0xFF4A, wyValue, 0)
    ppuWrite(0xFF4B, wxValue, 0)
    ppuWrite(0xFF47, 0xE4, 0)
    ppuWrite(0xFF48, 0xE4, 0)
    ppuWrite(0xFF49, 0xE4, 0)
    ppuWrite(0xFF40, lcdcValue, 0)
    firstLine = false
    ppuAdvance(0)
end

func px(x, y)
    return lcd[y * 160 + x + 1]
end

## A tile: eight rows of the same two bytes.
func setTile(n, lo, hi)
    for r = 0, 7 do
        vram[n * 16 + r * 2 + 1] = lo
        vram[n * 16 + r * 2 + 2] = hi
    end
end

func setMap(base, col, row, tile)
    vram[base + row * 32 + col + 1] = tile
end

func setSprite(i, y, x, tile, flags)
    oam[i * 4 + 1] = y
    oam[i * 4 + 2] = x
    oam[i * 4 + 3] = tile
    oam[i * 4 + 4] = flags
end

func line(y, x0, x1)
    var s = ""
    for x = x0, x1 do
        s += "{px(x, y)}"
    end
    return s
end

## ── The modes of a line, and the frame ───────────────────────────────────────────────────────────────────────────────────────

startOn(0x91)
check("dot 0: mode 2", statRead() & 3, 2)
check("dot 0: the sprite memory is locked", oamLocked, true)
check("dot 0: the video RAM is not", vramLocked, false)
ppuAdvance(79)
check("dot 79: mode 2", statRead() & 3, 2)
ppuAdvance(80)
check("dot 80: mode 3", statRead() & 3, 3)
check("mode 3 locks the video RAM", vramLocked, true)
check("mode 3 locks the sprite memory", oamLocked, true)
ppuAdvance(251)
check("dot 251: mode 3", statRead() & 3, 3)
ppuAdvance(252)
check("dot 252: mode 0, 172 dots of mode 3", statRead() & 3, 0)
check("mode 0 frees the video RAM", vramLocked, false)
check("mode 0 frees the sprite memory", oamLocked, false)
ppuAdvance(455)
check("dot 455: mode 0", statRead() & 3, 0)
check("LY of line 0", ppuRead(0xFF44), 0)
ppuAdvance(456)
check("dot 456: line 1", ppuRead(0xFF44), 1)
check("mode 2 again", statRead() & 3, 2)
ppuAdvance(144 * 456 - 1)
check("the last visible dot: mode 0", statRead() & 3, 0)
check("no vertical blank yet", regIF & 1, 0)
ppuAdvance(144 * 456)
check("line 144: mode 1", statRead() & 3, 1)
check("the vertical blank is requested", regIF & 1, 1)
check("a frame is counted", frames, 1)
check("mode 1 leaves the memory free", oamLocked or vramLocked, false)
ppuAdvance(153 * 456 + 3)
check("line 153: LY", ppuRead(0xFF44), 153)
ppuAdvance(153 * 456 + 4)
check("line 153: LY reads 0 from the 4th dot", ppuRead(0xFF44), 0)
ppuAdvance(154 * 456 - 1)
check("the last dot of the frame is still mode 1", statRead() & 3, 1)
ppuAdvance(154 * 456)
check("a frame is 70,224 dots: back to line 0", ppuRead(0xFF44), 0)
check("and mode 2", statRead() & 3, 2)
check("the frames", frames, 1)
ppuAdvance(154 * 456 + 144 * 456)
check("the second frame", frames, 2)

## ── STAT and LYC ─────────────────────────────────────────────────────────────────────────────────────────────────────────────

startOn(0x91)
ppuWrite(0xFF41, 0x08, 0)
regIF = 0
ppuAdvance(251)
check("mode 0 not reached: no request", regIF & 2, 0)
ppuAdvance(252)
check("the request of mode 0", regIF & 2, 2)
regIF = 0
ppuAdvance(456 + 80)
check("it is not asked again in the same mode", regIF & 2, 0)
ppuAdvance(456 + 252)
check("but on the next line", regIF & 2, 2)

startOn(0x91)
ppuWrite(0xFF41, 0x20, 0)
regIF = 0
ppuAdvance(455)
check("mode 2 not enabled to start with: nothing on line 0 before the end", regIF & 2, 0)
ppuAdvance(456)
check("the request of mode 2 at the start of line 1", regIF & 2, 2)

startOn(0x91)
ppuWrite(0xFF41, 0x10, 0)
regIF = 0
ppuAdvance(143 * 456 + 455)
check("mode 1 not reached", regIF & 2, 0)
ppuAdvance(144 * 456)
check("the request of mode 1", regIF & 2, 2)

startOn(0x91)
ppuWrite(0xFF45, 5, 0)
ppuWrite(0xFF41, 0x40, 0)
regIF = 0
ppuAdvance(5 * 456 + 3)
check("LYC: the flag is not up at the start of the line", statRead() & 4, 0)
check("LYC: no request yet", regIF & 2, 0)
ppuAdvance(5 * 456 + 4)
check("LYC: the flag from the 4th dot", statRead() & 4, 4)
check("LYC: the request", regIF & 2, 2)
regIF = 0
ppuAdvance(6 * 456 + 10)
check("LYC: the flag goes down on the next line", statRead() & 4, 0)
check("LYC: no second request", regIF & 2, 0)

## LYC = 153 matches on the last line; LYC = 0 matches once per frame, from line 0.
startOn(0x91)
ppuWrite(0xFF45, 153, 0)
ppuWrite(0xFF41, 0x40, 0)
regIF = 0
ppuAdvance(153 * 456 + 100)
check("LYC 153: the flag", statRead() & 4, 4)
check("LYC 153: the request", regIF & 2, 2)
startOn(0x91)
ppuWrite(0xFF45, 0, 0)
ppuWrite(0xFF41, 0x40, 0)
regIF = 0
ppuAdvance(100)
check("LYC 0: the request on the first line", regIF & 2, 2)
regIF = 0
ppuAdvance(154 * 456 + 100)
check("LYC 0: one request for the next frame", regIF & 2, 2)
regIF = 0
ppuAdvance(153 * 456 + 100 + 154 * 456 - 154 * 456)
check("LYC 0: and none on line 153", regIF & 2, 0)

## A write to STAT while the chip is in mode 0 asks for a request on a DMG, even when it enables nothing that holds.
startOn(0x91)
ppuWrite(0xFF45, 100, 0)
regIF = 0
ppuAdvance(300)
ppuWrite(0xFF41, 0x00, 300)
check("a STAT write in mode 0 makes a spurious request", regIF & 2, 2)
startOn(0x91)
ppuWrite(0xFF45, 100, 0)
regIF = 0
ppuAdvance(40)
ppuWrite(0xFF41, 0x00, 40)
check("none in mode 2", regIF & 2, 0)

## ── The screen turned off and on ─────────────────────────────────────────────────────────────────────────────────────────────

startOn(0x91)
ppuAdvance(3 * 456 + 100)
ppuWrite(0xFF40, 0x11, 3 * 456 + 100)
check("off: LY is 0", ppuRead(0xFF44), 0)
check("off: mode 0", statRead() & 3, 0)
check("off: the memory is free", oamLocked or vramLocked, false)
ppuAdvance(10 * 456)
check("off: nothing runs", ppuRead(0xFF44), 0)
ppuWrite(0xFF40, 0x91, 10 * 456)
ppuAdvance(10 * 456)
check("on: line 0, with no mode 2 on its first line", statRead() & 3, 0)
ppuAdvance(10 * 456 + 80)
check("on: mode 3 at dot 80 all the same", statRead() & 3, 3)
ppuAdvance(10 * 456 + 456)
check("on: line 1", ppuRead(0xFF44), 1)
check("on: it has its mode 2", statRead() & 3, 2)

## ── The background ───────────────────────────────────────────────────────────────────────────────────────────────────────────

startOn(0x91)
setTile(1, 0xFF, 0xFF)
setMap(0x1800, 0, 0, 1)
ppuAdvance(300)
check("background: the first tile is colour 3", line(0, 0, 9), "3333333300")
ppuAdvance(456 + 300)
check("background: the next line is the same tile", line(1, 0, 9), "3333333300")
ppuAdvance(8 * 456 + 300)
check("background: the 9th row of the map is the empty tile", line(8, 0, 9), "0000000000")

startOn(0x91)
setTile(1, 0xFF, 0x00)
setTile(2, 0x00, 0xFF)
setTile(3, 0xF0, 0xCC)
setMap(0x1800, 0, 0, 3)
setMap(0x1800, 1, 0, 1)
setMap(0x1800, 2, 0, 2)
ppuAdvance(300)
check("background: colours from the two bit planes", line(0, 0, 23), "331122001111111122222222")

startOn(0x91)
setTile(1, 0xFF, 0xFF)
setMap(0x1800, 0, 0, 1)
ppuWrite(0xFF43, 3, 0)
ppuAdvance(300)
check("scroll X: the first tile is cut", line(0, 0, 9), "3333300000")

startOn(0x91)
setTile(1, 0xFF, 0xFF)
setMap(0x1800, 0, 1, 1)
ppuWrite(0xFF42, 8, 0)
ppuAdvance(300)
check("scroll Y: the second row of the map comes first", line(0, 0, 9), "3333333300")
ppuAdvance(8 * 456 + 300)
check("scroll Y: the row after is empty", line(8, 0, 9), "0000000000")

startOn(0x91)
setTile(1, 0xFF, 0xFF)
setMap(0x1800, 31, 0, 1)
ppuWrite(0xFF43, 252, 0)
ppuAdvance(300)
check("scroll X: the map wraps after 256 pixels", line(0, 0, 11), "333300000000")

startOn(0x91)
setTile(1, 0xFF, 0xFF)
setMap(0x1C00, 0, 0, 1)
setMap(0x1800, 0, 0, 0)
ppuWrite(0xFF40, 0x99, 0)
ppuAdvance(300)
check("the other background map (LCDC bit 3)", line(0, 0, 9), "3333333300")

## Tile data at 8800: tiles 0-127 are at 9000, 128-255 at 8800.
startOn(0x81)
setTile(1, 0xFF, 0xFF)
vram[0x1000 + 1 * 16 + 1] = 0xFF
vram[0x1000 + 1 * 16 + 2] = 0xFF
setMap(0x1800, 0, 0, 1)
setMap(0x1800, 1, 0, 0xFF)
vram[0x0FF0 + 1] = 0xFF
vram[0x0FF0 + 2] = 0x00
ppuAdvance(300)
check("tile data at 8800: tile 1 is at 9010", line(0, 0, 7), "33333333")
check("tile data at 8800: tile 255 is at 8FF0", line(0, 8, 15), "11111111")

## LCDC bit 0 off: the background is colour 0 (the sprites stay).
startOn(0x90)
setTile(1, 0xFF, 0xFF)
setMap(0x1800, 0, 0, 1)
ppuAdvance(300)
check("background off: colour 0", line(0, 0, 9), "0000000000")

## The palette.
startOn(0x91)
setTile(1, 0xFF, 0xFF)
setTile(2, 0xFF, 0x00)
setMap(0x1800, 0, 0, 1)
setMap(0x1800, 1, 0, 2)
ppuWrite(0xFF47, 0x1B, 0)
ppuAdvance(300)
check("BGP 0x1B reverses the shades", line(0, 0, 15), "0000000022222222")
check("and colour 0 becomes 3", px(100, 0), 3)

## ── The window ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

startOn(0xF1)
setTile(1, 0xFF, 0xFF)
setTile(2, 0xFF, 0x00)
setMap(0x1C00, 0, 0, 2)
setMap(0x1C00, 1, 0, 1)
ppuWrite(0xFF4B, 7 + 16, 0)
ppuAdvance(300)
check("window: it starts at WX - 7", line(0, 12, 19), "00001111")
check("window: the first tile of its map", line(0, 16, 31), "1111111133333333")
ppuAdvance(456 + 300)
check("window: its second line is still in the first row of its map", line(1, 12, 19), "00001111")

## A line of the window is counted only when it is drawn.
startWithWindow(0xF1, 2, 7)
setTile(1, 0xFF, 0xFF)
setMap(0x1C00, 0, 1, 1)
ppuAdvance(2 * 456 + 300)
check("window: WY not reached on line 1", line(1, 0, 3), "0000")
check("window: it starts at WY", line(2, 0, 3), "0000")
ppuAdvance(10 * 456 + 300)
check("window: its 9th line is the row 1 of its map", line(10, 0, 7), "33333333")
check("window: its 8th is not", line(9, 0, 7), "00000000")

## WX below 7 shows the window from its left edge cut.
startOn(0xF1)
setTile(1, 0x0F, 0x0F)
setMap(0x1C00, 0, 0, 1)
ppuWrite(0xFF4B, 3, 0)
ppuAdvance(300)
check("window: WX 3 cuts 4 pixels of the tile", line(0, 0, 7), "33330000")

## ── The sprites ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

startOn(0x93)
setTile(2, 0xFF, 0x00)
setSprite(0, 16, 8, 2, 0)
ppuAdvance(300)
check("sprite: at the top left corner", line(0, 0, 9), "1111111100")
ppuAdvance(7 * 456 + 300)
check("sprite: 8 lines high", px(0, 7), 1)
ppuAdvance(8 * 456 + 300)
check("sprite: and no more", px(0, 8), 0)

startOn(0x93)
setTile(2, 0x80, 0x00)
setSprite(0, 16, 8, 2, 0x20)
setSprite(1, 16 + 8, 8, 2, 0x40)
setSprite(2, 16 + 16, 16, 2, 0x60)
ppuAdvance(300)
check("sprite: flipped in x", line(0, 0, 7), "00000001")
ppuAdvance(9 * 456 + 300)
check("sprite: unflipped", line(8, 0, 7), "10000000")
ppuAdvance(17 * 456 + 300)
check("sprite: the two flips", line(16, 8, 15), "00000001")

startOn(0x93)
setTile(2, 0xFF, 0x00)
vram[2 * 16 + 1] = 0xFF
vram[2 * 16 + 3] = 0x00
vram[2 * 16 + 2] = 0x00
vram[2 * 16 + 4] = 0x00
setSprite(0, 16, 8, 2, 0x40)
ppuAdvance(300)
check("sprite: flipped in y, the rows are the same here", line(0, 0, 3), "1111")

## A sprite that is not the same on every row shows its flip in y.
startOn(0x93)
for r = 0, 7 do
    vram[2 * 16 + r * 2 + 1] = if r == 0 then 0xFF else 0x00
    vram[2 * 16 + r * 2 + 2] = 0x00
end
setSprite(0, 16, 8, 2, 0x40)
ppuAdvance(7 * 456 + 300)
check("sprite: the first row of the tile is shown on the last line", px(0, 7), 1)
check("sprite: and not on the first", px(0, 0), 0)

## 8 x 16: a tile pair, the low bit of the tile number ignored.
startOn(0x97)
setTile(4, 0xFF, 0x00)
setTile(5, 0x00, 0xFF)
setSprite(0, 16, 8, 5, 0)
ppuAdvance(300)
check("8x16: the upper tile", px(0, 0), 1)
ppuAdvance(8 * 456 + 300)
check("8x16: the lower tile", px(0, 8), 2)
ppuAdvance(16 * 456 + 300)
check("8x16: 16 lines high", px(0, 16), 0)

## The palette, behind the background, the order.
startOn(0x93)
setTile(1, 0xFF, 0xFF)
setTile(2, 0xFF, 0x00)
setMap(0x1800, 0, 0, 1)
setSprite(0, 16, 8, 2, 0x80)
setSprite(1, 16, 16, 2, 0x80)
ppuWrite(0xFF49, 0x1B, 0)
ppuAdvance(300)
check("sprite behind the background: the background wins on its colours 1-3", line(0, 0, 7), "33333333")
check("sprite behind the background: but shows on colour 0", line(0, 8, 15), "11111111")

startOn(0x93)
setTile(2, 0xFF, 0x00)
setSprite(0, 16, 8, 2, 0x10)
ppuWrite(0xFF48, 0xE4, 0)
ppuWrite(0xFF49, 0x1B, 0)
ppuAdvance(300)
check("sprite palette 1", line(0, 0, 3), "2222")

startOn(0x93)
setTile(2, 0xFF, 0x00)
setTile(3, 0x00, 0xFF)
setSprite(0, 16, 12, 3, 0)
setSprite(1, 16, 8, 2, 0)
ppuAdvance(300)
check("sprites: the leftmost is in front", line(0, 0, 15), "1111111122220000")
check("sprites: the other shows where the first stops", line(0, 4, 11), "11112222")

startOn(0x93)
setTile(2, 0xFF, 0x00)
setTile(3, 0x00, 0xFF)
setSprite(0, 16, 8, 3, 0)
setSprite(1, 16, 8, 2, 0)
ppuAdvance(300)
check("sprites at the same x: the first in the sprite memory is in front", line(0, 0, 3), "2222")

## At most ten sprites on a line.
startOn(0x93)
setTile(2, 0xFF, 0x00)
for i = 0, 10 do
    setSprite(i, 16, 8 + i * 8, 2, 0)
end
ppuAdvance(800)
check("sprites: ten on a line", line(0, 0, 79), string.repeat("1", 80))
check("sprites: the eleventh is not drawn", line(0, 80, 87), "00000000")

startOn(0x93)
setTile(2, 0xFF, 0x00)
setSprite(39, 16, 8, 2, 0)
ppuAdvance(300)
check("sprite: the last of the sprite memory is drawn too", line(0, 0, 7), "11111111")

## No sprites with LCDC bit 1 off.
startOn(0x91)
setTile(2, 0xFF, 0x00)
setSprite(0, 16, 8, 2, 0)
ppuAdvance(300)
check("sprites off: none", line(0, 0, 7), "00000000")

## A sprite partly off the left edge.
startOn(0x93)
setTile(2, 0xFF, 0x00)
setSprite(0, 16, 4, 2, 0)
ppuAdvance(300)
check("sprite partly off the left edge", line(0, 0, 5), "111100")

## ── Time inside mode 3 ───────────────────────────────────────────────────────────────────────────────────────────────────────

startOn(0x93)
setTile(2, 0xFF, 0x00)
setSprite(0, 16, 8, 2, 0)
ppuAdvance(252)
check("a sprite lengthens mode 3: still on at 252", statRead() & 3, 3)
ppuAdvance(252 + 10)
check("a sprite aligned with its tile costs 11 dots: still on", statRead() & 3, 3)
ppuAdvance(252 + 11)
check("then mode 0", statRead() & 3, 0)

startOn(0x91)
ppuWrite(0xFF43, 5, 0)
ppuAdvance(252 + 4)
check("scroll X lengthens mode 3 by its low bits", statRead() & 3, 3)
ppuAdvance(252 + 5)
check("then mode 0", statRead() & 3, 0)

startOn(0xB1)
ppuWrite(0xFF4B, 7 + 40, 0)
ppuAdvance(252 + 5)
check("the window lengthens mode 3 by 6 (still on after 252 + 5)", statRead() & 3, 3)
ppuAdvance(252 + 6)
check("then mode 0", statRead() & 3, 0)

## ── A register written in the middle of a line ──────────────────────────────────────────────────────────────────────────────────

startOn(0x91)
setTile(1, 0xFF, 0xFF)
for c = 0, 19 do
    setMap(0x1800, c, 0, 1)
end
var at = 80 + 12 + 80
ppuAdvance(at)
ppuWrite(0xFF47, 0x1B, at)
ppuAdvance(300)
check("BGP written in mid-line: the pixels before are as they were", line(0, 77, 79), "333")
check("BGP written in mid-line: the pixels from that dot are new", line(0, 80, 82), "000")

startOn(0x91)
setTile(1, 0xFF, 0xFF)
setMap(0x1800, 0, 0, 1)
setMap(0x1800, 1, 0, 1)
setMap(0x1800, 2, 0, 1)
at = 80 + 12 + 4
ppuAdvance(at)
ppuWrite(0xFF40, 0x90, at)
ppuAdvance(300)
check("LCDC bit 0 cleared in mid-line: the pixels before stay", line(0, 0, 3), "3333")
check("LCDC bit 0 cleared in mid-line: those after are colour 0", line(0, 4, 7), "0000")

## A tile already fetched keeps its data: the tile map written after the fetch changes the next tile only.
startOn(0x91)
setTile(1, 0xFF, 0xFF)
setTile(2, 0xFF, 0x00)
setMap(0x1800, 0, 0, 1)
setMap(0x1800, 1, 0, 1)
at = 80 + 12 + 1
ppuAdvance(at)
setMap(0x1800, 0, 0, 2)
setMap(0x1800, 1, 0, 2)
ppuAdvance(300)
check("a tile already fetched is kept", line(0, 0, 7), "33333333")
check("the next one is fetched afterwards", line(0, 8, 15), "11111111")

## The next tile is fetched `FETCH_LEAD` pixels before it is shown: a map entry written before that moment is used, one written after it is not.
startOn(0x91)
setTile(1, 0xFF, 0xFF)
setTile(2, 0xFF, 0x00)
setMap(0x1800, 1, 0, 1)
ppuAdvance(80 + 12 + 1)
setMap(0x1800, 1, 0, 2)
ppuAdvance(300)
check("a map entry written before the fetch of its tile is used", line(0, 8, 15), "11111111")
startOn(0x91)
setTile(1, 0xFF, 0xFF)
setTile(2, 0xFF, 0x00)
setMap(0x1800, 1, 0, 1)
ppuAdvance(80 + 12 + 4)
setMap(0x1800, 1, 0, 2)
ppuAdvance(300)
check("one written after it is not", line(0, 8, 15), "33333333")

## Turning the screen off in the middle of a line leaves nothing of it behind.
startOn(0x93)
setTile(2, 0xFF, 0x00)
setSprite(0, 16, 8, 2, 0)
ppuAdvance(150)
ppuWrite(0xFF40, 0x13, 150)
setSprite(0, 0, 0, 0, 0)
ppuWrite(0xFF40, 0x93, 150)
firstLine = false
ppuAdvance(150 + 5 * 456 + 300)
check("a sprite of the line that was cut is not drawn again", line(0, 0, 7), "00000000")
check("nor on a later line", line(5, 0, 7), "00000000")
startWithWindow(0xF1, 0, 7)
setTile(1, 0xFF, 0xFF)
setMap(0x1C00, 0, 1, 1)
ppuAdvance(150)
ppuWrite(0xFF40, 0x71, 150)
ppuWrite(0xFF40, 0xF1, 150)
ppuWrite(0xFF4B, 200, 150)
firstLine = false
ppuAdvance(150 + 300)
check("the window line counter does not count the line that was cut", winLine, 0)

## The first line after the screen is turned on has no sprites (it has no mode 2), and the window needs the background.
start()
ppuWrite(0xFF47, 0xE4, 0)
ppuWrite(0xFF48, 0xE4, 0)
setTile(2, 0xFF, 0x00)
setSprite(0, 16, 8, 2, 0)
ppuWrite(0xFF40, 0x93, 0)
ppuAdvance(300)
check("no sprite on the first line", line(0, 0, 7), "00000000")
ppuAdvance(456 + 300)
check("but on the next", line(1, 0, 7), "11111111")
startWithWindow(0xB0, 0, 47)
ppuAdvance(300)
check("window with the background off: no stall", statRead() & 3, 0)
check("window with the background off: the line counter stays", winLine, 0)

## The chip does not draw by itself: only `ppuAdvance` runs it.
startOn(0x91)
setTile(1, 0xFF, 0xFF)
setMap(0x1800, 0, 0, 1)
check("nothing is drawn before the chip is run", px(0, 0), 0)
