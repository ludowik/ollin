## What the console's tests share: a cartridge made by hand, and the real test ROMs (gameboy/testroms/, fetched by tools/fetch_gameboy_tests.py): the ROM is loaded, run frame by frame, and judged by
## what it says on the serial port (Blargg's) or by the picture it leaves (dmg-acid2, Mealybug).

import "machine.ol"
import "../lib/emu_testlib.ol"

## A blank cartridge of 32 KB with `code` put at `at`.
func blankRom()
    return [0].repeat(0x8000)
end

func put(r, at, bytes)
    for i = 1, #bytes do
        r[at + i] = bytes[i]
    end
end

func loadTestRom(name)
    machineReset(file.read("testroms/{name}"))
end

func serialHas(word)
    return string.find(serialText, word) <> nil
end

## Runs a ROM of Blargg's until it says "Passed" or "Failed" (or `maxFrames` frames have passed) and checks that it passed.
func checkBlargg(name, maxFrames)
    loadTestRom(name)
    var n = 0
    while n < maxFrames and not serialHas("Passed") and not serialHas("Failed") do
        machineFrame()
        n += 1
    end
    assert(serialHas("Passed"), "{name}: it did not pass in {n} frames, it said '{serialText}'")
end

## Runs a ROM for `frames` frames and counts the pixels of the screen that differ from the picture a DMG draws (`<name>.bin`).
func pictureDiff(name, frames)
    loadTestRom(name + ".gb")
    for i = 1, frames do
        machineFrame()
    end
    var want = file.read("testroms/{name}.bin")
    check("{name}: the picture is 160 x 144", #want, 160 * 144)
    var bad = 0
    for i = 1, 160 * 144 do
        if lcd[i] <> want[i] then
            bad += 1
        end
    end
    return bad
end

## What a newer ROM of Blargg's leaves in the RAM of its cartridge: from A000 a status (0x80 while it runs, 0 when it passed), the bytes DE B0 61 and then its text.
func ramStatus()
    if cartReadRam(0xA001) <> 0xDE or cartReadRam(0xA002) <> 0xB0 or cartReadRam(0xA003) <> 0x61 then
        return 0x80
    end
    return cartReadRam(0xA000)
end

func ramText()
    var text = ""
    for i = 0, 1000 do
        var b = cartReadRam(0xA004 + i)
        if b == 0 then
            break
        end
        text += b == 10 and " / " or string.fromCode(b)
    end
    return text
end

## Runs such a ROM until its status says it is done (or `maxFrames` frames have passed) and checks that it passed.
func checkBlarggRam(name, maxFrames)
    loadTestRom(name)
    var n = 0
    while n < maxFrames and ramStatus() == 0x80 do
        machineFrame()
        n += 1
    end
    assert(ramStatus() == 0, "{name}: status {ramStatus()} after {n} frames, it said '{ramText()}'")
end
