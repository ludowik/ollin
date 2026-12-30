## The programs saved from the BASIC of the ZX81: the ROM's own SAVE keeps them, a LOAD of their name and the line of the menu bring them back. The test leaves no key behind.

import "session.ol"
import "programs.ol"
import "../lib/saves_testlib.ol"

const ROM = file.read("roms/zx81.rom")
const Q = QUOTE

func boot(tape, lines)
    powerOn(ROM, tape, lines)
    check("the machine boots", runUntil(func() return not booting end), true)
end

forgetAll()
tapeWritten = saveTape

boot(nil, nil)
enter("10 PRINT " + Q + "ONE" + Q, 80)
enter("SAVE " + Q + "MINE" + Q, 60)
var mine = savedTape("MINE")
check("a program that was saved is kept", mine <> nil, true)
check("it does not start by itself", startsItself(mine), false)
check("the demo that comes with the example does", startsItself(file.read("programs/ollin.p")), true)

var list = menuEntries()
check("it is in the menu, before the size of the RAM", list[#list - 1][1], "MINE (saved)")
var entry = list[#list - 1]
check("the menu says what the delete key does", savedHint(entry), "delete forgets the saved program")

boot(nil, nil)
enter("LOAD " + Q + "MINE" + Q, 60)
enter("RUN", 60)
check("a LOAD of its name brings it back", onScreen("ONE"), true)

boot(entryBytes(entry), entryLines(entry, mine))
check("its line of the menu loads it and runs it", runUntil(func() return onScreen("ONE") end), true)
powerOn(ROM, entryBytes(entry), entryLines(entry, mine))
check("so it is when a snapshot is put back at any moment", shownThroughSnapshots("ONE"), true)
func linesOf(program)
    var lines = entryLines(program, file.read(program[2]))
    return if lines then lines.join(",") else "none"
end
check("a tape is run when it does not start by itself, and ZX Chess types its own lines", PROGRAMS.filter(func(p) return p[2] <> "" end).map(linesOf).join(" "), "none RUN 3,FAST,RUN none RUN")
check("nothing is typed after BASIC", entryLines(PROGRAMS[1], nil), nil)

saveTape("BAD", [1, 2, 3])
check("what is not a program is refused", savedTape("BAD"), nil)
data.set(quickKeyOf(snapshotName(entry)), {any: "state"})
forgetSaved(entry)
check("the delete key forgets the program, and its snapshot with the RAM it was made with", [savedTape("MINE") == nil, data.has(quickKeyOf(snapshotName(entry)))].join(","), "true,false")
forgetAll()
check("the test leaves nothing", data.keys().len(), 0)
print("zx81 saves: ALL GREEN")
