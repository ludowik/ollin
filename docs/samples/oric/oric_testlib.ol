## What the tests of the Oric share: images of the machine without a picture, and tapes made on the spot.
import "session.ol"
import "../lib/emu_testlib.ol"

const TEST_ROM = file.read("roms/atmos.rom")

## `n` images of the machine, as the program runs them; the sound it makes is dropped.
func runFrames(n)
    for i = 1, n do
        runSession(FRAME_CYCLES)
        psgDiscard()
    end
end

## The file `name` as the ROM writes it on a tape: a sync, a header, the name and the data, which was at 0500.
func tapeOf(name, data)
    var last = 0x0500 + #data
    var bytes = [SYNC_BYTE, SYNC_BYTE, SYNC_BYTE, START_MARK, 0xFF, 0xFF, 0x80, 0x00, last >> 8, last & 0xFF, 0x05, 0x00, 0x00]
    for i = 1, name.len() do
        bytes.push(name.code(i))
    end
    bytes.push(0)
    return bytes.concat(data)
end
