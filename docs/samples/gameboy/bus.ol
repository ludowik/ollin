## The memory bus of the Game Boy: what the SM83 sees at each address. Arrays begin at 1 in Ollin, so the byte at offset A is array[A + 1].
##
## The map is the console's: the cartridge ROM at 0000-7FFF (a write there goes to the cartridge's circuit), the 8 KB of video RAM at 8000-9FFF, the cartridge RAM at A000-BFFF,
## the 8 KB of work RAM at C000-DFFF with its echo at E000-FDFF, the 160 bytes of sprite memory at FE00-FE9F, a hole at FEA0-FEFF, the registers of the chips at FF00-FF7F,
## 127 bytes of high RAM at FF80-FFFE and the interrupt-enable register at FFFF. The names the core asks of a bus (../lib/sm83.ol) are `read8` and `write8`.
##
## The chips are lazy: they are brought up to the moment of an access only when it touches them (video RAM, sprite memory, the registers). `busSync`, which the machine sets,
## does that, and `vramLocked` and `oamLocked`, which the video chip keeps, are read after it: the processor sees 0xFF in memory the chip is using, and its writes are lost.
## The ROM, the work RAM and the high RAM take no sync, which is why they are fast. `ioRead` and `ioWrite` are the chips' own registers.

import "../lib/gbcart.ol"
import "../lib/gbppu.ol"

global wram = [0].repeat(0x2000)
global hram = [0].repeat(0x7F)
## What the chips plug in (the machine does); until then they are not there: nothing to bring up to date, and the registers read 0xFF and take no write.
func noSync()
end

func noRead(a)
    return 0xFF
end

func noWrite(a, v)
end

global busSync = noSync         ## function(): brings the chips up to the moment of the access being made
global ioRead = noRead          ## function(address) -> byte, for FF00-FF7F
global ioWrite = noWrite        ## function(address, byte)
global dmaFrom = 0              ## the time (in T-states of the machine) at which the transfer into sprite memory begins to hold the processor off the memory it uses
global dmaUntil = 0             ## and the time at which it ends, 0 when none runs
global dmaReg = 0               ## the last value written to the transfer register: its source address is this times 256
global waitPC = -1              ## where the loop being watched begins (`skipWait` in machine.ol), -1 when none is: a write ends the watch
global waitSees = 0             ## what the loop being watched has read of the chips: 0 nothing that an event changes, 1 LY alone, 2 anything else
global nextEvt = 0              ## the time of the next event that an instruction must not begin after without the chips being brought up to it (0: look again)
global ppuEvt = 0               ## the time of the next event of the video chip: until then its registers and its locks stay as they are, and nothing has to be brought up to date
global clockT = 0               ## the time at which the instruction being run began: with `cpuT` it is the moment of an access

## Whether the transfer into sprite memory holds the processor off at the moment of the access being made.
func dmaHolds()
    var t = clockT + cpuT
    return t >= dmaFrom and t < dmaUntil
end

## Whether the transfer's source is the video RAM, which has a bus of its own: a transfer from there holds the video RAM off the processor and leaves the cartridge and the work RAM
## open (a game may run its code from the cartridge while it copies sprites out of the video RAM), and a transfer from anywhere else does the opposite.
func dmaFromVideo()
    return dmaReg >= 0x80 and dmaReg < 0xA0
end

## Whether the transfer holds the processor off the cartridge, the RAM of the cartridge and the work RAM at the moment of the access.
func dmaBlocksExternal()
    return dmaHolds() and not dmaFromVideo()
end

func dmaBlocksVideo()
    return dmaHolds() and dmaFromVideo()
end

## ── The transfer itself ─────────────────────────────────────────────────────────────────────────────────────────────────────────

## The 160 bytes are copied at once, and the processor is held off the memory they use for as long as the real transfer takes: 160 machine cycles, from the second after the write.
func dmaStart(v, t)
    dmaReg = v
    var src = v << 8
    if src >= 0xE000 then
        src -= 0x2000
    end
    if src < 0x4000 then
        oam.overwrite(1, rom, src + romOffset0 + 1, 160)
    elseif src < 0x8000 then
        oam.overwrite(1, rom, src + romOffset1 + 1, 160)
    elseif src < 0xA000 then
        oam.overwrite(1, vram, src - 0x8000 + 1, 160)
    elseif src < 0xC000 then
        for i = 0, 159 do
            oam[i + 1] = cartReadRam(src + i)
        end
    else
        oam.overwrite(1, wram, (src & 0x1FFF) + 1, 160)
    end
    dmaFrom = t + 8
    dmaUntil = t + 4 + 4 + 640
end

func busReset()
    wram.overwrite(1, [0].repeat(0x2000))
    hram.overwrite(1, [0].repeat(0x7F))
    dmaFrom = 0
    dmaUntil = 0
    clockT = 0
end

## While a transfer into sprite memory runs, the processor cannot reach the memory on the bus that carries it (it reads 0xFF, where the real one reads the byte being transferred, and its
## writes are lost): the ROM, the RAM of the cartridge and the work RAM for a transfer from any of those, the video RAM for a transfer from it; the sprite memory itself is closed to every transfer. The registers, the high RAM and IE stay open.
func read8(a)
    if a < 0x8000 then
        if dmaUntil <> 0 and dmaBlocksExternal() then
            return 0xFF
        end
        if a < 0x4000 then
            return rom[a + romOffset0 + 1]
        end
        return rom[a + romOffset1 + 1]
    end
    if a >= 0xFF80 then
        if a == 0xFFFF then
            return regIE
        end
        return hram[a - 0xFF80 + 1]
    end
    if a >= 0xC000 and a < 0xFE00 then
        if dmaUntil <> 0 and dmaBlocksExternal() then
            return 0xFF
        end
        return wram[(a & 0x1FFF) + 1]
    end
    if a >= 0xFF00 then
        if a < 0xFF40 or clockT + cpuT >= ppuEvt then
            busSync()
        end
        return ioRead(a)
    end
    if a < 0xA000 then
        waitSees = 2
        if clockT + cpuT >= ppuEvt then
            busSync()
        end
        if vramLocked or (dmaUntil <> 0 and dmaBlocksVideo()) then
            return 0xFF
        end
        return vram[a - 0x8000 + 1]
    end
    if dmaUntil <> 0 and dmaBlocksExternal() then
        return 0xFF
    end
    if a < 0xC000 then
        return cartReadRam(a)
    end
    waitSees = 2
    if clockT + cpuT >= ppuEvt then
        busSync()
    end
    if oamLocked or (dmaUntil <> 0 and dmaHolds()) then
        return 0xFF
    end
    if a < 0xFEA0 then
        return oam[a - 0xFE00 + 1]
    end
    return 0
end

func write8(a, v)
    waitPC = -1
    if a >= 0xFF80 then
        if a == 0xFFFF then
            regIE = v
            nextEvt = 0             ## an event left out until now may be one of those the game allows
        else
            hram[a - 0xFF80 + 1] = v
        end
        return
    end
    if a >= 0xFF00 then
        if a < 0xFF10 or a >= 0xFF40 then
            busSync()
        end
        ioWrite(a, v)
        return
    end
    if a >= 0x8000 and a < 0xA000 then
        if clockT + cpuT >= ppuEvt then
            busSync()
        end
        if not vramLocked and not (dmaUntil <> 0 and dmaBlocksVideo()) then
            vram[a - 0x8000 + 1] = v
        end
        return
    end
    if dmaUntil <> 0 and dmaBlocksExternal() then
        return
    end
    if a < 0x8000 then
        cartWrite(a, v)
        return
    end
    if a >= 0xC000 and a < 0xFE00 then
        wram[(a & 0x1FFF) + 1] = v
        return
    end
    if a < 0xC000 then
        cartWriteRam(a, v)
        return
    end
    if clockT + cpuT >= ppuEvt then
        busSync()
    end
    if a < 0xFEA0 and not oamLocked and not (dmaUntil <> 0 and dmaHolds()) then
        oam[a - 0xFE00 + 1] = v
    end
end
