## What keeps the snapshots (quicksave.ol), on a machine that is a stub (emushell_testlib.ol).

import "emushell_testlib.ol"
import "quicksave.ol"
import "emu_testlib.ol"

quickOpen("quick b")
quickForget()
quickOpen("quick a")
quickForget()
check("nothing is kept yet", hasQuick(), false)
check("so there is nothing to go back to", quickLoad(), false)
quickSave()
quickOpen("quick a")
check("the same program again keeps the one in memory", quick <> nil, true)
check("which is gone back to", [quickLoad(), restores].join(","), "true,1")
quick = nil
check("a later run takes the one of the store", [quickLoad(), restores].join(","), "true,2")
quickOpen("quick b")
check("a snapshot belongs to its program", hasQuick(), false)
quickSave()
quickForgetOf("quick a")
check("the one of another program can be forgotten", [data.get(quickKeyOf("quick a")) == nil, quick <> nil].join(","), "true,true")
quickForgetOf("quick b")
check("and that of the program itself, in memory too", hasQuick(), false)
data.set(quickKey(), 5)
check("what is not a state is not trusted", hasQuick(), false)
quickForget()
check("forgetting empties the store", data.get(quickKey()), nil)
quickOpen("")
quickSave()
check("a program without a name keeps its snapshot in memory only", [quickLoad(), data.get(quickKey()) == nil].join(","), "true,true")

print("quicksave: ALL GREEN")
