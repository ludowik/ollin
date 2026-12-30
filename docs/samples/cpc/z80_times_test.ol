## The durations of the instructions in the CPC (z80_times.ol), against a table that was not made from them: those of the emulator Caprice32, in microseconds, an instruction with a
## condition being counted when it does not hold. Every opcode is run by `step` and by the fast run of ../lib/z80.ol.

import "bus.ol"
import "z80_times.ol"
import "../lib/z80.ol"
import "../lib/emu_testlib.ol"

const MAIN = ["1322112113221121332211213322112123521121235211212342333123421121",
    "1111112111111121111111211111112111111121111111212222221211111121",
    "1111112111111121111111211111112111111121111111211111112111111121",
    "2333342423313524233334242133312423363424213131242331342422313124"]
const CB = ["2222224222222242222222422222224222222242222222422222224222222242",
    "2222223222222232222222322222223222222232222222322222223222222232",
    "2222224222222242222222422222224222222242222222422222224222222242",
    "2222224222222242222222422222224222222242222222422222224222222242"]
const ED = ["2222222222222222222222222222222222222222222222222222222222222222",
    "4446242344462423444624234446242344462425444624254446242244462422",
    "2222222222222222222222222222222254552222545522225455222254552222",
    "2222222222222222222222222222222222222222222222222222222222222222"]
const IX = ["2433223224332232443322324433223234632232346322323453666234532232",
    "2222225222222252222222522222225222222252222222525555552522222252",
    "2222225222222252222222522222225222222252222222522222225222222252",
    "3444453534424635344445353244423534474535324242353442453533424235"]

plainReads = true
selectView(0)

## The T-states of the instruction of `code`, with the flags `f` and the registers at 2, by `run`.
func timeOf(code, f, run)
    cpuReset()
    ramView.overwrite(1, [0].repeat(0x10000))
    ramView.overwrite(0x101, code)
    for i = 1, 6 do
        rg[i] = 2
    end
    rg[5] = 0x20
    rg[7] = f
    xy = [0x3000, 0x3000]
    regSP = 0x8000
    regPC = 0x100
    irqLine = false
    return run()
end

func inOneGo()
    return z80Burst(1)
end

func checkTime(name, code, f, want)
    check("{name}, one instruction", timeOf(code, f, step), 4 * want)
    check("{name}, the fast run", timeOf(code, f, inOneGo), 4 * want)
end

func digit(table, op)
    return "0123456789".find(table[(op >> 6) + 1].char((op & 63) + 1)) - 1
end

## The conditions of the opcodes 20 to 38 and C0 to FC: the flags with which they do not hold, and those with which they do.
const FLAG_OF = [FZ, FC, FP, FS]

func flagsFor(cc, holds)
    var set = (cc & 1) == 1
    if not holds then
        set = not set
    end
    return if set then FLAG_OF[(cc >> 1) + 1] else 0
end

for op = 0, 255 do
    var isJr = (op & 0xE7) == 0x20
    var isCond = op >= 0xC0 and ((op & 7) == 0 or (op & 7) == 2 or (op & 7) == 4)
    var cc = (op >> 3) & (if isJr then 3 else 7)
    var no = if (isJr or isCond) then flagsFor(cc, false) else 0
    if op <> 0xCB and op <> 0xDD and op <> 0xED and op <> 0xFD and op <> 0x10 then
        checkTime("{op:02X}", [op, 0, 0x20], no, digit(MAIN, op))
    end
    if isJr or isCond then
        ## what more it takes when it holds: 1 for JR, 2 for CALL and RET, nothing for JP
        var more = 2
        if (op & 7) == 2 then
            more = 0
        elseif isJr then
            more = 1
        end
        checkTime("{op:02X} when it holds", [op, 0, 0x20], flagsFor(cc, true), digit(MAIN, op) + more)
    end
    checkTime("CB {op:02X}", [0xCB, op], 0, digit(CB, op))
    if op >= 0x40 and op < 0x80 or op >= 0xA0 and op < 0xC0 and (op & 7) < 4 then
        var again = op >= 0xB0
        var by = if (op & 3) == 1 then 2 else 1
        checkTime("ED {op:02X}", [0xED, op, 0, 0x20], 0, digit(ED, op) + (if again then by else 0))
    end
    if op <> 0xCB and op <> 0xDD and op <> 0xED and op <> 0xFD and op <> 0x76 and op <> 0x10 and not isJr and not isCond then
        checkTime("DD {op:02X}", [0xDD, op, 1, 0x20], 0, digit(IX, op))
        checkTime("FD {op:02X}", [0xFD, op, 1, 0x20], 0, digit(IX, op))
    end
    checkTime("DD CB {op:02X}", [0xDD, 0xCB, 1, op], 0, if (op >> 6) == 1 then 6 else 7)
end
checkTime("DJNZ", [0x10, 4], 0, 4)
check("DJNZ at its end", timeOf([0x06, 1, 0x10, 4], 0, func() return z80Burst(9) end), 8 + 12)
check("a DJNZ that waits goes round 255 times and ends", timeOf([0x06, 0, 0x10, 0xFE], 0, func() return z80Burst(8 + 255 * 16 + 1) end), 8 + 255 * 16 + 12)
check("LDIR", timeOf([0x01, 4, 0, 0xED, 0xB0], 0, func() return z80Burst(12 + 3 * 24 + 1) end), 12 + 3 * 24 + 20)

func interruptTime(mode)
    timeOf([0], 0, step)
    imMode = mode
    iff1 = 1
    irqLine = true
    return step()
end
check("an interrupt", interruptTime(1), 20)
check("one with a vector", interruptTime(2), 28)
irqLine = false

print("cpc z80 times: ALL GREEN")
