## The disks of the menu, one in two (the others: games_a_test.ol): each starts, and its snapshots hold.

import "cpc_testlib.ol"
import "programs.ol"

for i, entry in PROGRAMS do
    if i > 1 and i % 2 == 0 then
        checkDisk(entry)
    end
end
print("cpc disks, one half: ALL GREEN")
