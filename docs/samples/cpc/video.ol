## The picture of the CPC, 768 by 272: what a television shows of the frame, 48 characters of the video chip across (a character is 2 bytes and a byte 8 of these pixels, whatever the mode) and 272
## lines, with the border around the screen the program made.
##
## Each line is taken as it goes by (raster.ol): its bytes, where the chip reads them, its mode, its colours. So a program that changes them on the way down has them where it put them, to a line:
## the colours of a line are those it has a third of the way through, which leaves an interrupt the time to set them.
##
## A line is an array of codes: the byte of the memory, or BORDER_CODE. The engine makes the pixels (`image.setPixels`), each line with its colours.

import "machine.ol"

const PIC_CHARS = 48
const PIC_W = 768
const PIC_H = 272
const CODES = 2 * PIC_CHARS     ## the codes of a line
const TOP = 34                  ## the first line that is seen, from the start of the vertical pulse
const LEFT = 14                 ## the first character that is seen, from the start of the pulse of the line
const LATCH_T = 20 * T_CHAR     ## when the colours of a line are taken
const BORDER_CODE = 256
global BORDER_LINE = [BORDER_CODE].repeat(CODES)

## The levels of red, green and blue of each colour, 0, 1 or 2, by the number the gate array gives it. There are 27: five come twice.
const LEVELS = ["111", "111", "021", "221", "001", "201", "011", "211", "201", "221", "220", "222", "200", "202", "210", "212",
                "001", "021", "020", "022", "000", "002", "010", "012", "101", "121", "120", "122", "100", "102", "110", "112"]
global COLOURS = LEVELS.map(func(s) return Color("012".find(s.char(1)) / 2 - 0.5, "012".find(s.char(2)) / 2 - 0.5, "012".find(s.char(3)) / 2 - 0.5) end)

## The pen of each of the 8 pixels of a byte, for each mode: the bits of the byte that make the pen, the lowest first.
const PEN_BITS = [[[7, 3, 5, 1], [6, 2, 4, 0]], [[7, 3], [6, 2], [5, 1], [4, 0]], [[7], [6], [5], [4], [3], [2], [1], [0]], [[7, 3], [6, 2]]]
global PEN_RUNS = PEN_BITS.map(func(pixels)
    var runs = []
    for v = 0, 255 do
        var run = []
        for bits in pixels do
            var p = 0
            for i, b in bits do
                p = p | (((v >> b) & 1) << (i - 1))
            end
            run = run.concat([p].repeat(8 // #pixels))
        end
        runs.push(run)
    end
    return runs
end)

## What each code shows, for each mode: the numbers of its 8 colours in the list of the line (`lineColours`), the pens first and the border last.
global CODE_RUNS = PEN_RUNS.map(func(runs)
    var shown = {[BORDER_CODE]: [PENS].repeat(8)}
    for v, run in runs do
        shown[v - 1] = run.map(func(p) return p + 1 end)
    end
    return shown
end)

global picture = [BORDER_CODE].repeat(CODES * PIC_H)       ## the codes of the picture that is being made
global lineModes = [1].repeat(PIC_H)                       ## for each of its lines, its mode
global lineColours = [COLOURS].repeat(PIC_H)               ## and the Colors of its pens and of its border
global shownPicture = picture.copy()                       ## the last one that was finished
global shownModes = lineModes.copy()
global shownColours = lineColours.copy()
global pictureReady = false     ## it has not been drawn yet
global lineTaken = false        ## the line that is going by is in the picture already
global lineMode = 1
global penColours = nil         ## the Colors of the pens as they are, nil once one has changed

## Where the characters of a line go, worked out again once a register has been written (`lineShape`): how many are cut off on the left, how many are seen, and the place of the first.
global lineMade = nil
global lineSkip = 0
global lineChars = 0
global lineAt = 0

## Puts the line that is going by in the picture, with the colours of now.
func takeLine()
    lineTaken = true
    var y = lineY - TOP
    if y < 0 or y >= PIC_H then
        return
    end
    var at = y * CODES + 1
    picture.overwrite(at, BORDER_LINE)
    if penColours == nil then
        penColours = pens.map(func(c) return COLOURS[c + 1] end)
    end
    lineModes[y + 1] = lineMode
    lineColours[y + 1] = penColours
    if not displayOn or (crtc[9] & 0x30) == 0x30 then
        return
    end
    if lineMade <> lineShape then
        lineMade = lineShape
        var left = crtc[1] + 1 - crtc[3] - LEFT
        lineSkip = math.max(0, -left)
        lineChars = math.min(crtc[2], PIC_CHARS - left) - lineSkip
        lineAt = 2 * (left + lineSkip)
    end
    var chars = lineChars
    at += lineAt
    var address = rowAddress + lineSkip
    ## the chip counts 1024 characters in a block of 2 KB, and goes on in the next bank after the last
    while chars > 0 do
        var column = address & 0x3FF
        var n = math.min(chars, 0x400 - column)
        var bytes, from = bankAt((address >> 12) & 3)
        picture.overwrite(at, bytes, from + ((rowLine & 7) << 11) + 2 * column, 2 * n)
        at += 2 * n
        address += n
        chars -= n
    end
end

func beforeColour()
    if not lineTaken and totalCycles - lineT >= LATCH_T then
        takeLine()
    end
    penColours = nil
end

func beginLine()
    lineTaken = false
    lineMode = modeAsked
end

func endLine()
    if not lineTaken then
        takeLine()
    end
end

func endPicture()
    if lineY >= TOP + PIC_H then
        ## all its lines were made: the two change places, which saves the copy
        var last = shownPicture
        shownPicture = picture
        picture = last
        last = shownModes
        shownModes = lineModes
        lineModes = last
        last = shownColours
        shownColours = lineColours
        lineColours = last
    else
        shownPicture.overwrite(1, picture)
        shownModes.overwrite(1, lineModes)
        shownColours.overwrite(1, lineColours)
    end
    pictureReady = true
end

func videoReset()
    onLineEnd = endLine
    onLine = beginLine
    onFrame = endPicture
    onColour = beforeColour
    lineTaken = false
    penColours = nil
end

## The machine was put back as it was (machineRestore): the picture goes on from the next line.
func videoResume()
    lineTaken = true
    penColours = nil
end

## The last picture, for `image.setPixels`: `paint(codes, runs, row, colours)` is given the lines of the same mode that follow one another, from `row` on.
func eachBand(paint)
    pictureReady = false
    var from = 1
    for y = 2, PIC_H + 1 do
        if y > PIC_H or shownModes[y] <> shownModes[from] then
            var lines = y - from
            var whole = lines == PIC_H          ## a picture of one mode, which most are, goes as it is, without a copy
            paint(if whole then shownPicture else blockOf(shownPicture, (from - 1) * CODES + 1, lines * CODES), CODE_RUNS[shownModes[from] + 1], from - 1,
                if whole then shownColours else blockOf(shownColours, from, lines))
            from = y
        end
    end
end
