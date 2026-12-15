## The memory bus of the Game Boy (bus.ol): the map, the echo of the work RAM, the memory the video chip locks, the transfer that blocks everything but the high RAM, and
## the registers handed to the chips. The cartridge is the one of ../lib/gbcart.ol, made here as in its own test.

import "bus.ol"
import "../lib/gbcart_testlib.ol"
import "../lib/sm83.ol"

import "../lib/emu_testlib.ol"

func fresh()
    busReset()
    ppuPowerOn()
    busSync = noSync
    ioRead = noRead
    ioWrite = noWrite
    var bytes = makeRom(4, 0x03, 1, 2)
    cartLoad(bytes)
    cartWrite(0x0000, 0x0A)
end

## ── ROM, RAM, the echo ───────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
check("ROM bank 0 at 0000", read8(0x0000), 0)
check("ROM bank 1 at 4000", read8(0x4000), 1)
write8(0x2000, 3)
check("a write to the ROM area switches the bank", read8(0x4000), 3)
check("the bank is the 4000 window only", read8(0x0000), 0)

write8(0xC123, 0x5A)
checkHex("work RAM", read8(0xC123), 0x5A)
checkHex("its echo", read8(0xE123), 0x5A)
write8(0xFD00, 0x11)
checkHex("a write to the echo", read8(0xDD00), 0x11)
write8(0xDDFF, 0x77)
checkHex("the top of the echo is FDFF", read8(0xFDFF), 0x77)
write8(0xDFFF, 0x66)
checkHex("the last 512 bytes of work RAM have no echo", read8(0xDFFF), 0x66)

write8(0xA000, 0x42)
checkHex("cartridge RAM", read8(0xA000), 0x42)
write8(0xFF80, 0x9)
write8(0xFFFE, 0xA)
checkHex("high RAM first byte", read8(0xFF80), 0x9)
checkHex("high RAM last byte", read8(0xFFFE), 0xA)
write8(0xFFFF, 0x1F)
checkHex("the interrupt-enable register", read8(0xFFFF), 0x1F)
checkHex("it is the core's own", regIE, 0x1F)

## ── The video RAM and the sprite memory ──────────────────────────────────────────────────────────────────────────────────────

fresh()
write8(0x8000, 0x12)
write8(0x9FFF, 0x34)
checkHex("video RAM first byte", read8(0x8000), 0x12)
checkHex("video RAM last byte", read8(0x9FFF), 0x34)
write8(0xFE00, 0x56)
write8(0xFE9F, 0x78)
checkHex("sprite memory first byte", read8(0xFE00), 0x56)
checkHex("sprite memory last byte", read8(0xFE9F), 0x78)
checkHex("the hole reads 0", read8(0xFEA0), 0)
write8(0xFEA0, 0x99)
checkHex("a write to the hole is lost", read8(0xFEA0), 0)

var synced = 0
busSync = func()
    synced += 1
end
vramLocked = true
checkHex("locked video RAM reads 0xFF", read8(0x8000), 0xFF)
write8(0x8000, 0xEE)
vramLocked = false
checkHex("a write to locked video RAM is lost", read8(0x8000), 0x12)
oamLocked = true
checkHex("locked sprite memory reads 0xFF", read8(0xFE00), 0xFF)
checkHex("so does the hole", read8(0xFEA0), 0xFF)
write8(0xFE00, 0xEE)
oamLocked = false
checkHex("a write to locked sprite memory is lost", read8(0xFE00), 0x56)
check("the chips were brought up to date before each of these", synced, 7)
synced = 0
read8(0xC000)
read8(0x0000)
read8(0xFF80)
write8(0xC000, 1)
check("work RAM, ROM and high RAM take no sync", synced, 0)

## ── The registers ────────────────────────────────────────────────────────────────────────────────────────────────────────────

fresh()
checkHex("without chips the registers read 0xFF", read8(0xFF40), 0xFF)
var log = []
ioRead = func(a)
    log.push("r{a:X}")
    return a & 0xFF
end
ioWrite = func(a, v)
    log.push("w{a:X}={v}")
end
checkHex("a register read goes to the chips", read8(0xFF44), 0x44)
write8(0xFF40, 0x91)
write8(0xFF7F, 3)
check("the register accesses", log.join(","), "rFF44,wFF40=145,wFF7F=3")
write8(0xFF80, 5)
check("FF80 is the high RAM, not a register", #log, 3)

## ── The transfer into sprite memory ──────────────────────────────────────────────────────────────────────────────────────────

fresh()
write8(0xC000, 0x21)
write8(0xFF90, 0x31)
ioRead = func(a)
    return 0x42
end
ioWrite = func(a, v)
    log.push("w{a:X}")
end
write8(0x8000, 0x66)
write8(0xFE00, 0x67)
dmaUntil = 1000
clockT = 900
cpuT = 4
check("while it runs, the work RAM reads 0xFF", read8(0xC000), 0xFF)
check("the cartridge RAM too", read8(0xA000), 0xFF)
check("the sprite memory too", read8(0xFE00), 0xFF)
write8(0xFE00, 0x68)
checkHex("a write to the sprite memory is lost", oam[1], 0x67)
checkHex("the video RAM stays open", read8(0x8000), 0x66)
checkHex("the registers stay open", read8(0xFF44), 0x42)
log = []
write8(0xFF46, 0xC0)
check("a write to a register is made", log.join(","), "wFF46")
write8(0x2000, 2)
check("the cartridge circuit is closed to writes", romOffset1, 0)
check("the ROM too", read8(0x0000), 0xFF)
write8(0xC000, 0x22)
checkHex("a write is lost", wram[1], 0x21)
checkHex("the high RAM is open", read8(0xFF90), 0x31)
write8(0xFF90, 0x32)
checkHex("and can be written", read8(0xFF90), 0x32)
clockT = 992
check("an access in its last cycle is still blocked", read8(0xC000), 0xFF)
cpuT = 8
checkHex("an access after it is not", read8(0xC000), 0x21)
cpuT = 0

## A transfer from the video RAM has a bus of its own: it holds the video RAM off the processor and leaves the rest open (a game may run its code from the cartridge meanwhile).
fresh()
write8(0xC000, 0x21)
write8(0x8000, 0x66)
dmaReg = 0x80
dmaUntil = 1000
clockT = 900
cpuT = 4
check("a transfer from the video RAM holds the video RAM", read8(0x8000), 0xFF)
write8(0x8000, 0x67)
checkHex("and a write to it is lost", vram[1], 0x66)
checkHex("the work RAM stays open", read8(0xC000), 0x21)
checkHex("so does the cartridge", read8(0x0000), rom[1])
oam[1] = 0x42
check("the sprite memory is closed to a transfer from the video RAM too", read8(0xFE00), 0xFF)
write8(0xFE00, 0x77)
dmaUntil = 0
checkHex("and a write to it is lost", read8(0xFE00), 0x42)
dmaUntil = 1000
dmaReg = 0xC0
check("a transfer from the work RAM holds the work RAM", read8(0xC000), 0xFF)
checkHex("and leaves the video RAM open", read8(0x8000), 0x66)
dmaReg = 0x9F
check("the last page of the video RAM is the video bus", dmaFromVideo(), true)
dmaReg = 0xA0
check("the cartridge RAM is not", dmaFromVideo(), false)
dmaUntil = 0
dmaReg = 0
cpuT = 0
