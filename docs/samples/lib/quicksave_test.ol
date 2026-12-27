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

## Where the program was left, beside the snapshot of the player.
quickOpen("quick a")
quickSave()
check("a snapshot alone is the latest", [hasLeft(), latestState() == quick].join(","), "false,true")
leftSave()
check("where the program was left is later", latestState() == quickLeft and quick <> quickLeft, true)
quick = nil
quickLeft = nil
check("both are read back from the store, each its own", [hasLeft(), hasQuick(), quickLeft.n - quick.n].join(","), "true,true,1")
quickSave()
check("a snapshot the player takes is the latest again", [hasLeft(), latestState() == quick].join(","), "false,true")
leftSave()
quickOpen("quick b")
check("the place belongs to its program", latestState(), nil)
quickForgetOf("quick a")
quickOpen("quick a")
check("forgetting a program takes both away", latestState(), nil)
data.set(leftKeyOf("quick a"), 5)
check("a place that is not a state is not trusted", hasLeft(), false)
quickForget()

quickOpen("")
quickSave()
check("a program without a name keeps its snapshot in memory only", [quickLoad(), data.get(quickKey()) == nil].join(","), "true,true")

print("quicksave: ALL GREEN")
