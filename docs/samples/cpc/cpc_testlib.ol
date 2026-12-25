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
