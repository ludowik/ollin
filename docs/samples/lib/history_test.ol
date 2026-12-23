## Undo and redo (docs/samples/lib/history.ol).

import "history.ol"

var h = History()
assert(h.undo() == nil and h.redo() == nil, "nothing was played")

h.add("a")
h.add("b")
h.add("c")
assert(h.undo() == "c" and h.undo() == "b", "the last step is taken back first")
assert(h.redo() == "b", "and the last one taken back is played again first")
assert(h.redo() == "c" and h.redo() == nil, "until there is none")

h.undo()
h.add("d")
assert(h.redo() == nil, "a new step ends what could be played again")
assert(h.undo() == "d" and h.undo() == "b" and h.undo() == "a" and h.undo() == nil, "and the past is what was really played")

## What was kept is put back: the two lists are the whole of it.
h.redo()
var kept = History(h.past, h.future)
assert(kept.undo() == "a" and kept.redo() == "a" and kept.redo() == "b" and kept.redo() == "d" and kept.redo() == nil, "a history that was kept goes on")

assert(#History().past == 0, "each game has its own")

print("history: ALL GREEN")
