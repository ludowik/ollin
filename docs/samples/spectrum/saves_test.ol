## The programs saved from the BASIC of the Spectrum: the ROM's own SAVE keeps them, a LOAD of their name and the line of the menu bring them back. The test leaves no key behind.

import "session.ol"
import "programs.ol"
import "../lib/saves_testlib.ol"

const ROM = file.read("roms/spectrum.rom")
const Q = QUOTE

func boot(tape)
    powerOn(ROM, tape, nil)
    check("the machine boots", runUntil(func() return not booting end), true)
end

## Types a SAVE and the key the ROM asks for; returns when `name` is kept.
func save(command, key)
    enter(command, 5)
    typeText(" ")
    check("{command} is kept", runUntil(func() return savedTape(key) <> nil end), true)
    images(100)
end

forgetAll()
tapeWritten = saveTape

boot(nil)
enter("10 PRINT " + Q + "ONE" + Q, 2)
save("SAVE " + Q + "MINE" + Q, "MINE")
enter("POKE 40000,77", 2)
save("SAVE " + Q + "MINE" + Q + " CODE 40000,1", tapeKey(3, "MINE"))
check("a program and the bytes of the same name are two things", savedNames().len(), 2)
check("only the program has a line in the menu, the last one", [menuEntries().len(), menuEntries()[#menuEntries()][1]].join(","), "{#availableEntries(PROGRAMS) + 1},MINE (saved)")

boot(nil)
enter("LOAD " + Q + "MINE" + Q, 2)
check("a LOAD of its name brings the program back", runUntil(func() return onScreen("Program: MINE") end), true)
images(60)
enter("RUN", 5)
check("and it runs", onScreen("ONE"), true)
enter("LOAD " + Q + "MINE" + Q + " CODE", 60)
check("a LOAD of the bytes finds the bytes", read8(40000), 77)
enter("LOAD " + Q + "MINE" + Q, 60)
enter("LIST", 5)
check("and the program can be read again", onScreen("10 PRINT"), true)
enter("10 PRINT " + Q + "SPACED" + Q, 2)
save("SAVE " + Q + " MINE" + Q, " MINE")
enter("LOAD " + Q + " MINE" + Q, 60)
check("a space at the start of a name belongs to it: the ROM finds the program", onScreen("0 OK"), true)
forgetTape(" MINE")
enter("LOAD " + Q + "NOPE" + Q, 60)
check("a name nothing was saved under waits, as without a tape", onScreen("0 OK"), false)

## The tape in the drive is the first to be asked, and it is not lost when the library is read
var mine = savedTape("MINE")
boot(mine)
check("a saved program in the drive is run, since it does not start by itself", runUntil(func() return onScreen("ONE") end), true)
powerOn(ROM, mine, nil)
check("so it is when a snapshot is put back at any moment", shownThroughSnapshots("ONE"), true)
check("the drive is at its end", [tapeFinished(), tapeDrive == nil].join(","), "true,true")
images(60)
enter("30 REM NEWER", 2)
save("SAVE " + Q + "MINE" + Q, "MINE")
enter("NEW", 200)
enter("LOAD " + Q + "MINE" + Q, 60)
enter("LIST", 5)
check("a name the drive has already gone past is read from the library: the newer program", onScreen("NEWER"), true)
tapeInsert(mine)
enter("LOAD " + Q + "MINE" + Q + " CODE", 60)
check("the library is read while the drive waits where it was", [tapeDrive <> nil, drivePos()].join(","), "true,1")
var state = sessionState()
sessionRestore(state)
check("a snapshot keeps the place of the drive's tape", [tapeDrive == nil, tapePos, tapeBytes == mine].join(","), "true,1,true")

boot(nil)
enter("10 PRINT " + Q + "TWO" + Q, 2)
save("SAVE " + Q + "AUTO" + Q + " LINE 10", "AUTO")
check("a program saved with a LINE starts by itself, the other does not", [startsItself(savedTape("AUTO")), startsItself(mine)].join(","), "true,false")

var last = menuEntries()[#menuEntries() - 1]
check("the newest is first in the menu", last[1], "AUTO (saved)")
var media = entryMedia(last)
check("its line gives the tape", media.join(",") == savedTape("AUTO").join(","), true)
forgetSaved(last)
check("the delete key forgets it", savedTape("AUTO"), nil)
forgetAll()
check("the test leaves nothing", data.keys().len(), 0)
print("spectrum saves: ALL GREEN")
