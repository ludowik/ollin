## What the three tools that type our BASIC programs have in common (oric_tapes.ol, zx81_tapes.ol, spectrum_tapes.ol): each program is typed line by line into the emulated
## machine, and what the machine makes of it is printed for tools/gen_tapes.py.

import "../docs/samples/lib/tapestore.ol"

## Types `lines`: `take(line)` types one and says whether the machine took it as it was meant.
func enterLines(lines, take)
    for line in lines do
        if not take(line) then
            throw "the machine did not take the line: {line}"
        end
    end
end

## `programs` is a list of [name, lines]. `start()` switches the machine on and waits for its prompt, `finish(name)` gives the bytes of the program that was typed (nil: it has none).
func makeTapes(programs, start, take, finish)
    for program in programs do
        start()
        enterLines(program[2], take)
        var bytes = finish(program[1])
        if bytes == nil then
            throw "the program {program[1]} was not saved"
        end
        print("PROGRAM {program[1]} {bytesToHex(bytes)}")
    end
end

global savedBytes = nil         ## what the ROM's own SAVE has sent to the tape

## Waits, at most `limit` images, for the SAVE that was started; nil when it did not come.
func waitForSave(limit)
    runUntil(func() return savedBytes <> nil end, limit)
    return savedBytes
end
