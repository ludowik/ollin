## A Game Boy cartridge: the ROM, the RAM it may carry, and the circuit that switches banks (the MBC). Arrays begin at 1 in Ollin, so the byte at offset A is rom[A + 1].
##
## The bus reads the ROM itself, to spare a call: a byte at address A below 4000 is rom[A + romOffset0 + 1], one at 4000-7FFF is rom[A + romOffset1 + 1], and `cartMap`
## keeps the two offsets where the banks are. Everything else goes through the functions below. The circuits are MBC1, MBC2, MBC3 (with its real-time clock) and MBC5;
## a cartridge with another is refused, naming its type.
##
## What is not modelled: the MBC1 multicart wiring, the rumble motor of an MBC5, and the way the battery RAM is wiped.

import "keep.ol"

const HEADER_TYPE = 0x147
const HEADER_RAM = 0x149

global rom = []
global romBanks = 2
global romOffset0 = 0
global romOffset1 = 0
global cartRam = []
global cartRamSize = 0
global cartMbc = 0                  ## 0 none, 1, 2, 3 or 5
global cartRtc = false
global cartBattery = false          ## a battery keeps the RAM (and the clock) while the console is off
global cartRamEnabled = false
global bankLow = 1                  ## MBC1: 5 bits; MBC3: 7; MBC5: 8; MBC2: 4
global bankHigh = 0                 ## MBC1: the 2 bits above; MBC5: the 9th bit
global bankMode = 0                 ## MBC1: 1 when the 2 high bits also pick the RAM bank and the bank of 0000-3FFF
global ramBank = 0                  ## MBC3: 0-3 a RAM bank, 8-12 a register of the clock
global cartRamDirty = false         ## the RAM was written since it was last kept

## The clock of the MBC3: a point in real time and what the registers read at it, so that the time goes on while the console is off. `rtcNow` gives the seconds
## since the epoch: a test replaces it.
global rtcNow = time
global rtcBase = 0                  ## the seconds counted at `rtcStart`
global rtcStart = 0
global rtcHalted = false
global rtcCarry = false
global rtcLatched = [0, 0, 0, 0, 0]  ## seconds, minutes, hours, the low 8 bits of the day, the flags (bit 0 the 9th bit of the day, 6 halt, 7 carry)
global rtcLatchPrev = 1

## The kinds of cartridge by the byte at 0147: [circuit, RAM, battery, clock]. The others are not supported.
const TYPES = {
    [0x00]: [0, false, false, false], [0x01]: [1, false, false, false], [0x02]: [1, true, false, false], [0x03]: [1, true, true, false],
    [0x05]: [2, true, false, false], [0x06]: [2, true, true, false], [0x08]: [0, true, false, false], [0x09]: [0, true, true, false],
    [0x0F]: [3, false, true, true], [0x10]: [3, true, true, true], [0x11]: [3, false, false, false], [0x12]: [3, true, false, false], [0x13]: [3, true, true, false],
    [0x19]: [5, false, false, false], [0x1A]: [5, true, false, false], [0x1B]: [5, true, true, false],
    [0x1C]: [5, false, false, false], [0x1D]: [5, true, false, false], [0x1E]: [5, true, true, false]
}
const RAM_SIZES = [0, 0x800, 0x2000, 0x8000, 0x20000, 0x10000]

func nextPowerOfTwo(n)
    var p = 2
    while p < n do
        p *= 2
    end
    return p
end

## The title in the header, as text.
func cartTitle()
    var s = ""
    for i = 0x134, 0x143 do
        var c = rom[i + 1]
        if c >= 32 and c < 127 then
            s += string.fromCode(c)
        elseif c == 0 then
            break
        end
    end
    return s
end

## Whether the header checksum (0134-014C) matches the byte at 014D: the boot ROM of the console refuses a cartridge for which it does not.
func headerChecksumOk()
    var sum = 0
    for i = 0x134, 0x14C do
        sum = (sum - rom[i + 1] - 1) & 0xFF
    end
    return sum == rom[0x14D + 1]
end

## Plugs in a cartridge: `bytes` is the file, which the cartridge takes over (it is padded to a whole number of banks). Refuses what is too short for a header and a circuit that is not supported.
func cartLoad(bytes)
    if #bytes < 0x150 then
        throw "a cartridge is at least 336 bytes, not {#bytes}"
    end
    var kind = TYPES[bytes[HEADER_TYPE + 1]]
    if kind == nil then
        throw "unsupported cartridge type 0x{bytes[HEADER_TYPE + 1]:02X}"
    end
    romBanks = nextPowerOfTwo((#bytes + 0x3FFF) // 0x4000)
    rom = bytes
    for i = #bytes + 1, romBanks * 0x4000 do
        rom.push(0xFF)
    end
    cartMbc = kind[1]
    cartRtc = kind[4]
    cartBattery = kind[3]
    cartRamSize = 0
    if cartMbc == 2 then
        cartRamSize = 512
    elseif kind[2] then
        var code = bytes[HEADER_RAM + 1]
        cartRamSize = code < #RAM_SIZES and RAM_SIZES[code + 1] or 0
        if cartRamSize == 0 then
            cartRamSize = 0x2000
        end
    end
    cartRam = [0].repeat(cartRamSize)
    cartRamEnabled = cartMbc == 0
    cartRamDirty = false
    bankLow = 1
    bankHigh = 0
    bankMode = 0
    ramBank = 0
    rtcBase = 0
    rtcStart = rtcNow()
    rtcHalted = false
    rtcCarry = false
    rtcLatched = [0, 0, 0, 0, 0]
    rtcLatchPrev = 1
    cartMap()
end

## The bank of 4000-7FFF, and the one of 0000-3FFF, from what the circuit was told.
func cartMap()
    var low = bankLow
    var high = 0
    var first = 0
    switch cartMbc
    case 1
        if low == 0 then
            low = 1
        end
        high = (bankHigh << 5) | low
        if bankMode == 1 then
            first = bankHigh << 5
        end
    case 2
        high = bankLow == 0 and 1 or bankLow
    case 3
        high = low == 0 and 1 or low
    case 5
        high = low | (bankHigh << 8)
    else
        high = 1
    end
    romOffset0 = ((first & (romBanks - 1)) * 0x4000)
    romOffset1 = ((high & (romBanks - 1)) * 0x4000) - 0x4000
end

## ── The clock ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The seconds the clock has counted: the base, and the time since it was started unless it is halted.
func rtcSeconds()
    if rtcHalted then
        return rtcBase
    end
    return rtcBase + math.max(0, math.floor(rtcNow() - rtcStart))
end

## Sets the clock's counters (`total` seconds) and starts it from now.
func rtcSet(total)
    rtcBase = total
    rtcStart = rtcNow()
end

## Past 511 days the counter wraps and the carry goes up, where it stays until a write clears it.
func rtcNormalise()
    var period = 512 * 86400
    var s = rtcSeconds()
    if s >= period then
        rtcCarry = true
        rtcBase -= (s // period) * period
    end
end

## Copies the clock into the registers the game reads (a write of 0 and then 1 to 6000-7FFF does it).
func rtcLatch()
    rtcNormalise()
    var s = rtcSeconds()
    var days = s // 86400
    var rest = s - days * 86400
    var flags = (days >> 8) | (rtcHalted and 0x40 or 0) | (rtcCarry and 0x80 or 0)
    rtcLatched = [rest % 60, (rest // 60) % 60, rest // 3600, days & 0xFF, flags]
end

## The register `r` (8 to 12) written: the clock is set to it, the others kept.
func rtcWrite(r, v)
    rtcNormalise()
    var s = rtcSeconds()
    var days = (s // 86400) & 511
    var rest = s - (s // 86400) * 86400
    var sec = rest % 60
    var min = (rest // 60) % 60
    var hour = rest // 3600
    switch r
    case 8
        sec = v % 60
    case 9
        min = v % 60
    case 10
        hour = v % 24
    case 11
        days = (days & 0x100) | v
    else
        days = (days & 0xFF) | ((v & 1) << 8)
        var halt = (v & 0x40) <> 0
        rtcCarry = (v & 0x80) <> 0
        rtcSet(days * 86400 + hour * 3600 + min * 60 + sec)
        rtcHalted = halt
        return
    end
    rtcSet(days * 86400 + hour * 3600 + min * 60 + sec)
end

## ── The writes to the ROM area and the RAM ───────────────────────────────────────────────────────────────────────────────────

## A write to 0000-7FFF: no ROM changes, the circuit takes it as an order.
func cartWrite(a, v)
    switch cartMbc
    case 1
        if a < 0x2000 then
            cartRamEnabled = (v & 0x0F) == 0x0A
        elseif a < 0x4000 then
            bankLow = v & 0x1F
        elseif a < 0x6000 then
            bankHigh = v & 3
        else
            bankMode = v & 1
        end
    case 2
        if a < 0x4000 then
            if (a & 0x100) == 0 then
                cartRamEnabled = (v & 0x0F) == 0x0A
            else
                bankLow = v & 0x0F
            end
        end
    case 3
        if a < 0x2000 then
            cartRamEnabled = (v & 0x0F) == 0x0A
        elseif a < 0x4000 then
            bankLow = v & 0x7F
        elseif a < 0x6000 then
            ramBank = v
        else
            if cartRtc and rtcLatchPrev == 0 and v == 1 then
                rtcLatch()
            end
            rtcLatchPrev = v
        end
    case 5
        if a < 0x2000 then
            cartRamEnabled = (v & 0x0F) == 0x0A
        elseif a < 0x3000 then
            bankLow = v
        elseif a < 0x4000 then
            bankHigh = v & 1
        elseif a < 0x6000 then
            ramBank = v & 0x0F
        end
    else
        return
    end
    cartMap()
end

## The index in `cartRam` (from 1) of the byte at A000-BFFF, or 0 when none is addressed.
func ramIndex(a)
    var offset = a - 0xA000
    switch cartMbc
    case 2
        return (offset & 0x1FF) + 1
    case 1
        if bankMode == 1 then
            return ((bankHigh * 0x2000 + offset) % cartRamSize) + 1
        end
    case 3
        if ramBank > 7 then
            return 0
        end
        return ((ramBank * 0x2000 + offset) % cartRamSize) + 1
    case 5
        return ((ramBank * 0x2000 + offset) % cartRamSize) + 1
    end
    return (offset % cartRamSize) + 1
end

func cartReadRam(a)
    if not cartRamEnabled then
        return 0xFF
    end
    if cartMbc == 3 and ramBank >= 8 and ramBank <= 12 then
        if cartRtc then
            return rtcLatched[ramBank - 7]
        end
        return 0xFF
    end
    if cartRamSize == 0 then
        return 0xFF
    end
    var i = ramIndex(a)
    if i == 0 then
        return 0xFF
    end
    if cartMbc == 2 then
        return cartRam[i] | 0xF0
    end
    return cartRam[i]
end

func cartWriteRam(a, v)
    if not cartRamEnabled then
        return
    end
    if cartMbc == 3 and ramBank >= 8 and ramBank <= 12 then
        if cartRtc then
            rtcWrite(ramBank, v)
        end
        return
    end
    if cartRamSize == 0 then
        return
    end
    var i = ramIndex(a)
    if i == 0 then
        return
    end
    if cartMbc == 2 then
        cartRam[i] = v & 0x0F
    else
        cartRam[i] = v
    end
    cartRamDirty = true
end

## ── What is kept of the cartridge ────────────────────────────────────────────────────────────────────────────────────────────

## The battery RAM and the clock, for the store.
func cartSaved()
    return {ram: cartRam.copy(), clock: rtcSeconds(), halted: rtcHalted, carry: rtcCarry, at: rtcNow()}
end

func cartSavedValid(s)
    return isShaped(s, ["halted", "carry"], {}, {clock: [0, 1e12], at: [0, 1e12]}) and isBytes(s.ram, cartRamSize)
end

## Puts the RAM back as `cartSaved` gave it (valid: `cartSavedValid`); the clock goes on from where it was left, so the time that passed while the console was off
## counts.
func cartRestoreSaved(s)
    for i = 1, cartRamSize do
        cartRam[i] = s.ram[i]
    end
    rtcBase = math.floor(s.clock)
    rtcHalted = s.halted
    rtcCarry = s.carry
    if not rtcHalted then
        rtcBase += math.max(0, math.floor(rtcNow() - s.at))
    end
    rtcStart = rtcNow()
    cartRamDirty = false
end

## ── The state of the circuit, for a snapshot ─────────────────────────────────────────────────────────────────────────────────────

## The registers of the circuit, the RAM and the clock as they are now. The ROM is not part of it (the same cartridge is loaded again).
func cartState()
    return {ram: cartRam.copy(), low: bankLow, high: bankHigh, mode: bankMode, rambank: ramBank, enabled: cartRamEnabled, clock: rtcSeconds(), halted: rtcHalted, carry: rtcCarry,
        latched: rtcLatched.copy(), latchPrev: rtcLatchPrev}
end

func cartStateValid(s)
    return isShaped(s, ["enabled", "halted", "carry"], {low: [0, 0xFF], high: [0, 3], mode: [0, 1], rambank: [0, 255], latchPrev: [0, 255]}, {clock: [0, 1e12]})
        and isBytes(s.ram, cartRamSize) and isBytes(s.latched, 5)
end

## Puts the circuit back as `cartState` gave it (valid: `cartStateValid`, for the cartridge that is loaded).
func cartRestore(s)
    for i = 1, cartRamSize do
        cartRam[i] = s.ram[i]
    end
    bankLow = s.low
    bankHigh = s.high
    bankMode = s.mode
    ramBank = s.rambank
    cartRamEnabled = s.enabled
    rtcBase = math.floor(s.clock)
    rtcStart = rtcNow()
    rtcHalted = s.halted
    rtcCarry = s.carry
    for i = 1, 5 do
        rtcLatched[i] = s.latched[i]
    end
    rtcLatchPrev = s.latchPrev
    cartRamDirty = true
    cartMap()
end
