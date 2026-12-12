## The Oric's video chip, the ULA, which reads the screen memory and makes a picture of 240 x 224 pixels: 40 cells of 6 pixels on each of 224
## lines. A cell is a byte of the screen memory, and its bits 6 and 5 say what it is.
##  - A byte whose bits 6 and 5 are both 0 is a SERIAL ATTRIBUTE: it is not drawn as a character but changes how the cells to its right on the
##    same line are drawn, and is itself a cell of 6 pixels of the paper colour. Bits 4 and 3 say which: 00 the ink colour (bits 2-0), 01 the
##    text attributes (bit 0 the alternate character set, bit 1 double height, bit 2 flashing), 10 the paper colour, 11 the video mode (bit 2 hires,
##    bit 1 the 50 Hz frame; bit 0 unused).
##  - Any other byte is a cell. In text mode its bits 6-0 choose a character of the set in RAM (8 lines of 6 bits, the left pixel the bit 5); in
##    hires mode its bits 5-0 ARE the pixels of the line. Bit 7 of a cell, an attribute included, inverts it: ink and paper both become their complement.
## Every line starts with white ink on black paper, the standard set and no flashing; the VIDEO MODE alone is kept from one line to the next
## (and from one frame to the next), since it says where the next cells come from.
##
## The memory: text mode reads 40 x 28 bytes from BB80, hires the first 200 lines from A000 (40 bytes a line) and the last 24 from BB80's rows
## 25-27 (BF68), always text. The standard character set is at B400 in text mode and at 9800 in hires, the alternate one 1 KB above it.
##
## What is drawn is not done here: `ulaRender` calls a function with the runs of a colour (x, y, width, height, colour 0-7) that a host draws. Only
## the lines that changed are rendered, which is what writes to the video memory (ulaWrite, which bus.ol calls) and the flashing say.

import "bus.ol"

const SCREEN_W = 240
const SCREEN_H = 224
const CELLS = 40
const CELL_W = 6
const SCREEN_H_HIRES = 200      ## the lines that can be hires; the last 24 are always text

## Where the video reads (see the head of this file).
const TEXT_SCREEN = 0xBB80
const HIRES_SCREEN = 0xA000
const CHARSET_STD = 0xB400
const CHARSET_HIRES = 0x9800

global vidFrames = 0
global vidDirty = [true].repeat(SCREEN_H)       ## line y + 1 must be drawn again
global vidModeOut = [2].repeat(SCREEN_H)        ## the mode in force after line y + 1
global vidFlash = [false].repeat(SCREEN_H)      ## line y + 1 has flashing text
global vidFlashPhase = 0

## For each value of the 6 pixels of a cell, the runs of ink: x1, w1, x2, w2... (0-based, from the left).
const RUNS = []
for v = 0, 63 do
    var runs = []
    var x = 0
    while x < 6 do
        if ((v >> (5 - x)) & 1) == 1 then
            var w = 1
            while x + w < 6 and ((v >> (5 - x - w)) & 1) == 1 do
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

func markAll()
    for i = 1, SCREEN_H do
        vidDirty[i] = true
    end
end

## Every line is drawn again from nothing: none is taken to be as it was, and what the lines before it left in force (the mode, the flashing) is forgotten.
func ulaRedrawAll()
    markAll()
    for i = 1, SCREEN_H do
        vidModeOut[i] = 2
        vidFlash[i] = false
    end
end

func ulaReset()
    vidFrames = 0
    vidFlashPhase = 0
    ulaRedrawAll()
end

## A write at `a`, in the RAM the video reads (bus.ol): the lines that show that byte are drawn again. A byte of a character set (or of the
## hires set under the screens) changes lines everywhere; a byte of the screens changes its own line in hires and its own 8 in text.
func ulaWrite(a)
    if a < HIRES_SCREEN or (a >= CHARSET_STD and a < TEXT_SCREEN) then
        markAll()
        return
    end
    if a < HIRES_SCREEN + SCREEN_H_HIRES * 40 then
        vidDirty[(a - HIRES_SCREEN) // 40 + 1] = true
    end
    if a >= TEXT_SCREEN then
        var row = (a - TEXT_SCREEN) // 40
        if row < 28 then
            var y = row * 8
            for k = 1, 8 do
                vidDirty[y + k] = true
            end
        end
    end
end

## One frame has gone by (20 ms): the flashing text shows for 16 frames and hides for 16.
func ulaFrame()
    vidFrames += 1
    var phase = vidFrames & 0x10
    if phase <> vidFlashPhase then
        vidFlashPhase = phase
        for i = 1, SCREEN_H do
            if vidFlash[i] then
                vidDirty[i] = true
            end
        end
    end
end

## Where line y reads its cells and its characters from, in the video mode `mode`: whether it is hires, the address of its first cell and the character set.
func lineSource(y, mode)
    var hires = y < SCREEN_H_HIRES and (mode & 4) <> 0
    var rptr = TEXT_SCREEN + (y >> 3) * 40
    if hires then
        rptr = HIRES_SCREEN + y * 40
    end
    var chBase = CHARSET_STD
    if (mode & 4) <> 0 then
        chBase = CHARSET_HIRES
    end
    return hires, rptr, chBase
end

## Draws line y (0-223) with the video mode `mode` it starts in; `paint(x, y, w, h, colour)` draws a rectangle. Returns the mode it ends in.
func renderLine(y, mode, paint)
    var fg = 7
    var bg = 0
    var alt = 0
    var blinkMask = 0x3F
    var chline = y & 7
    var hires, rptr, chBase = lineSource(y, mode)
    var shown = (vidFrames & 0x10) <> 0         ## the flashing text is in its visible half
    var maskNow = shown and 0x3F or blinkMask
    var flashes = false
    var bgRuns = []
    var fgRuns = []
    for b = 0, CELLS - 1 do
        var c = mem[rptr + b + 1]
        var x = b * CELL_W
        var inv = (c & 0x80) <> 0
        var data = 0
        if (c & 0x60) == 0 then
            var v = c & 7
            switch c & 0x18
            case 0x00
                fg = v
            case 0x08
                alt = v & 1
                blinkMask = 0x3F
                if (v & 4) <> 0 then
                    blinkMask = 0
                    flashes = true
                end
                chline = y & 7
                if (v & 2) <> 0 then
                    chline = (y >> 1) & 7
                end
            case 0x10
                bg = v
            else
                mode = v
                hires, rptr, chBase = lineSource(y, mode)
            end
            maskNow = shown and 0x3F or blinkMask
        elseif hires then
            data = c & maskNow
        else
            data = mem[chBase + (alt == 1 and 1024 or 0) + (c & 0x7F) * 8 + chline + 1] & maskNow
        end
        var ink = fg
        var paper = bg
        if inv then
            ink = fg ~ 7
            paper = bg ~ 7
        end
        bgRuns.push(x)
        bgRuns.push(paper)
        if data <> 0 then
            var runs = RUNS[data + 1]
            var i = 1
            while i <= #runs do
                fgRuns.push(x + runs[i])
                fgRuns.push(runs[i + 1])
                fgRuns.push(ink)
                i += 2
            end
        end
    end
    ## The paper first, merged into runs of one colour, then the ink over it.
    var runStart = 0
    var runColour = bgRuns[2]
    var i = 3
    while i <= #bgRuns do
        if bgRuns[i + 1] <> runColour then
            paint(runStart, y, bgRuns[i] - runStart, 1, runColour)
            runStart = bgRuns[i]
            runColour = bgRuns[i + 1]
        end
        i += 2
    end
    paint(runStart, y, SCREEN_W - runStart, 1, runColour)
    i = 1
    while i <= #fgRuns do
        paint(fgRuns[i], y, fgRuns[i + 1], 1, fgRuns[i + 2])
        i += 3
    end
    vidFlash[y + 1] = flashes
    return mode
end

## Whether any line needs drawing.
func ulaDirty()
    return vidDirty.has(true)
end

## Draws the lines that need it, in order, and returns how many it drew. A line that ends in another video mode than it did makes every line
## after it need drawing again, since where they read from depends on it; and a frame that ends in another mode than it started in makes the
## next one start from there, so every line is drawn again.
func ulaRender(paint)
    var startMode = vidModeOut[SCREEN_H]
    var mode = startMode
    var drawn = 0
    for y = 0, SCREEN_H - 1 do
        if vidDirty[y + 1] then
            vidDirty[y + 1] = false
            var out = renderLine(y, mode, paint)
            drawn += 1
            if out <> vidModeOut[y + 1] then
                vidModeOut[y + 1] = out
                for k = y + 2, SCREEN_H do
                    vidDirty[k] = true
                end
            end
            mode = out
        else
            mode = vidModeOut[y + 1]
        end
    end
    if mode <> startMode then
        markAll()
    end
    return drawn
end

## The 27 rows of the text screen as strings of 40 characters: an attribute, or a code that is not ASCII, is a blank.
func screenRows()
    var rows = []
    for r = 0, 26 do
        var row = ""
        for c = 0, 39 do
            var ch = mem[TEXT_SCREEN + r * 40 + c + 1] & 0x7F
            row += (ch >= 32 and ch < 127) and string.fromCode(ch) or " "
        end
        rows.push(row)
    end
    return rows
end

## Whether `text` is on the text screen.
func onScreen(text)
    for row in screenRows() do
        if row.find(text) <> nil then
            return true
        end
    end
    return false
end
