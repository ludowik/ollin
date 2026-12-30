## What the tests of the CPC share: the machine with its ROMs, and the text it writes.
import "session.ol"
import "../lib/textscreen.ol"
import "../lib/emu_testlib.ol"

const TXT_OUTPUT = 0xBB5A       ## where a program calls the system to write the character of A

global rom = file.read("roms/cpc6128.rom")
loadRoms(rom)

## Images of the host.
func frames(n)
    for i = 1, n do
        runSession(FRAME_T)
    end
end

const CHARS_AT = 0x3800         ## the character set in the system's ROM, 8 bytes each
global glyphs = nil

## The rows of text of the screen, in the character set of the system: a cell whose pixels are those of no character is a "?". A pixel is one that is not of the pen 0.
func screenRows()
    if glyphs == nil then
        glyphs = {}
        for c = 126, 32, -1 do
            glyphs[blockOf(lowView, CHARS_AT + 8 * c + 1, 8).join(" ")] = string.fromCode(c)
        end
    end
    var runs = PEN_RUNS[modeAsked + 1]
    var wide = 8 // #PEN_BITS[modeAsked + 1]        ## the bytes of a cell, and how many of the 8 pixels of a byte are one
    var start = (crtc[13] << 8) | crtc[14]
    var rows = []
    for r = 0, crtc[7] - 1 do
        var row = ""
        for c = 0, 2 * crtc[2] - 1, wide do
            var cell = []
            for line = 0, 7 do
                var bits = 0
                for i = 0, wide - 1 do
                    var address = start + r * crtc[2] + ((c + i) >> 1)
                    var bytes, from = bankAt((address >> 12) & 3)
                    var run = runs[bytes[from + (line << 11) + 2 * (address & 0x3FF) + ((c + i) & 1)] + 1]
                    for k = 1, 8, wide do
                        bits = bits * 2 + (if run[k] <> 0 then 1 else 0)
                    end
                end
                cell.push(bits)
            end
            row += glyphs[cell.join(" ")] or "?"
        end
        rows.push(row)
    end
    return rows
end

## Types a line, and leaves the machine `n` images to answer.
func enter(text, n = 20)
    typeText(text + NEWLINE)
    while keysBusy() do
        frames(1)
    end
    frames(n)
end

## The BASIC at its prompt.
func start()
    powerOn(rom, nil, "test")
    while booting do
        frames(1)
    end
end

## Runs until `frames` more frames have begun and returns what was written meanwhile.
func textOver(frames)
    var last = frameCount + frames
    var text = ""
    burstStop = [false].repeat(TXT_OUTPUT + 1)
    burstStop[TXT_OUTPUT + 1] = true
    while frameCount < last do
        machineRun(1)
        if regPC == TXT_OUTPUT then
            var c = rg[8]
            if c == 10 then
                text += "/"
            elseif c >= 32 and c < 127 then
                text += string.fromCode(c)
            end
        end
    end
    burstStop = []
    return text
end

const GAME_IMAGES = 300         ## after which every disk of the menu shows something of its own

## The disk of a line of the menu starts, loaded by the machine's own system, and a snapshot taken there goes on as the machine did.
func checkDisk(entry)
    powerOn(rom, file.read(entry[2]), "", entry[4])
    frames(GAME_IMAGES)
    check("{entry[1]}: BASIC has not taken the machine back", screenRows().join(" ").find("Ready"), nil)
    var kept = sessionState()
    check("{entry[1]}: its snapshot is a valid one", sessionStateValid(kept), true)
    frames(10)
    var after = [totalCycles, regPC, hashOf(shownPicture, 1, #shownPicture)].join(" ")
    frames(10)
    sessionRestore(kept)
    frames(10)
    check("{entry[1]}: the machine goes on from it as it did", [totalCycles, regPC, hashOf(shownPicture, 1, #shownPicture)].join(" "), after)
end
