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
import "../lib/bitruns.ol"
import "../lib/textscreen.ol"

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

const MODE_TEXT = 2             ## the video mode at power-on

global vidFrames = 0
global vidDirty = [true].repeat(SCREEN_H)       ## line y + 1 must be drawn again
global vidModeOut = [MODE_TEXT].repeat(SCREEN_H)        ## the mode in force after line y + 1
global vidFlash = [false].repeat(SCREEN_H)      ## line y + 1 has flashing text
global vidUses = [0].repeat(SCREEN_H)           ## what line y + 1 was made from when it was last drawn, bits of USES_
global vidSetsWritten = 0                       ## the character sets written since the last picture, the same bits

const USES_STD = 1              ## the characters at CHARSET_STD
const USES_HIRES_SET = 2        ## the characters at CHARSET_HIRES
const USES_TEXT = USES_STD | USES_HIRES_SET
const USES_BITMAP = 4

## For each value of the 6 pixels of a cell, the runs of ink: x1, w1, x2, w2... (0-based, from the left).
const RUNS = bitRuns(6)

func markAll()
    for i = 1, SCREEN_H do
        vidDirty[i] = true
    end
end

## Every line is drawn again from nothing: none is taken to be as it was, and what the lines before it left in force (the flashing, the mode, which is now `mode`) is forgotten.
func ulaRedrawAll(mode)
    markAll()
    for i = 1, SCREEN_H do
        vidModeOut[i] = mode
        vidFlash[i] = false
    end
end

## The video mode that the next picture starts in. It is a part of the machine: a game may set it once and never again (1337).
func ulaMode()
    return vidModeOut[SCREEN_H]
end

## The picture from nothing, `frames` images after power-on.
func ulaResume(frames, mode)
    vidFrames = frames
    ulaRedrawAll(mode)
end

func ulaReset()
    ulaResume(0, MODE_TEXT)
end

## A write at `a`, in the RAM the video reads (bus.ol): the lines that show that byte are drawn again. The places overlap (the standard set and the text
## screen are in the hires bitmap), so what a line was made from says whether the byte is in it. The lines of a character set are looked for once a picture (`markSets`).
func ulaWrite(a)
    if a < HIRES_SCREEN then
        vidSetsWritten = vidSetsWritten | USES_HIRES_SET
        return
    end
    if a >= CHARSET_STD and a < TEXT_SCREEN then
        vidSetsWritten = vidSetsWritten | USES_STD
    end
    if a < HIRES_SCREEN + SCREEN_H_HIRES * 40 then
        var line = (a - HIRES_SCREEN) // 40 + 1
        if (vidUses[line] & USES_BITMAP) <> 0 then
            vidDirty[line] = true
        end
    end
    if a >= TEXT_SCREEN then
        var row = (a - TEXT_SCREEN) // 40
        if row < 28 then
            var y = row * 8
            for k = 1, 8 do
                if (vidUses[y + k] & USES_TEXT) <> 0 then
                    vidDirty[y + k] = true
                end
            end
        end
    end
end

func markSets()
    if vidSetsWritten == 0 then
        return
    end
    for i = 1, SCREEN_H do
        if (vidUses[i] & vidSetsWritten) <> 0 then
            vidDirty[i] = true
        end
    end
    vidSetsWritten = 0
end

## One frame has gone by (20 ms): the flashing text shows for 16 frames and hides for 16.
func ulaFrame()
    vidFrames += 1
    if (vidFrames & 0xF) == 0 then
        for i = 1, SCREEN_H do
            if vidFlash[i] then
                vidDirty[i] = true
            end
        end
    end
end

## Where line y reads its cells and its characters from, in the video mode `mode`: whether it is hires, the address of its first cell, the character set and which
## of USES_ that is.
func lineSource(y, mode)
    var hires = y < SCREEN_H_HIRES and (mode & 4) <> 0
    var rptr = TEXT_SCREEN + (y >> 3) * 40
    var uses = USES_STD
    var chBase = CHARSET_STD
    if (mode & 4) <> 0 then
        uses = USES_HIRES_SET
        chBase = CHARSET_HIRES
    end
    if hires then
        uses = USES_BITMAP
        rptr = HIRES_SCREEN + y * 40
    end
    return hires, rptr, chBase, uses
end

## Draws line y (0-223) with the video mode `mode` it starts in; `paint(x, y, w, h, colour)` draws a rectangle. Returns the mode it ends in.
func renderLine(y, mode, paint)
    var fg = 7
    var bg = 0
    var alt = 0
    var chline = y & 7
    var hires, rptr, chBase, uses = lineSource(y, mode)
    var usesAll = uses
    var shown = (vidFrames & 0x10) <> 0         ## the flashing text is in its visible half
    var mask = 0x3F
    var flashes = false
    var runStart = 0
    var runColour = 0
    var fgRuns = []
    var ram = mem
    for b = 0, CELLS - 1 do
        var c = ram[rptr + b + 1]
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
                mask = 0x3F
                if (v & 4) <> 0 then
                    flashes = true
                    if not shown then
                        mask = 0
                    end
                end
                chline = y & 7
                if (v & 2) <> 0 then
                    chline = (y >> 1) & 7
                end
            case 0x10
                bg = v
            else
                mode = v
                hires, rptr, chBase, uses = lineSource(y, mode)
                usesAll = usesAll | uses
            end
        elseif hires then
            data = c & mask
        else
            data = ram[chBase + (if alt == 1 then 1024 else 0) + (c & 0x7F) * 8 + chline + 1] & mask
        end
        var ink = fg
        var paper = bg
        if inv then
            ink = fg ~ 7
            paper = bg ~ 7
        end
        if paper <> runColour then
            if x > runStart then
                paint(runStart, y, x - runStart, 1, runColour)
            end
            runStart = x
            runColour = paper
        end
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
    paint(runStart, y, SCREEN_W - runStart, 1, runColour)
    var i = 1
    while i <= #fgRuns do
        paint(fgRuns[i], y, fgRuns[i + 1], 1, fgRuns[i + 2])
        i += 3
    end
    vidFlash[y + 1] = flashes
    vidUses[y + 1] = usesAll
    return mode
end

## Whether any line needs drawing.
func ulaDirty()
    markSets()
    return vidDirty.has(true)
end

## Draws the lines that need it, in order, and returns how many it drew. A line that ends in another video mode than it did makes every line
## after it need drawing again, since where they read from depends on it; and a frame that ends in another mode than it started in makes the
## next one start from there, so every line is drawn again.
func ulaRender(paint)
    markSets()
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

## The 27 rows of the text screen as strings of 40 characters.
func screenRows()
    return asciiRows(mem, TEXT_SCREEN + 1, 27, 40, 0x7F)
end
