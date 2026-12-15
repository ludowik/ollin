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
global busSync = nil            ## function(): brings the chips up to the moment of the access being made
global ioRead = nil             ## function(address) -> byte, for FF00-FF7F
global ioWrite = nil            ## function(address, byte)
global dmaFrom = 0              ## the time (in T-states of the machine) at which the transfer into sprite memory begins to hold the processor off the memory it uses
global dmaUntil = 0             ## and the time at which it ends, 0 when none runs
global clockT = 0               ## the time at which the instruction being run began: with `cpuT` it is the moment of an access

## Whether the transfer into sprite memory holds the processor off at the moment of the access being made.
func dmaHolds()
    var t = clockT + cpuT
    return t >= dmaFrom and t < dmaUntil
end

func busReset()
    for i = 1, 0x2000 do
        wram[i] = 0
    end
    for i = 1, 0x7F do
        hram[i] = 0
    end
    dmaFrom = 0
    dmaUntil = 0
    clockT = 0
    regIE = 0
end

## While a transfer into sprite memory runs, the processor cannot reach the memory that carries it or the sprite memory itself (it reads 0xFF and its writes are lost): that is the
## ROM, the RAM of the cartridge, the work RAM and the sprite memory. The video RAM, the registers, the high RAM and IE have buses of their own and stay open.
func read8(a)
    a = a & 0xFFFF
    if a < 0x8000 then
        if dmaUntil <> 0 and dmaHolds() then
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
        if dmaUntil <> 0 and dmaHolds() then
            return 0xFF
        end
        return wram[(a & 0x1FFF) + 1]
    end
    if a >= 0xFF00 then
        if ioRead == nil then
            return 0xFF
        end
        if busSync <> nil then
            busSync()
        end
        return ioRead(a)
    end
    if a < 0xA000 then
        if busSync <> nil then
            busSync()
        end
        if vramLocked then
            return 0xFF
        end
        return vram[a - 0x8000 + 1]
    end
    if dmaUntil <> 0 and dmaHolds() then
        return 0xFF
    end
    if a < 0xC000 then
        return cartReadRam(a)
    end
    if busSync <> nil then
        busSync()
    end
    if oamLocked then
        return 0xFF
    end
    if a < 0xFEA0 then
        return oam[a - 0xFE00 + 1]
    end
    return 0
end

func write8(a, v)
    a = a & 0xFFFF
    if a >= 0xFF80 then
        if a == 0xFFFF then
            regIE = v
        else
            hram[a - 0xFF80 + 1] = v
        end
        return
    end
    if a >= 0xFF00 then
        if ioWrite == nil then
            return
        end
        if busSync <> nil then
            busSync()
        end
        ioWrite(a, v)
        return
    end
    if a >= 0x8000 and a < 0xA000 then
        if busSync <> nil then
            busSync()
        end
        if not vramLocked then
            vram[a - 0x8000 + 1] = v
        end
        return
    end
    if dmaUntil <> 0 and dmaHolds() then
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
    if busSync <> nil then
        busSync()
    end
    if a < 0xFEA0 and not oamLocked then
        oam[a - 0xFE00 + 1] = v
    end
end
