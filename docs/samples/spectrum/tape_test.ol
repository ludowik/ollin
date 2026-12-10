## The cassette of the Spectrum (docs/samples/spectrum/tape.ol): the blocks of a .TAP file, what LD-BYTES does with them (a load, a verify, and the ways it
## refuses), and what SA-BYTES keeps. The routines of the ROM are called here by their address with the registers they are given, as the ROM does.

import "tape.ol"
import "../lib/emu_testlib.ol"

## One block of a .TAP file: its length, then the flag, the data and the parity that makes the XOR of all of them 0.
func tapBlock(flag, data)
    var block = [flag]
    var parity = flag
    for b in data do
        block.push(b)
        parity = parity ~ b
    end
    block.push(parity)
    var out = [#block & 0xFF, #block >> 8]
    for b in block do
        out.push(b)
    end
    return out
end

func header(type, name, length, p1, p2)
    var data = [type]
    for i = 1, 10 do
        data.push(i <= name.len() and name.substr(i, 1).code() or 32)
    end
    for v in [length, p1, p2] do
        data.push(v & 0xFF)
        data.push(v >> 8)
    end
    return tapBlock(0, data)
end

func join(parts)
    var out = []
    for p in parts do
        for b in p do
            out.push(b)
        end
    end
    return out
end

var payload = [1, 2, 3, 4]
var tap = join([header(3, "TESTBLOCK", 4, 0x9000, 0x8000), tapBlock(0xFF, payload)])

## The registers a program gives LD-BYTES: A the flag, the carry set to load and reset to verify, IX where to, DE how many.
func call(flag, load, ix, de, routine)
    regSP = 0xF000
    write16(regSP, 0x1234)
    iff1 = 0
    rg[8] = flag
    rg[7] = load and 1 or 0
    xy[1] = ix
    rg[3] = de >> 8
    rg[4] = de & 0xFF
    regPC = routine
    return tapeTrap(routine)
end

func carry()
    return (rg[7] & 1) <> 0
end

## ── The file ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────
check("two blocks", #tapeParse(tap), 2)
check("the first has 19 bytes: flag, 17 of header, parity", tapeParse(tap)[1][2], 19)
check("the second has the flag, the data and the parity", tapeParse(tap)[2][2], 6)
var cut = []
for i = 1, 25 do
    cut.push(tap[i])
end
check("a file cut short stops at the last whole block", #tapeParse(cut), 1)
check("what the tape holds", tapeInfo(tap)[1].join(","), "3,TESTBLOCK,4")

## ── LOAD ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
tapeEject()
check("with no tape the drive is finished", tapeFinished(), true)
check("and the trap leaves the routine to the ROM", call(0, true, 0x8000, 17, LD_BYTES), nil)
tapeInsert(tap)
check("a tape is not finished before it is read", tapeFinished(), false)
for i = 0, 40 do
    mem[0x8000 + i + 1] = 0
end
var cycles = call(0, true, 0x8000, 17, LD_BYTES)
check("a block is read in a few cycles", cycles > 0 and cycles < 1000, true)
checkHex("and the routine has returned to its caller, which the stack gave", regPC, 0x1234)
check("the header block was loaded: its type", read8(0x8000), 3)
check("its name", read8(0x8001), "T".code())
check("its length", read16(0x800B), 4)
check("with the carry set", carry(), true)
check("the interrupts are on again", iff1, 1)
check("the return address is off the stack", regSP, 0xF002)
check("A is 0 (the parity of a good block)", rg[8], 0)
checkHex("IX is past what was loaded", xy[1], 0x8000 + 17)
check("DE is 0", regDE(), 0)
check("the tape moved on to the next block", tapePos, 2)
cycles = call(0xFF, true, 0x9000, 4, LD_BYTES)
check("the data are in memory", read8(0x9000) + read8(0x9001) * 10 + read8(0x9002) * 100 + read8(0x9003) * 1000, 4321)
check("the carry is set", carry(), true)
check("and the tape is finished", tapeFinished(), true)
check("with nothing left, the routine is the ROM's again", call(0xFF, true, 0x9000, 4, LD_BYTES), nil)

## ── The ways it refuses ──────────────────────────────────────────────────────────────────────────────────────────────────────
tapeInsert(tap)
call(0xFF, true, 0xA000, 17, LD_BYTES)
check("a block with another flag is refused: carry reset", carry(), false)
check("it was passed by, and the ROM's loop looks at the next", tapePos, 2)
check("the memory was not written", read8(0xA000), 0)
tapeInsert(tap)
call(0, true, 0xA000, 18, LD_BYTES)
check("a length longer than the block's: carry reset", carry(), false)
tapeInsert(tap)
call(0, true, 0xA000, 16, LD_BYTES)
check("a length shorter than the block's takes the last byte for the parity: carry reset", carry(), false)
var broken = tap.copy()
broken[10] = broken[10] ~ 1
tapeInsert(broken)
call(0, true, 0xA000, 17, LD_BYTES)
check("a byte that is wrong makes the parity wrong: carry reset", carry(), false)

## ── VERIFY ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
tapeInsert(tap)
call(0, true, 0x8000, 17, LD_BYTES)
call(0xFF, true, 0x9000, 4, LD_BYTES)
tapeInsert(tap)
call(0, false, 0x8000, 17, LD_BYTES)
check("a verify of what is in memory: carry set", carry(), true)
call(0xFF, false, 0x9000, 4, LD_BYTES)
check("for the data too", carry(), true)
mem[0x9000 + 3] = 99
tapeInsert(tap)
call(0, false, 0x8000, 17, LD_BYTES)
call(0xFF, false, 0x9000, 4, LD_BYTES)
check("a byte of memory that is not the tape's: carry reset", carry(), false)

## ── SAVE ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
var written = nil
var writtenName = nil
tapeWritten = func(name, bytes)
    writtenName = name
    written = bytes
end
tapeEject()
tapeTraps()
check("both routines are the machine's", trapTab[LD_BYTES + 1] and trapTab[SA_BYTES + 1], true)
check("and the hook is the tape's", trapHook == tapeTrap, true)
for i = 0, 16 do
    mem[0xB000 + i + 1] = tap[4 + i]
end
for i = 0, 3 do
    mem[0xB100 + i + 1] = payload[i + 1]
end
call(0, true, 0xB000, 17, SA_BYTES)
checkHex("a block is sent, and the routine returns to its caller", regPC, 0x1234)
check("with the carry set", carry(), true)
check("nothing is written until the data are in", written, nil)
call(0xFF, true, 0xB100, 4, SA_BYTES)
check("then the program is whole: its name", writtenName, "TESTBLOCK")
check("and its .TAP file is the one it was made from", written.join(","), tap.join(","))

print("spectrum tape: ALL GREEN")
