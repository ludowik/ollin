## The loops that only wait (z80WaitTurn, lib/z80.ol), which a burst takes in one go: from the same registers, and stopped at the same clocks, each leaves the processor as running it one instruction at
## a time does. Loops that do more, or that never jump, are among them, and the port changes in the middle.

import "z80bus.ol"
import "z80_times.ol"

func write8(a, v)
    mem[(a & 0xFFFF) + 1] = v
end

import "z80.ol"
import "emu_testlib.ol"

const PORT_T = 700              ## how long the port gives the same value

func portAt(clock)
    return if (clock // PORT_T) % 3 == 0 then 1 else 0
end

plainReads = true
ioIn = func(port) return portAt(totalCycles) end
ioOut = func(port, v) end
ioSteady = func(port, clock) return portAt(clock), PORT_T - clock % PORT_T - 1 end

const LOOPS = [
    ["DEC A, JR NZ", 0x3D, 0x20, 0xFD],
    ["DEC B, JR NZ", 0x05, 0x20, 0xFD],
    ["DEC L, JR NZ", 0x2D, 0x20, 0xFD],
    ["DEC A, JR Z", 0x3D, 0x28, 0xFD],
    ["DEC A, NOP, JR NZ", 0x3D, 0x00, 0x20, 0xFC],
    ["DEC BC and its test", 0x0B, 0x78, 0xB1, 0x20, 0xFB],
    ["DEC DE and its test", 0x1B, 0x7A, 0xB3, 0x20, 0xFB],
    ["DEC BC and the test of another pair", 0x0B, 0x7A, 0xB1, 0x20, 0xFB],
    ["IN A,(C), RRA, JR NC", 0xED, 0x78, 0x1F, 0x30, 0xFB],
    ["IN A,(C), RRA, JR C", 0xED, 0x78, 0x1F, 0x38, 0xFB],
    ["CP (HL), JR NZ", 0xBE, 0x20, 0xFD],
    ["LDI in a loop", 0xED, 0xA0, 0x3D, 0x20, 0xFB],
    ["OUT (C),A in a loop", 0xED, 0x79, 0x3D, 0x20, 0xFB],
    ["OUT (C),0 in a loop", 0xED, 0x71, 0x05, 0x20, 0xFB]
]

## The processor at the end of each of the `slices`, run from `state` by `advance`, a function(T-states left) that returns those it ran.
func ran(state, slices, advance)
    cpuRestore(state)
    totalCycles = 12345
    var seen = []
    for slice in slices do
        var t = 0
        while t < slice do
            var n = advance(slice - t)
            t += n
            totalCycles += n
        end
        seen.push("{totalCycles} {regPC} {regR} {regWZ} {regQ} {regSP}:" + rg.join(" "))
    end
    return seen.join("/")
end

math.seed(7)
for loop in LOOPS do
    var code = loop.filter(func(v, i) return i > 1 end)
    var wrong = 0
    for n = 1, 120 do
        mem.overwrite(1, [0].repeat(40))
        mem.overwrite(17, code)
        cpuReset()
        for i = 1, 8 do
            rg[i] = math.randInt(0, 255)
        end
        if n % 2 == 0 then
            rg[1] = 0
        end
        regPC = 16
        var state = cpuState()
        var slices = [math.randInt(1, 900), math.randInt(1, 900), math.randInt(1, 900), math.randInt(1, 900)]
        if ran(state, slices, func(left) return step() end) <> ran(state, slices, z80Advance) then
            wrong += 1
        end
    end
    check(loop[1], wrong, 0)
end

print("z80 wait: ALL GREEN")
