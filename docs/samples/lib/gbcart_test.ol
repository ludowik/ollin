## The Game Boy cartridge (docs/samples/lib/gbcart.ol): the banks each circuit switches, the RAM it guards, the real-time clock of the MBC3, and what is refused.
## The ROMs are made here: every bank starts with its own number, so a read says which bank it found.

import "gbcart_testlib.ol"
import "gbcart.ol"

import "../lib/emu_testlib.ol"

## ── No circuit ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

cartLoad(makeRom(2, 0x00, 0, 0))
check("ROM only: bank 0 at 0000", bankAt0000(), 0)
check("ROM only: bank 1 at 4000", bankAt4000(), 1)
cartWrite(0x2000, 5)
check("ROM only: a write changes nothing", bankAt4000(), 1)
check("ROM only: no RAM reads 0xFF", cartReadRam(0xA000), 0xFF)

## A small file is padded to whole banks with 0xFF.
var small = makeRom(2, 0x00, 0, 0)
cartLoad([0].repeat(0x150))
check("a short file is padded", #rom, 0x8000)
checkHex("the padding is 0xFF", romRead(0x7FFF), 0xFF)

cartLoad(makeRom(2, 0x08, 0, 2))
check("RAM without a battery is not kept", cartBattery, false)
cartWriteRam(0xA123, 0x5A)
checkHex("ROM and RAM: the RAM is always on", cartReadRam(0xA123), 0x5A)

## ── MBC1 ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

cartLoad(makeRom(8, 0x03, 2, 3))
check("RAM with a battery is kept", cartBattery, true)
check("MBC1: bank 1 at start", bankAt4000(), 1)
cartWrite(0x2000, 3)
check("MBC1: bank 3", bankAt4000(), 3)
cartWrite(0x2000, 0)
check("MBC1: bank 0 reads as 1", bankAt4000(), 1)
cartWrite(0x2000, 9)
check("MBC1: the number wraps to the size of the ROM", bankAt4000(), 1)
cartWrite(0x2000, 7)
check("MBC1: bank 7", bankAt4000(), 7)
check("MBC1: bank 0 stays at 0000", bankAt0000(), 0)

## RAM is off until 0x0A is written; its low nibble decides.
checkHex("MBC1: RAM off reads 0xFF", cartReadRam(0xA000), 0xFF)
cartWriteRam(0xA000, 0x11)
cartWrite(0x0000, 0x0A)
checkHex("MBC1: a write while off did nothing", cartReadRam(0xA000), 0x00)
cartWriteRam(0xA000, 0x42)
checkHex("MBC1: RAM on", cartReadRam(0xA000), 0x42)
cartWrite(0x0000, 0x3A)
checkHex("MBC1: only the low nibble counts", cartReadRam(0xA000), 0x42)
cartWrite(0x0000, 0x00)
checkHex("MBC1: off again", cartReadRam(0xA000), 0xFF)
cartWrite(0x0000, 0x0A)
check("MBC1: the RAM was marked as changed", cartRamDirty, true)

## Mode 0: the RAM bank is always 0. Mode 1: the two high bits pick it.
cartWriteRam(0xA000, 1)
cartWrite(0x4000, 2)
checkHex("MBC1 mode 0: the high bits do not pick the RAM bank", cartReadRam(0xA000), 1)
cartWrite(0x6000, 1)
checkHex("MBC1 mode 1: another RAM bank", cartReadRam(0xA000), 0)
cartWriteRam(0xA000, 7)
cartWrite(0x4000, 0)
checkHex("MBC1 mode 1: bank 0 again", cartReadRam(0xA000), 1)

## A big ROM: the high bits are the bits 5 and 6 of the bank, and in mode 1 they move 0000-3FFF too.
cartLoad(makeRom(64, 0x01, 5, 0))
cartWrite(0x4000, 1)
cartWrite(0x2000, 2)
check("MBC1, 1 MB: bank 0x22", bankAt4000(), 0x22)
cartWrite(0x2000, 0)
check("MBC1, 1 MB: bank 0x20 reads as 0x21", bankAt4000(), 0x21)
check("MBC1, 1 MB, mode 0: 0000 is bank 0", bankAt0000(), 0)
cartWrite(0x6000, 1)
check("MBC1, 1 MB, mode 1: 0000 is bank 0x20", bankAt0000(), 0x20)

## ── MBC2 ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

cartLoad(makeRom(8, 0x06, 2, 0))
cartWrite(0x2100, 4)
check("MBC2: bank 4", bankAt4000(), 4)
cartWrite(0x2000, 5)
check("MBC2: bit 8 of the address picks the ROM bank, not this", bankAt4000(), 4)
cartWrite(0x0000, 0x0A)
cartWriteRam(0xA010, 0xAB)
checkHex("MBC2: only 4 bits are kept, the others read 1", cartReadRam(0xA010), 0xFB)
checkHex("MBC2: the 512 half-bytes repeat", cartReadRam(0xA210), 0xFB)
cartWrite(0x0100, 0x0A)
cartWrite(0x2100, 0)
check("MBC2: bank 0 reads as 1", bankAt4000(), 1)

## ── MBC3 and its clock ───────────────────────────────────────────────────────────────────────────────────────────────────────

var fakeNow = 1000.0
rtcNow = func()
    return fakeNow
end
cartLoad(makeRom(16, 0x10, 3, 3))
cartWrite(0x2000, 0)
check("MBC3: bank 0 reads as 1", bankAt4000(), 1)
cartWrite(0x2000, 0x7F)
check("MBC3: the number wraps to the size of the ROM", bankAt4000(), 15)
cartWrite(0x0000, 0x0A)
cartWrite(0x4000, 2)
cartWriteRam(0xA000, 0x77)
cartWrite(0x4000, 0)
checkHex("MBC3: RAM bank 0", cartReadRam(0xA000), 0)
cartWrite(0x4000, 2)
checkHex("MBC3: RAM bank 2", cartReadRam(0xA000), 0x77)

## One hour, one minute and one second after the start, once latched.
fakeNow = 1000.0 + 3661
cartWrite(0x4000, 8)
check("clock: the seconds are not read before the latch", cartReadRam(0xA000), 0)
cartWrite(0x6000, 0)
cartWrite(0x6000, 1)
check("clock: seconds", cartReadRam(0xA000), 1)
cartWrite(0x4000, 9)
check("clock: minutes", cartReadRam(0xA000), 1)
cartWrite(0x4000, 10)
check("clock: hours", cartReadRam(0xA000), 1)
cartWrite(0x4000, 11)
check("clock: days", cartReadRam(0xA000), 0)
fakeNow = 1000.0 + 3661 + 5
cartWrite(0x4000, 8)
check("clock: the latch holds the time", cartReadRam(0xA000), 1)
cartWrite(0x6000, 1)
check("clock: a latch needs a 0 before the 1", cartReadRam(0xA000), 1)

## Setting the clock, and the halt.
cartWrite(0x4000, 11)
cartWriteRam(0xA000, 2)
cartWrite(0x4000, 10)
cartWriteRam(0xA000, 13)
cartWrite(0x4000, 9)
cartWriteRam(0xA000, 30)
cartWrite(0x4000, 8)
cartWriteRam(0xA000, 45)
cartWrite(0x6000, 0)
cartWrite(0x6000, 1)
check("clock set: seconds", cartReadRam(0xA000), 45)
cartWrite(0x4000, 11)
check("clock set: days", cartReadRam(0xA000), 2)
fakeNow += 20
cartWrite(0x6000, 0)
cartWrite(0x6000, 1)
cartWrite(0x4000, 8)
check("clock set: it goes on", cartReadRam(0xA000), 5)
cartWrite(0x4000, 9)
check("clock set: and carries into the minutes", cartReadRam(0xA000), 31)
cartWrite(0x4000, 12)
cartWriteRam(0xA000, 0x40)
fakeNow += 1000
cartWrite(0x6000, 0)
cartWrite(0x6000, 1)
cartWrite(0x4000, 8)
check("clock halted: the seconds stay", cartReadRam(0xA000), 5)
cartWrite(0x4000, 12)
check("clock halted: the flag reads", cartReadRam(0xA000), 0x40)

## Past 511 days the clock wraps and the carry stays up.
cartWriteRam(0xA000, 0x00)
cartWrite(0x4000, 11)
cartWriteRam(0xA000, 0xFF)
cartWrite(0x4000, 12)
cartWriteRam(0xA000, 0x01)
fakeNow += 86400
cartWrite(0x6000, 0)
cartWrite(0x6000, 1)
check("clock: 512 days wrap", cartReadRam(0xA000), 0x80)
cartWrite(0x4000, 11)
check("clock: to day 0", cartReadRam(0xA000), 0)

## A clock that goes back (the host adjusted its time) does not run backwards.
rtcSet(100)
fakeNow -= 10
check("a clock set back does not count backwards", rtcSeconds(), 100)
fakeNow += 10

## An overflow nobody has looked at yet is not lost by a write to the clock.
cartWrite(0x4000, 12)
cartWriteRam(0xA000, 0x00)
rtcSet(511 * 86400)
fakeNow += 2 * 86400
cartWrite(0x4000, 8)
cartWriteRam(0xA000, 5)
cartWrite(0x6000, 0)
cartWrite(0x6000, 1)
cartWrite(0x4000, 12)
check("the carry stays up when a register is written", cartReadRam(0xA000), 0x80)
cartWrite(0x4000, 11)
check("the day wrapped", cartReadRam(0xA000), 1)

## A timer without RAM.
cartLoad(makeRom(4, 0x0F, 1, 0))
check("a clock with a battery is kept", cartBattery, true)
cartWrite(0x0000, 0x0A)
cartWrite(0x4000, 0)
checkHex("MBC3 timer only: no RAM", cartReadRam(0xA000), 0xFF)

## An MBC3 with 64 KB of RAM (the MBC30) has eight banks.
cartLoad(makeRom(16, 0x13, 3, 5))
cartWrite(0x0000, 0x0A)
cartWrite(0x4000, 5)
cartWriteRam(0xA000, 0x77)
cartWrite(0x4000, 1)
checkHex("MBC30: another bank", cartReadRam(0xA000), 0)
cartWrite(0x4000, 5)
checkHex("MBC30: bank 5", cartReadRam(0xA000), 0x77)

## ── MBC5 ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

cartLoad(makeRom(32, 0x1B, 4, 4))
cartWrite(0x2000, 0)
check("MBC5: bank 0 can be at 4000", bankAt4000(), 0)
cartWrite(0x2000, 0x05)
cartWrite(0x3000, 1)
check("MBC5: the 9th bit is there but the ROM is smaller", bankAt4000(), 5)
cartWrite(0x3000, 0)
cartWrite(0x2000, 0x1F)
check("MBC5: bank 31", bankAt4000(), 31)
cartWrite(0x0000, 0x0A)
cartWrite(0x4000, 9)
cartWriteRam(0xBFFF, 0x99)
cartWrite(0x4000, 0)
checkHex("MBC5: RAM bank 0", cartReadRam(0xBFFF), 0)
cartWrite(0x4000, 9)
checkHex("MBC5: RAM bank 9", cartReadRam(0xBFFF), 0x99)

## ── What is kept ─────────────────────────────────────────────────────────────────────────────────────────────────────────────

var saved = cartSaved()
check("a saved RAM is valid", cartSavedValid(saved), true)
cartWriteRam(0xBFFF, 0)
cartRestoreSaved(saved)
checkHex("the RAM is put back", cartReadRam(0xBFFF), 0x99)
check("it is not marked as changed", cartRamDirty, false)
var bad = cartSaved()
bad.ram[3] = 300
check("a RAM byte out of range is refused", cartSavedValid(bad), false)
bad = cartSaved()
bad.ram.pop()
check("a RAM of another size is refused", cartSavedValid(bad), false)
check("a text is refused", cartSavedValid("save"), false)

## Time that passed while the clock was kept goes on counting, unless it was halted.
cartLoad(makeRom(16, 0x10, 3, 3))
fakeNow = 5000.0
rtcSet(100)
saved = cartSaved()
fakeNow = 5600.0
cartRestoreSaved(saved)
check("a kept clock goes on while the console is off", rtcSeconds(), 700)

## ── What is refused ──────────────────────────────────────────────────────────────────────────────────────────────────────────

check("a type that is not supported is named", failure(func()
    cartLoad(makeRom(2, 0xFC, 0, 0))
end), "unsupported cartridge type 0xFC")
check("a file without a header is refused", failure(func()
    cartLoad([0].repeat(100))
end), "a cartridge is at least 336 bytes, not 100")

## The title and the checksum of the header.
var titled = makeRom(2, 0x00, 0, 0)
var name = "TETRIS"
for i = 1, #name do
    titled[0x134 + i] = string.code(name, i)
end
var sum = 0
for i = 0x134, 0x14C do
    sum = (sum - titled[i + 1] - 1) & 0xFF
end
titled[0x14D + 1] = sum
cartLoad(titled)
check("the title", cartTitle(), "TETRIS")
check("the header checksum", headerChecksumOk(), true)
rom[0x140 + 1] = 0x55
check("a header checksum that does not match", headerChecksumOk(), false)
