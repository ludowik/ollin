## The programs that were saved (docs/samples/oric/saves.ol): what goes into the data module and what comes back, the list of names, the replacement of a
## name by a newer save, the oldest ones being forgotten, and what is refused when what was kept is not a tape. The test leaves no key behind.

import "saves.ol"
import "../lib/emu_testlib.ol"

func clean()
    for name in savedNames() do
        data.delete(TAPE_KEY + name)
    end
    data.delete(INDEX_KEY)
end

## A tape the size `n` over its header: a sync, a header, the name and n bytes of data, as the ROM writes them.
func tapeOf(name, n)
    var bytes = [0x16, 0x16, 0x16, 0x24, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    for i = 1, name.len() do
        bytes.push(name.substr(i, 1).code())
    end
    bytes.push(0)
    for i = 1, n do
        bytes.push(i % 256)
    end
    return bytes
end

clean()

check("a byte is two digits", bytesToHex([0, 15, 16, 255]), "000F10FF")
check("and two digits are a byte", hexToBytes("000F10FF").join(","), "0,15,16,255")
check("lower case digits are read too", hexToBytes("0a0B").join(","), "10,11")
check("an odd number of digits is no bytes", hexToBytes("ABC"), nil)
check("nor is a text with another character", hexToBytes("0G"), nil)
check("nor is something that is not a text", hexToBytes(12), nil)

check("nothing is saved at first", savedNames().len(), 0)
check("and there is no program to load", savedTape("ONE"), nil)

var one = tapeOf("ONE", 300)
saveTape("ONE", one)
check("a saved program is in the list", savedNames().join(","), "ONE")
check("and comes back byte for byte", savedTape("ONE").join(","), one.join(","))

saveTape("TWO", tapeOf("TWO", 5))
check("the list goes from the oldest to the newest", savedNames().join(","), "ONE,TWO")
saveTape("ONE", tapeOf("ONE", 7))
check("saving a name again replaces it, and makes it the newest", savedNames().join(","), "TWO,ONE")
check("with the new bytes", savedTape("ONE").len(), tapeOf("ONE", 7).len())

forgetTape("TWO")
check("a forgotten program is gone from the list", savedNames().join(","), "ONE")
check("and from the storage", savedTape("TWO"), nil)
check("and data keeps no key for it", data.get(TAPE_KEY + "TWO"), nil)
forgetTape("NOBODY")
check("forgetting what is not there changes nothing", savedNames().join(","), "ONE")

data.set(TAPE_KEY + "BAD", "00112233")
check("a text of bytes that is not a tape is refused", savedTape("BAD"), nil)
data.set(TAPE_KEY + "WORSE", "XYZ")
check("and so is one that is not even hexadecimal", savedTape("WORSE"), nil)
data.delete(TAPE_KEY + "BAD")
data.delete(TAPE_KEY + "WORSE")

data.set(INDEX_KEY, ["ONE", 5, nil, "THREE"])
check("a list with something else than names keeps the names", savedNames().join(","), "ONE,THREE")
data.set(INDEX_KEY, "not a list")
check("and one that is not a list is empty", savedNames().len(), 0)
data.set(INDEX_KEY, ["ONE"])

clean()
for i = 1, MAX_SAVED + 3 do
    saveTape("P{i}", tapeOf("P{i}", 2))
end
check("only the newest are kept past the limit", savedNames().len(), MAX_SAVED)
check("the oldest went first", savedTape("P1"), nil)
check("and the newest is there", savedTape("P{MAX_SAVED + 3}") <> nil, true)
check("their keys went with them", data.get(TAPE_KEY + "P3"), nil)

## The snapshot of the machine that ran a saved program goes with the program: when it is forgotten, replaced by a new save of its name, or pushed out by the limit.
clean()
saveTape("KEEPS", tapeOf("KEEPS", 2))
data.set(quickKeyOf(savedLabel("KEEPS")), {any: "state"})
forgetTape("KEEPS")
check("forgetting a program forgets its snapshot", data.get(quickKeyOf(savedLabel("KEEPS"))), nil)
saveTape("AGAIN", tapeOf("AGAIN", 2))
data.set(quickKeyOf(savedLabel("AGAIN")), {any: "state"})
saveTape("AGAIN", tapeOf("AGAIN", 3))
check("a new save of the name does not inherit the snapshot of the old", data.get(quickKeyOf(savedLabel("AGAIN"))), nil)
clean()
for i = 1, MAX_SAVED do
    saveTape("Q{i}", tapeOf("Q{i}", 2))
end
data.set(quickKeyOf(savedLabel("Q1")), {any: "state"})
saveTape("ONE MORE", tapeOf("ONE MORE", 2))
check("the oldest program pushed out takes its snapshot with it", data.get(quickKeyOf(savedLabel("Q1"))), nil)

clean()
check("the test leaves no key behind", data.keys().len(), 0)

print("oric saves: ALL GREEN")
