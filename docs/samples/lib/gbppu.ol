## The picture chip of the Game Boy (DMG), run line by line, dot by dot where it matters. Arrays begin at 1 in Ollin, so the byte at offset A is array[A + 1].
##
## Time is the console's: one dot is one T-state, a line is 456 dots, a frame 154 lines (70,224 dots). Lines 0-143 are drawn: mode 2 (the sprite memory is searched, 80 dots), mode 3 (the line
## is drawn, 172 dots and more: a scroll by SCX, a window and every sprite on the line add to it) and mode 0 (the rest); lines 144-153 are the vertical blank, mode 1.
##
## The chip is LAZY. `ppuAdvance(t)` runs it up to the absolute time `t` (the machine calls it before every access that can see the chip, with the time of that very access) and
## nothing else runs it. In mode 3 the pixels are drawn up to `t` and no further, with the registers as they stand, so a register written in the middle of a line changes the pixels
## from that dot on; when nothing is written the line is drawn in one run. The background tiles are fetched a few pixels ahead of where they are shown (`FETCH_LEAD`), and a tile
## already fetched keeps the data it was fetched with, as on the chip.
##
## What the chip owns: the video RAM `vram` and the sprite memory `oam`, locked to the processor in the modes that use them (`vramLocked`, `oamLocked`), the registers, the
## frame `lcd` (160 x 144 shades 0-3, as the palettes make them) and the interrupt requests: it sets bits 0 (vertical blank) and 1 (STAT) of `regIF`, which the core owns.
##
## What is approximated: the length of mode 3 (a sprite costs 6 dots plus what its position in the tile makes it wait, the window 6), the first line after the screen is turned on, the
## moment inside a line at which the chip locks the memory (taken at the dots 0, 80 and the end of mode 3), and the SCX written during a line (its low bits are read at the start).

import "keep.ol"

const LINE_DOTS = 456
const LCD_W = 160
const LCD_H = 144                ## the picture; the lines after it are the vertical blank
const FRAME_LINES = 154
const FETCH_LEAD = 6            ## a tile is fetched this many pixels before it is shown
const FIRST_PIXEL = 12          ## dots between the start of mode 3 and the first pixel (the fetcher fills its first tile)

global vram = [0].repeat(0x2000)
global oam = [0].repeat(0xA0)
global vramLocked = false
global oamLocked = false
global lcd = [0].repeat(LCD_W * LCD_H)
global frames = 0               ## the frames completed since the chip was reset: the machine looks at it to know when to show one

global lcdc = 0
global statEn = 0               ## the interrupt enables of STAT, bits 3-6
global scy = 0
global scx = 0
global lyc = 0
global wy = 0
global wx = 0
global bgPal = [0, 1, 2, 3]     ## the shade of each colour of the background, from BGP
global obPal0 = [0, 1, 2, 3]
global obPal1 = [0, 1, 2, 3]

global ppuOn = false
global lineT = 0                ## the time of dot 0 of the current line
global ppuLine = 0              ## 0-153
global lyReg = 0                ## what LY reads: the line, but 0 in the last dots of line 153
global phase = 0                ## the next event of the line: 0 start, 1 the LY=LYC check, 2 start of mode 3, 3 end of mode 3, 4 end of the line
global mode = 0
global firstLine = false        ## the line drawn right after the screen was turned on: it has no mode 2
global lycFlag = false
global statLine = false         ## the combined STAT signal: a request is made when it rises
global winLine = 0              ## the next line of the window to be drawn
global wyHit = false            ## WY has been met in this frame
global winShown = false         ## the window was drawn on this line

## The line being drawn.
global m3End = 0                ## dots from the start of the line to the end of mode 3
global emitBase = 0             ## the time at which pixel 0 is drawn, before the stalls
global rX = 0                   ## the next pixel to draw
global rFine = 0                ## SCX & 7 at the start of the line: pixels thrown away from the first tile
global bgBlock = 0              ## the next background tile of the line
global winBlock = 0
global winOn = false            ## the window has started on this line
global winPending = false      ## it will start at pixel `winX`
global winX = 0
global winSkip = 0              ## the pixels of its first tile that lie left of the screen (WX below 7)
global curRow = 0               ## the tile being drawn: 2 bits a pixel, the leftmost in the top bits
global curX0 = 0                ## the screen x of its first pixel
global curEnd = 0
global nxtRow = 0
global nxtX0 = 0
global nxtEnd = 0
global nxtReady = false
global nextFetchX = 0
global sprLine = [0].repeat(LCD_W)    ## the sprites of the line, a pixel each: colour 1-3 | palette 4 | behind the background 8
global sprList = []             ## [x, oam index] of the sprites of the line, in priority order
global penX = []                ## where the stalls are: pixel x, dots
global penDots = []

global NO_STALLS = []           ## the stalls of a line that has none: shared, never written
global SPREAD = [0].repeat(256) ## a byte with its bits spread to every other one

func ppuInit()
    for b = 0, 255 do
        var s = 0
        for i = 0, 7 do
            s = s | (((b >> i) & 1) << (2 * i))
        end
        SPREAD[b + 1] = s
    end
end
ppuInit()

func setPalette(table, v)
    for i = 0, 3 do
        table[i + 1] = (v >> (2 * i)) & 3
    end
end

## ── Power on and the registers ───────────────────────────────────────────────────────────────────────────────────────────────

func clearLcd()
    lcd = [0].repeat(LCD_W * LCD_H)
end

## The registers of the palettes as a program reads them back.
func paletteRaw(table)
    return table[1] | (table[2] << 2) | (table[3] << 4) | (table[4] << 6)
end

func loadPalettes(bgp, obp0, obp1)
    setPalette(bgPal, bgp)
    setPalette(obPal0, obp0)
    setPalette(obPal1, obp1)
end

## The start of a frame: the first line, nothing yet decided on it.
func lineReset(t)
    lineT = t
    ppuLine = 0
    lyReg = 0
    phase = 0
    winLine = 0
    wyHit = false
    statLine = false
    lycFlag = false
end

## The chip as it is with the screen off, as at power-on.
func ppuPowerOn()
    vram = [0].repeat(0x2000)
    oam = [0].repeat(0xA0)
    sprLine = [0].repeat(LCD_W)
    lcdc = 0
    statEn = 0
    scy = 0
    scx = 0
    lyc = 0
    wy = 0
    wx = 0
    loadPalettes(0, 0, 0)
    lineReset(0)
    ppuOn = false
    mode = 0
    firstLine = false
    winShown = false
    vramLocked = false
    oamLocked = false
    frames = 0
    clearLcd()
end

## The chip as the boot ROM leaves it: the screen on, at the start of a line, the background palette set.
func ppuReset(t)
    ppuPowerOn()
    lcdc = 0x91
    loadPalettes(0xFC, 0xFF, 0xFF)
    turnOn(t)
    firstLine = false
end

func turnOn(t)
    ppuOn = true
    lineReset(t)
    firstLine = true
end

func turnOff()
    ppuOn = false
    mode = 0
    lyReg = 0
    vramLocked = false
    oamLocked = false
    lycFlag = false
    statLine = false
    winShown = false
    clearSprites()
    sprList = []
    clearLcd()
end

## ── The STAT signal ──────────────────────────────────────────────────────────────────────────────────────────────────────────

func statSignal(enables)
    if not ppuOn then
        return false
    end
    if (enables & 0x40) <> 0 and lycFlag then
        return true
    end
    if (enables & 0x20) <> 0 and mode == 2 then
        return true
    end
    if (enables & 0x10) <> 0 and mode == 1 then
        return true
    end
    return (enables & 0x08) <> 0 and mode == 0
end

## A request is made when the combined signal goes from low to high.
func updateStat()
    var s = statSignal(statEn)
    if s and not statLine then
        regIF = regIF | 2
    end
    statLine = s
end

## ── The events of a line ─────────────────────────────────────────────────────────────────────────────────────────────────────

## The dot of the line at which the next event happens.
func phaseDot()
    switch phase
    case 0
        return 0
    case 1
        return 4
    case 2
        return 80
    case 3
        return m3End
    else
        return LINE_DOTS
    end
end

func lineStart()
    lyReg = ppuLine
    lycFlag = false
    if ppuLine == 0 then
        winLine = 0
        wyHit = false
    end
    if ppuLine == wy then
        wyHit = true
    end
    if ppuLine >= LCD_H then
        mode = 1
        oamLocked = false
        vramLocked = false
        if ppuLine == LCD_H then
            regIF = regIF | 1
            frames += 1
        end
    elseif firstLine then
        mode = 0
        oamLocked = false
        vramLocked = false
    else
        mode = 2
        oamLocked = true
    end
    updateStat()
end

## On line 153 LY reads 0 from the 4th dot, but the comparison with LYC still sees 153: LYC = 0 matches from line 0 on, and only once.
func lycMatches()
    if ppuLine == 153 then
        return lyc == 153
    end
    return lyReg == lyc
end

func lycCheck()
    if ppuLine == 153 then
        lyReg = 0
    end
    lycFlag = lycMatches()
    updateStat()
end

func spriteHeight()
    if (lcdc & 4) <> 0 then
        return 16
    end
    return 8
end

## The sprites that lie on this line: the first ten of the sprite memory, in the order the chip draws them (the leftmost wins, then the first in memory).
func scanSprites()
    var height = spriteHeight()
    sprList = []
    var found = 0
    var line = ppuLine + 16
    for i = 1, 157, 4 do
        var row = line - oam[i]
        if row >= 0 and row < height then
            sprList.push([oam[i + 1], i >> 2])
            found += 1
            if found == 10 then
                break
            end
        end
    end
    if found > 1 then
        sprList.sort(func(a, b)
            if a[1] <> b[1] then
                return a[1] < b[1]
            end
            return a[2] < b[2]
        end)
    end
end

## Fills `sprLine` from the sprites of the line, the lowest priority first so that the others overwrite it.
func drawSprites()
    var height = spriteHeight()
    for k = #sprList, 1, -1 do
        var sx = sprList[k][1]
        var base = sprList[k][2] * 4
        var row = ppuLine - (oam[base + 1] - 16)
        var tile = oam[base + 3]
        var flags = oam[base + 4]
        if (flags & 0x40) <> 0 then
            row = height - 1 - row
        end
        if height == 16 then
            tile = (tile & 0xFE) + (row >> 3)
        end
        var addr = tile * 16 + (row & 7) * 2
        var lo = vram[addr + 1]
        var hi = vram[addr + 2]
        var mark = ((flags >> 4) & 1) << 2
        if (flags & 0x80) <> 0 then
            mark = mark | 8
        end
        for p = 0, 7 do
            var bit = p
            if (flags & 0x20) == 0 then
                bit = 7 - p
            end
            var id = ((lo >> bit) & 1) | (((hi >> bit) & 1) << 1)
            var x = sx - 8 + p
            if id <> 0 and x >= 0 and x < LCD_W then
                sprLine[x + 1] = id | mark
            end
        end
    end
end

func clearSprites()
    for k = 1, #sprList do
        var x0 = sprList[k][1] - 8
        for p = 0, 7 do
            var x = x0 + p
            if x >= 0 and x < LCD_W then
                sprLine[x + 1] = 0
            end
        end
    end
end

## Stalls of the line: a sprite costs 6 dots, and up to 5 more by where it stands in its tile; the window costs 6.
func planStalls()
    if #sprList == 0 and not winPending then
        penX = NO_STALLS
        penDots = NO_STALLS
        return
    end
    penX = []
    penDots = []
    var seen = {}
    var windowAt = -1
    if winPending then
        windowAt = winX
    end
    var placedWindow = false
    for k = 1, #sprList do
        var sx = sprList[k][1]
        if sx < 168 then
            var x = sx - 8
            if x < 0 then
                x = 0
            end
            if windowAt >= 0 and not placedWindow and windowAt <= x then
                penX.push(windowAt)
                penDots.push(6)
                placedWindow = true
            end
            var tileKey = (sx + rFine) >> 3
            var pen = 6
            if seen[tileKey] == nil then
                pen = 11 - math.min(5, (sx + rFine) & 7)
                seen[tileKey] = true
            end
            penX.push(x)
            penDots.push(pen)
        end
    end
    if windowAt >= 0 and not placedWindow then
        penX.push(windowAt)
        penDots.push(6)
    end
end

func mode3Begin()
    mode = 3
    oamLocked = true
    vramLocked = true
    rFine = scx & 7
    rX = 0
    bgBlock = 0
    winBlock = 0
    winOn = false
    winPending = false
    if (lcdc & 0x21) == 0x21 and wyHit and wx <= 166 then
        winPending = true
        winX = math.max(0, wx - 7)
        winSkip = math.max(0, 7 - wx)
    end
    sprList = []
    if (lcdc & 2) <> 0 and not firstLine then
        scanSprites()
        drawSprites()
    end
    planStalls()
    var total = 0
    for k = 1, #penDots do
        total += penDots[k]
    end
    emitBase = lineT + 80 + FIRST_PIXEL + rFine
    m3End = 80 + FIRST_PIXEL + rFine + LCD_W + total
    nxtReady = false
    fetchFirst()
    updateStat()
end

func mode3End()
    renderTo(lineT + m3End)
    mode = 0
    oamLocked = false
    vramLocked = false
    if winShown then
        winLine += 1
        winShown = false
    end
    clearSprites()
    updateStat()
end

## The next line: the events of the line before have all run.
func nextLine()
    lineT += LINE_DOTS
    ppuLine += 1
    if ppuLine == FRAME_LINES then
        ppuLine = 0
    end
    firstLine = false
    phase = 0
end

func runEvent()
    switch phase
    case 0
        lineStart()
        phase = 1
    case 1
        lycCheck()
        if ppuLine < LCD_H then
            phase = 2
        else
            phase = 4
        end
    case 2
        mode3Begin()
        phase = 3
    case 3
        mode3End()
        phase = 4
    else
        nextLine()
    end
end

## Runs the chip up to the absolute time `t`: every event that falls on or before it, then the pixels of mode 3 up to it.
func ppuAdvance(t)
    if not ppuOn then
        return
    end
    while true do
        var evT = lineT + phaseDot()
        if evT > t then
            if mode == 3 and phase == 3 then
                renderTo(t)
            end
            return
        end
        if mode == 3 and phase == 3 then
            renderTo(evT)
        end
        runEvent()
    end
end

## ── Drawing the pixels ───────────────────────────────────────────────────────────────────────────────────────────────────────

## One row of a tile as 2 bits a pixel, from the map entry at `col` and `row` of the 32 x 32 map at `mapBase` (an offset into the video RAM), the pixel row being `pixelRow`.
func tileRow(mapBase, col, row, pixelRow)
    var tile = vram[mapBase + row * 32 + col + 1]
    var addr = 0
    if (lcdc & 0x10) <> 0 then
        addr = tile * 16
    elseif tile < 128 then
        addr = 0x1000 + tile * 16
    else
        addr = 0x1000 + (tile - 256) * 16
    end
    addr += pixelRow * 2
    return SPREAD[vram[addr + 1] + 1] | (SPREAD[vram[addr + 2] + 1] << 1)
end

## Fetches the background tile `k` of the line (or the window tile, once the window runs): its row bits, the x of its first pixel and the x of its end.
func fetchBlock()
    var y = 0
    var mapBase = 0
    var col = 0
    var x0 = 0
    if winOn then
        mapBase = (lcdc & 0x40) <> 0 and 0x1C00 or 0x1800
        y = winLine
        col = winBlock & 31
        x0 = winX - winSkip + winBlock * 8
        winBlock += 1
    else
        mapBase = (lcdc & 8) <> 0 and 0x1C00 or 0x1800
        y = (ppuLine + scy) & 255
        col = ((scx >> 3) + bgBlock) & 31
        x0 = bgBlock * 8 - rFine
        bgBlock += 1
    end
    nxtRow = tileRow(mapBase, col, y >> 3, y & 7)
    nxtX0 = x0
    nxtEnd = x0 + 8
    nxtReady = true
end

## The tile fetched ahead becomes the one being drawn.
func takeNextTile()
    curRow = nxtRow
    curX0 = nxtX0
    curEnd = nxtEnd
    nxtReady = false
    nextFetchX = curEnd - FETCH_LEAD
end

## The first tile of the line goes straight to the screen; the next is fetched when the drawing gets near it.
func fetchFirst()
    fetchBlock()
    takeNextTile()
end

## The window starts at pixel `winX`: its first tile replaces whatever was being drawn.
func startWindow()
    winOn = true
    winPending = false
    winShown = true
    winBlock = 0
    fetchFirst()
end

## The pixels drawn by the time `t`, counting the stalls.
func pixelsBy(t)
    var n = t - emitBase
    for k = 1, #penX do
        var over = n - penX[k]
        if over > 0 then
            n -= math.min(penDots[k], over)
        end
    end
    if n > LCD_W then
        n = LCD_W
    end
    return n
end

func renderTo(t)
    var n = pixelsBy(t)
    if n > rX then
        emit(n)
    end
end

## The 8 pixels of a tile's row `row` (2 bits a pixel), from `at` in the picture. A row of one colour, as most of a sky or of a margin is, needs its shade once.
func paintTile(at, row, pal)
    var id = row >> 14
    if row == id * 0x5555 then
        var shade = pal[id + 1]
        lcd[at] = shade
        lcd[at + 1] = shade
        lcd[at + 2] = shade
        lcd[at + 3] = shade
        lcd[at + 4] = shade
        lcd[at + 5] = shade
        lcd[at + 6] = shade
        lcd[at + 7] = shade
    else
        lcd[at] = pal[id + 1]
        lcd[at + 1] = pal[((row >> 12) & 3) + 1]
        lcd[at + 2] = pal[((row >> 10) & 3) + 1]
        lcd[at + 3] = pal[((row >> 8) & 3) + 1]
        lcd[at + 4] = pal[((row >> 6) & 3) + 1]
        lcd[at + 5] = pal[((row >> 4) & 3) + 1]
        lcd[at + 6] = pal[((row >> 2) & 3) + 1]
        lcd[at + 7] = pal[(row & 3) + 1]
    end
end

## Draws the whole background (or window) tiles that follow the one just drawn, starting at pixel `x` with the tile already fetched (`nxt*`), for as long as a whole tile fits before
## `limit` (or the start of the window); returns the pixel it stopped at. The tiles are fetched here exactly as `emit` would fetch them, one ahead, only without going through the
## state of `cur*` and `nxt*` at every tile.
func emitTiles(x, base, limit)
    var wlim = limit
    if winPending and winX < wlim then
        wlim = winX
    end
    if x + 8 > wlim then
        return x
    end
    var mapBase = 0
    var y = 0
    var colBase = 0
    var blk = 0
    if winOn then
        mapBase = (lcdc & 0x40) <> 0 and 0x1C00 or 0x1800
        y = winLine
        blk = winBlock
    else
        mapBase = (lcdc & 8) <> 0 and 0x1C00 or 0x1800
        y = (ppuLine + scy) & 255
        colBase = scx >> 3
        blk = bgBlock
    end
    var mapRow = mapBase + (y >> 3) * 32 + 1
    var pixel = (y & 7) * 2 + 1
    var unsigned = (lcdc & 0x10) <> 0
    var pal = bgPal
    var row = nxtRow
    var drawn = row
    while x + 8 <= wlim do
        paintTile(base + x, row, pal)
        drawn = row
        var addr = vram[mapRow + ((colBase + blk) & 31)] * 16
        if not unsigned and addr < 0x800 then
            addr += 0x1000
        end
        addr += pixel
        row = SPREAD[vram[addr] + 1] | (SPREAD[vram[addr + 1] + 1] << 1)
        blk += 1
        x += 8
    end
    curRow = drawn
    curX0 = x - 8
    curEnd = x
    nextFetchX = x - FETCH_LEAD
    nxtRow = row
    nxtX0 = x
    nxtEnd = x + 8
    nxtReady = true
    if winOn then
        winBlock = blk
    else
        bgBlock = blk
    end
    return x
end

## Draws the pixels from `rX` up to `limit`, stopping where the window starts and where a tile ends.
func emit(limit)
    var base = ppuLine * LCD_W + 1
    var bgOn = (lcdc & 1) <> 0
    var noSprites = #sprList == 0
    var pal = bgPal
    var x = rX
    while x < limit do
        if winPending and x >= winX then
            startWindow()
        end
        if x >= curEnd then
            if not nxtReady then
                fetchBlock()
            end
            curRow = nxtRow
            curX0 = nxtX0
            curEnd = nxtEnd
            nxtReady = false
            nextFetchX = curEnd - FETCH_LEAD
        end
        if not nxtReady and nextFetchX < limit then
            fetchBlock()
        end
        var stop = limit
        if curEnd < stop then
            stop = curEnd
        end
        if winPending and winX > x and winX < stop then
            stop = winX
        end
        var row = curRow
        var x0 = curX0
        if not bgOn then
            row = 0
        end
        if noSprites then
            if stop - x == 8 and x == x0 then
                paintTile(base + x, row, pal)
                if bgOn and nxtReady and nxtX0 == stop then
                    stop = emitTiles(stop, base, limit)
                end
            else
                for px = x, stop - 1 do
                    lcd[base + px] = pal[((row >> (14 - ((px - x0) << 1))) & 3) + 1]
                end
            end
        else
            for px = x, stop - 1 do
                var id = (row >> (14 - ((px - x0) << 1))) & 3
                var c = pal[id + 1]
                var sp = sprLine[px + 1]
                if sp <> 0 and ((sp & 8) == 0 or id == 0) then
                    if (sp & 4) == 0 then
                        c = obPal0[(sp & 3) + 1]
                    else
                        c = obPal1[(sp & 3) + 1]
                    end
                end
                lcd[base + px] = c
            end
        end
        x = stop
    end
    rX = limit
end

## ── The registers ────────────────────────────────────────────────────────────────────────────────────────────────────────────

func statRead()
    var v = 0x80 | statEn
    if not ppuOn then
        return v
    end
    if lycFlag then
        v = v | 4
    end
    return v | mode
end

## FF40-FF4B (not FF46, the transfer into sprite memory, which the machine owns). `t` has been advanced to already.
func ppuRead(a)
    switch a
    case 0xFF40
        return lcdc
    case 0xFF41
        return statRead()
    case 0xFF42
        return scy
    case 0xFF43
        return scx
    case 0xFF44
        return lyReg
    case 0xFF45
        return lyc
    case 0xFF47
        return paletteRaw(bgPal)
    case 0xFF48
        return paletteRaw(obPal0)
    case 0xFF49
        return paletteRaw(obPal1)
    case 0xFF4A
        return wy
    case 0xFF4B
        return wx
    else
        return 0xFF
    end
end

## `t` is the time of the write, the chip having been run up to it.
func ppuWrite(a, v, t)
    switch a
    case 0xFF40
        var was = (lcdc & 0x80) <> 0
        lcdc = v
        if was and (v & 0x80) == 0 then
            turnOff()
        elseif not was and (v & 0x80) <> 0 then
            turnOn(t)
        end
    case 0xFF41
        if ppuOn then
            ## The chip of the DMG raises the request for an instant as if every source was enabled: a write while it is in mode 0 or 1, or on a line that matches, asks for one (mode 2 does not).
            var spurious = statSignal(0x58)
            if spurious and not statLine then
                regIF = regIF | 2
            end
        end
        statEn = v & 0x78
        updateStat()
    case 0xFF42
        scy = v
    case 0xFF43
        scx = v
    case 0xFF45
        lyc = v
        if ppuOn and phase >= 2 then
            lycFlag = lycMatches()
            updateStat()
        end
    case 0xFF47
        setPalette(bgPal, v)
    case 0xFF48
        setPalette(obPal0, v)
    case 0xFF49
        setPalette(obPal1, v)
    case 0xFF4A
        wy = v
        if ppuOn and ppuLine == wy then
            wyHit = true
        end
    case 0xFF4B
        wx = v
    end
end

## ── The state, for a snapshot ────────────────────────────────────────────────────────────────────────────────────────────────

## Whether the chip is between two lines' drawing: in mode 3 it holds a half-drawn line that a snapshot does not keep.
func ppuSteady()
    return not ppuOn or mode <> 3
end

## The chip as it is, when it is steady: the registers, both memories and where it is in the frame. The picture drawn so far is not part of it.
func ppuState()
    return {lcdc: lcdc, stat: statEn, scy: scy, scx: scx, lyc: lyc, wy: wy, wx: wx, bgp: paletteRaw(bgPal), obp0: paletteRaw(obPal0), obp1: paletteRaw(obPal1), vram: vram.copy(), oam: oam.copy(),
        on: ppuOn, lineT: lineT, line: ppuLine, ly: lyReg, phase: phase, mode: mode, first: firstLine, lycFlag: lycFlag, statLine: statLine, winLine: winLine, wyHit: wyHit,
        frames: frames}
end

## Whether the line, the next event and the mode agree, as the chip leaves them between two events: the sprite scan and the drawing of a line exist only on the visible
## lines, the vertical blank is mode 1 from the start of its first line on, and an event of mode 3 is not pending (the chip is steady).
func ppuPhaseValid(s)
    if not s.on then
        return true
    end
    var line = s.line
    var phase = s.phase
    var mode = s.mode
    if line >= LCD_H then
        return (phase == 0 and mode <= 1) or ((phase == 1 or phase == 4) and mode == 1)
    end
    if phase == 0 then
        return mode <= 1
    end
    if phase == 1 or phase == 2 then
        return mode == 2 or (mode == 0 and s.first)
    end
    return phase == 4 and mode == 0
end

func ppuStateValid(s)
    return isShaped(s, ["on", "first", "lycFlag", "statLine", "wyHit"], {lcdc: [0, 255], stat: [0, 0x78], scy: [0, 255], scx: [0, 255], lyc: [0, 255], wy: [0, 255], wx: [0, 255], bgp: [0, 255],
        obp0: [0, 255], obp1: [0, 255], line: [0, FRAME_LINES - 1], ly: [0, FRAME_LINES - 1], phase: [0, 4], mode: [0, 2], winLine: [0, LCD_H], frames: [0, 1 << 40], lineT: [0, 1 << 60]}, {})
        and isBytes(s.vram, 0x2000) and isBytes(s.oam, 0xA0) and ppuPhaseValid(s)
end

## Puts the chip back as `ppuState` gave it (valid: `ppuStateValid`). The sprites of the line, the window of it and the locks are those of a chip that is not in mode 3.
func ppuRestore(s)
    vram = s.vram.copy()
    oam = s.oam.copy()
    lcdc = s.lcdc
    statEn = s.stat
    scy = s.scy
    scx = s.scx
    lyc = s.lyc
    wy = s.wy
    wx = s.wx
    loadPalettes(s.bgp, s.obp0, s.obp1)
    ppuOn = s.on
    lineT = s.lineT
    ppuLine = s.line
    lyReg = s.ly
    phase = s.phase
    mode = s.mode
    firstLine = s.first
    lycFlag = s.lycFlag
    statLine = s.statLine
    winLine = s.winLine
    wyHit = s.wyHit
    frames = s.frames
    winShown = false
    vramLocked = false
    oamLocked = ppuOn and mode == 2
    sprLine = [0].repeat(LCD_W)
    sprList = []
end
