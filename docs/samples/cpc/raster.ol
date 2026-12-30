## What makes the picture of the CPC move: the video chip (a 6845, here its type 0) that counts the characters, the lines and the rows, and the part of the gate array that counts its
## lines to interrupt the processor. The picture itself is made in video.ol, from what is said here of each line.
##
## A line lasts R0 + 1 microseconds (64), and the gate array sees its end-of-line pulse after the character R2 + the width of the pulse. It asks for an interrupt every 52 of them, so six
## times a frame of 312 lines, and starts to count again two lines into the vertical pulse, which is what ties the six to the picture.
##
## Nothing runs with the processor: `rasterSync` takes the counters up to the clock whenever something looks at them or changes them (the machine calls it at each access to a port that does), and
## `rasterWait` says how long the processor can run alone. The counters move a line at a time: a program that changes the length of a line inside it is not followed.

const T_CHAR = 4                ## T-states in a microsecond, the time of a character of the video chip
const LINES_INT = 52
const VSYNC_WAIT = 2            ## the lines into the vertical pulse at which the count starts again
const FRAME_LINES = 312

## What each register keeps of the byte it is given.
const CRTC_BITS = [0xFF, 0xFF, 0xFF, 0xFF, 0x7F, 0x1F, 0x7F, 0x7F, 0xF3, 0x1F, 0x7F, 0x1F, 0x3F, 0xFF, 0x3F, 0xFF, 0x3F, 0xFF]

global crtc = [0].repeat(18)    ## R0 to R17
global crtcReg = 0              ## the one that is selected
global lineT = 0                ## the clock at the start of the line
global lineEndSeen = false      ## the pulse of this line is over: it has been counted
global charRow = 0              ## the row of characters, and the line in it
global rowLine = 0
global adjustLine = 0           ## the line of those R5 adds under the rows, or 0
global lastLine = false         ## the line that goes by is the last of the rows: the chip has seen it as the line began, and R4 and R9 change nothing to it any more
global rowAddress = 0           ## what the first character of the row is read from
global vsyncLeft = 0            ## how many lines the vertical pulse still lasts
global intLines = 0             ## the gate array's count
global vsyncWait = 0
global frameCount = 0           ## the vertical pulses so far
global onLineEnd = nil          ## function(): the line that goes by ends, the counters are still its own
global onFrame = nil            ## function(): the vertical pulse begins, the picture is over
global onLine = nil             ## function(): a line begins; the counters are its own

global lineLength = 0           ## in T-states, from R0
global lineY = 0                ## how many lines have gone by since the vertical pulse began
global displayOn = true         ## the lines of the screen go by, and not those of the border under it
global pulseEnd = 0             ## when the pulse of a line ends, from its start; 0 when the registers make none
global rasterDue = 0            ## when the next thing happens: the end of the pulse of this line, or the next line

func rasterReset()
    irqLine = false
    crtc = [63, 40, 46, 0x8E, 38, 0, 25, 30, 0, 7, 0, 0, 0x30, 0, 0, 0, 0, 0]
    crtcReg = 0
    lineT = 0
    lineEndSeen = false
    charRow = 0
    rowLine = 0
    adjustLine = 0
    lastLine = false
    rowAddress = 0x3000
    vsyncLeft = 0
    intLines = 0
    vsyncWait = 0
    frameCount = 0
    lineY = 0
    displayOn = true
    lineTimes()
end

global lineShape = 0            ## counts the writes to the registers: what is worked out from them is good while it stays the same (video.ol)

## What the registers say of the time of a line. A pulse that would go past the line is taken to end with it.
func lineTimes()
    lineShape += 1
    lineLength = (crtc[1] + 1) * T_CHAR
    pulseEnd = 0
    if (crtc[4] & 15) > 0 and crtc[3] <= crtc[1] then
        pulseEnd = math.min(crtc[3] + (crtc[4] & 15), crtc[1] + 1) * T_CHAR
    end
    nextDue()
end

func nextDue()
    rasterDue = lineT + (if not lineEndSeen and pulseEnd > 0 then pulseEnd else lineLength)
end

func crtcWrite(v)
    if crtcReg < 18 then
        var old = crtc[crtcReg + 1]
        crtc[crtcReg + 1] = v & CRTC_BITS[crtcReg + 1]
        lineTimes()
        ## the row of the pulse can be set to the one that is going by: it begins there and then, which is how a picture is made of several screens
        if crtcReg == 7 and crtc[8] == charRow and old <> charRow and vsyncLeft == 0 then
            startPulse()
        end
    end
end

func crtcRead()
    if crtcReg >= 12 and crtcReg < 18 then
        return crtc[crtcReg + 1]
    end
    return 0
end

## The processor has taken the interrupt: the next one is at least 32 lines away.
func interruptTaken()
    irqLine = false
    intLines = intLines & 31
end

func interruptReset()
    irqLine = false
    intLines = 0
end

func countLine()
    intLines += 1
    if vsyncWait > 0 then
        vsyncWait -= 1
        if vsyncWait == 0 then
            if intLines >= 32 then
                irqLine = true
            end
            intLines = 0
        end
    end
    if intLines == LINES_INT then
        intLines = 0
        irqLine = true
    end
end

func startFrame()
    displayOn = true
    charRow = 0
    rowLine = 0
    adjustLine = 0
    rowAddress = (crtc[13] << 8) | crtc[14]
end

## The vertical pulse begins.
func startPulse()
    vsyncLeft = (((crtc[4] >> 4) - 1) & 15) + 1         ## a width of 0 is 16 lines
    vsyncWait = VSYNC_WAIT
    frameCount += 1
    onFrame?()
    lineY = 0
end

func startLine()
    onLineEnd?()
    if adjustLine > 0 then
        if adjustLine >= crtc[6] then
            startFrame()
        else
            adjustLine += 1
            rowLine += 1
        end
    elseif lastLine and crtc[6] == 0 then
        startFrame()
    elseif rowLine <> crtc[10] and not lastLine then
        rowLine = (rowLine + 1) & 31
    else
        if lastLine then
            adjustLine = 1
        end
        charRow = (charRow + 1) & 0x7F
        rowLine = 0
        rowAddress += crtc[2]
    end
    lastLine = adjustLine == 0 and charRow == crtc[5] and rowLine == crtc[10]
    lineY += 1
    if vsyncLeft > 0 then
        vsyncLeft -= 1
    elseif charRow == crtc[8] and rowLine == 0 then
        startPulse()
    end
    if charRow == crtc[7] then
        displayOn = false
    end
    onLine?()
end

func rasterSync(now)
    while rasterDue <= now do
        if not lineEndSeen and pulseEnd > 0 then
            lineEndSeen = true
            rasterDue = lineT + lineLength
            countLine()
        else
            lineT += lineLength
            lineEndSeen = false
            rasterDue = lineT + (if pulseEnd > 0 then pulseEnd else lineLength)
            startLine()
        end
    end
end

## How many lines begin before the first at which the vertical pulse may, that one counted.
func linesToPulse()
    if adjustLine > 0 or lastLine then
        return 1
    end
    var rows = if charRow < crtc[8] and crtc[8] <= crtc[5] then crtc[8] - charRow else crtc[5] - charRow + 1
    var toPulse = math.max(1, rows * (crtc[10] + 1) - rowLine)
    if rowLine > crtc[10] then
        toPulse = math.min(toPulse, 32 - rowLine)       ## R9 has been set under the line that goes by: the count goes round, and the same row begins again
    end
    return toPulse
end

## The T-states from `now` to the first line that may ask for an interrupt, once `rasterSync(now)` has been done: at least 1. A line at which the vertical pulse may begin is such a line, since
## the count then depends on it.
func rasterWait(now)
    var lines = LINES_INT - intLines
    if vsyncWait > 0 then
        lines = math.min(lines, vsyncWait)
    else
        lines = math.min(lines, linesToPulse() + 1)
    end
    var first = lineT + pulseEnd
    if lineEndSeen or pulseEnd == 0 then
        first += lineLength
    end
    return math.max(1, first + (lines - 1) * lineLength - now)
end

func rasterState()
    return {crtc: crtc.copy(), reg: crtcReg, lineT: lineT, seen: lineEndSeen, row: charRow, line: rowLine, adjust: adjustLine, address: rowAddress, vsync: vsyncLeft, count: intLines, wait: vsyncWait, frames: frameCount, y: lineY, shown: displayOn, last: lastLine}
end

func rasterStateValid(s)
    return isShaped(s, ["seen", "shown", "last"], {reg: [0, 31], lineT: [0, 1 << 60], row: [0, 127], line: [0, 31], adjust: [0, 31], address: [0, 1 << 20], vsync: [0, 16], count: [0, LINES_INT - 1],
        wait: [0, VSYNC_WAIT], frames: [0, 1 << 40], y: [0, 1 << 40]}, {}) and isBytes(s.crtc, 18)
end

func rasterRestore(s)
    crtc = s.crtc.copy()
    crtcReg = s.reg
    lineT = s.lineT
    lineEndSeen = s.seen
    charRow = s.row
    rowLine = s.line
    adjustLine = s.adjust
    rowAddress = s.address
    vsyncLeft = s.vsync
    intLines = s.count
    vsyncWait = s.wait
    frameCount = s.frames
    lineY = s.y
    displayOn = s.shown
    lastLine = s.last
    lineTimes()
end
