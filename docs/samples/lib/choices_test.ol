## The buttons of a choice (docs/samples/lib/choices.ol): where they are, and which one a point is on.

import "choices.ol"
import "emu_testlib.ol"

## The area, as a program that has a window would find it.
W = 480
H = 640
CX = 240

var x, y, w, h = choiceRect(1)
check("a button is as wide as the area allows, up to 420", w, math.min(W - 40, 420))
check("and is centred", x, (W - w) / 2)
var x2, y2, w2, h2 = choiceRect(2)
check("the second is below the first", y2 > y + h, true)
check("a point inside the first is on the first", choiceAt(x + 5, y + 5, 3), 1)
check("a point inside the second is on the second", choiceAt(x2 + w2 / 2, y2 + h2 / 2, 3), 2)
check("between two buttons it is on none", choiceAt(x + 5, y + h + 3, 3), nil)
check("a button past the list is not offered", choiceAt(x2 + 5, y2 + 5, 1), nil)
check("outside the column it is on none", choiceAt(1, 1, 3), nil)

check("up goes to the line above", moveChoice("up", 3, 4), 2)
check("and stops at the first", moveChoice("up", 1, 4), 1)
check("down goes to the line below", moveChoice("down", 2, 4), 3)
check("and stops at the last", moveChoice("down", 4, 4), 4)
check("another key moves nothing", moveChoice("return", 2, 4), nil)

var entries = [["A", ""], ["B", "choices_test.ol"], ["C", "no_such_file.bin"]]
check("the labels of the entries", choiceLabels(entries).join(","), "A,B,C")
check("an entry is offered when it needs no file or its file is there", choiceLabels(availableEntries(entries)).join(","), "A,B")

print("choices: ALL GREEN")
