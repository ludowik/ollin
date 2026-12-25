## The CPC as a whole (machine.ol): the ports, the start of the BASIC, the fast run against one instruction at a time, and the snapshots.

import "machine.ol"
import "cpc_testlib.ol"

## The ports
machineReset()
func readKeys(row)
    ioOutCpc(0xF782, 0x82)
    ioOutCpc(0xF40E, 14)
    ioOutCpc(0xF6C0, 0xC0)
    ioOutCpc(0xF600, 0)
    ioOutCpc(0xF792, 0x92)
    ioOutCpc(0xF640, 0x40 | row)
    return ioInCpc(0xF400)
end
checkHex("no key is down", readKeys(5), 0xFF)
setKey(5, 7, true)
setKey(9, 0, true)
checkHex("a key is a 0 in its row", readKeys(5), 0x7F)
checkHex("the rows of the joystick too", readKeys(9), 0xFE)
checkHex("a row that is not there reads nothing", readKeys(12), 0xFF)
clearKeys()
func sound(reg, v)
    ioOutCpc(0xF700, 0x82)
    ioOutCpc(0xF400, reg)
    ioOutCpc(0xF6C0, 0xC0)
    ioOutCpc(0xF600, 0)
    ioOutCpc(0xF400, v)
    ioOutCpc(0xF680, 0x80)
    ioOutCpc(0xF600, 0)
end
sound(8, 15)
sound(0, 200)
check("a register of the sound chip is written", [psgRegs[9], psgRegs[1]].join(","), "15,200")
ioOutCpc(0xF700, 0x0F)
checkHex("a bit of port C is set alone", ppiC, 0x80)
ioOutCpc(0xF700, 0x0E)
checkHex("and cleared", ppiC, 0)
ioOutCpc(0x7F10, 0x10)
ioOutCpc(0x7F54, 0x54)
ioOutCpc(0x7F03, 3)
ioOutCpc(0x7F4B, 0x4B)
check("the border and a pen take their colours", [pens[BORDER + 1], pens[4]].join(","), "20,11")
ioOutCpc(0x7F8D, 0x8D)
check("the mode and the ROMs", [modeAsked, busView].join(","), "1,0")
ioOutCpc(0x7F81, 0x81)
check("which are seen while their bits are 0", busView, LOWER | UPPER)
ioOutCpc(0x7FC5, 0xC5)
check("the banks", busLayout, 5)
ioOutCpc(0xDF07, 7)
check("the upper ROM", upperRom, 7)
ioOutCpc(0xBC0C, 12)
ioOutCpc(0xBD20, 0x20)
checkHex("a register of the video chip", ioInCpc(0xBF00), 0x20)
ioOutCpc(0xBC2C, 0x2C)
ioOutCpc(0xBD11, 0x11)
checkHex("whose number has 5 bits", crtc[13], 0x11)
checkHex("a port of nobody", ioInCpc(0xFFFF), 0xFF)

## The start of the BASIC
machineReset()
check("the BASIC says it is ready", textOver(100), " BASIC 1.1//Ready/")
check("in mode 1, and with the interrupts on", [modeAsked, iff1].join(","), "1,1")
const BOOTED = machineState()

## The same with a program that uses the ports, the banks and the interrupts: every state on the way is the same one instruction at a time. The program counts its interrupts, changes the border
## and the banks, and waits for the vertical pulse.
const PROGRAM = [
    0xF3, 0x31, 0x00, 0xC0,                                     ## DI; LD SP,C000
    0x21, 0x00, 0x91, 0x22, 0x39, 0x00, 0x3E, 0xC3, 0x32, 0x38, 0x00,   ## LD HL,9100; LD (0039),HL; LD A,C3; LD (0038),A
    0x01, 0x8D, 0x7F, 0xED, 0x49, 0xFB,                         ## LD BC,7F8D; OUT (C),C; EI
    0x06, 0xF5, 0xED, 0x78, 0x1F, 0x30, 0xFB,                   ## loop: LD B,F5; wait: IN A,(C); RRA; JR NC,wait
    0x01, 0x10, 0x7F, 0xED, 0x49, 0x3A, 0x00, 0x92, 0xE6, 0x1F, 0xF6, 0x40, 0xED, 0x79,   ## the border from the count
    0x3E, 0xC4, 0xED, 0x79, 0x21, 0x00, 0x80, 0x11, 0x00, 0x40, 0x01, 0x80, 0x00, 0xED, 0xB0,   ## bank 4 at 4000, and a copy into it
    0x01, 0xC0, 0x7F, 0xED, 0x49, 0x76, 0x18, 0xCE              ## the bank back; HALT; JR loop
]
const HANDLER = [0xF5, 0x3A, 0x00, 0x92, 0x3C, 0x32, 0x00, 0x92, 0xF1, 0xFB, 0xC9]

func signature()
    var ram = busRam()
    return "{totalCycles} {cpuState()} {rasterState()} {pens} {busLayout} {hashOf(ram, 1, #ram)}"
end
func runProgram(fast)
    fastPaths = fast
    machineRestore(BOOTED)
    for i, b in PROGRAM do
        write8(0x9000 + i - 1, b)
    end
    for i, b in HANDLER do
        write8(0x9100 + i - 1, b)
    end
    write8(0x9200, 0)
    regPC = 0x9000
    var list = []
    for i = 1, 8 do
        machineRun(50000 + 7777 * i)
        list.push(signature())
    end
    return list
end
var quick = runProgram(true)
var plain = runProgram(false)
fastPaths = true
for i = 1, #plain do
    check("the fast run is the plain one, stage {i}", quick[i], plain[i])
end
check("and the program ran", mem[0x9200 + 1] > 20 and pens[BORDER + 1] > 0, true)

func bootSignature(fast)
    fastPaths = fast
    machineReset()
    machineRun(1200000)
    return signature()
end
check("the start of the system as well", bootSignature(true), bootSignature(false))
fastPaths = true

## Snapshots
machineRestore(BOOTED)
check("a snapshot is one that is accepted", machineStateValid(BOOTED), true)
machineRun(300000)
var after = signature()
machineRestore(BOOTED)
machineRun(300000)
check("the machine goes on from it the same way", signature(), after)
var bad = machineState()
bad.rom = 3
check("one with a ROM that is not there is refused", machineStateValid(bad), false)
bad = machineState()
bad.ram = [0]
check("and one without its memory", machineStateValid(bad), false)

print("cpc machine: ALL GREEN")
