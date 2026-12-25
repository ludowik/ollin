## A session of the Game Boy without a screen (gameboy/session.ol): power-on, a frame at a time, the cartridge's RAM kept in the store and put back, and a snapshot.

import "session.ol"
import "programs.ol"
import "roms_testlib.ol"

## A cartridge of 32 KB with 8 KB of battery RAM (MBC1) whose program writes 0x5A to the first byte of the RAM and then waits.
func ramCart()
    var r = blankRom()
    put(r, 0x100, [0xC3, 0x50, 0x01])
    put(r, 0x150, [0x3E, 0x0A, 0xEA, 0x00, 0x00, 0x3E, 0x5A, 0xEA, 0x00, 0xA0, 0x18, 0xFE])       ## LD A,0A; LD (0000),A; LD A,5A; LD (A000),A; JR $
    r[0x148] = 0x03                 ## the type, at 0147: MBC1 with RAM and a battery
    r[0x14A] = 0x02                 ## the RAM size, at 0149: 8 KB
    return r
end

data.delete("save ram test")
powerOn(ramCart(), "ram test")
check("a power-on puts the clock back to the start", totalCycles, 0)
runSession(FRAME_T)
check("a frame is run for at least what was asked", totalCycles >= FRAME_T, true)
check("and the program wrote to the cartridge's RAM", cartRam[1], 0x5A)
check("nothing is kept before the keeping is asked for", data.get("save ram test"), nil)
keepRam(0.1)
check("the RAM is kept when it has been written", data.get("save ram test") <> nil, true)
check("and the dirty mark is cleared", cartRamDirty, false)

powerOn(ramCart(), "ram test")
check("the next power-on of the same cartridge has the RAM back", cartRam[1], 0x5A)
data.delete("save ram test")
powerOn(ramCart(), "ram test")
check("a cartridge that was never kept starts with empty RAM", cartRam[1], 0)

## A game that writes its RAM over several frames, and the player leaves: what was written after the last keeping is kept too.
data.delete("save ram test")
powerOn(ramCart(), "ram test")
runSession(FRAME_T)
keepRam(0.016)
cartWriteRam(0xA001, 0x77)
keepRam(0.016)
check("a write inside the waiting time is not kept yet", data.get("save ram test").ram[2], 0)
powerOn(ramCart(), "other")
check("what one cartridge has saved is not another's", keptRam, nil)
powerOn(ramCart(), "ram test")
check("but it is when another cartridge is started", cartRam[2], 0x77)

## RAM without a battery is not kept.
func plainRamCart()
    var r = ramCart()
    r[0x148] = 0x02
    return r
end
data.delete("save plain test")
powerOn(plainRamCart(), "plain test")
runSession(FRAME_T)
check("the program wrote to RAM without a battery", cartRam[1], 0x5A)
keepRam(3)
check("and it is not kept", data.get("save plain test"), nil)
data.delete("save ram test")
data.delete("save other")

## ── A snapshot ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────
data.delete("snapshot ram test")
powerOn(ramCart(), "ram test")
runSession(FRAME_T)
quickOpen("ram test")
check("there is no snapshot yet", hasQuick(), false)
check("so going back to one says so", quickLoad(), false)
quickSave()
var at = clockT
runSession(FRAME_T)
check("the snapshot is a moment of the machine", clockT > at, true)
check("it is there to go back to", hasQuick(), true)
check("and going back to it works", quickLoad(), true)
check("the clock is back at the snapshot's", clockT, at)
check("and the speed meter's count with it", totalCycles, at)

## The game's own save against the snapshot, when the cartridge is started again.
powerOn(ramCart(), "ram test")
check("a game has not saved since its snapshot", savedSinceQuick(), false)
quickLoad()
cartWriteRam(0xA001, 0x33)
powerOn(ramCart(), "ram test")
check("one that has saved since is told from it", savedSinceQuick(), true)
check("the game has a save of its own", hasGameSave(), true)
check("and has its save", cartRam[2], 0x33)
quickLoad()
powerOn(ramCart(), "ram test")
check("going back to the snapshot all the same makes it the last one again", savedSinceQuick(), false)
quickLoad()
cartWriteRam(0xA001, 0x44)
quickSave()
check("a snapshot keeps the RAM with it", data.get("save ram test").ram[2], 0x44)
data.delete("save ram test")
cartRamDirty = false
powerOn(ramCart(), "ram test")
check("a store with no save has nothing to lose", [savedSinceQuick(), hasGameSave()].join(","), "false,false")
quickForget()
check("nor has a cartridge without a snapshot", savedSinceQuick(), false)
cartRamDirty = false

## ── The setting ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────
data.delete(BOOT_SETTING_KEY)
check("the boot picture is on unless it was turned off", bootWanted(), true)
check("the setting is the last line of the menu", menuEntries()[#menuEntries()][3], SETTINGS_GROUP)
check("and says so", menuEntries()[#menuEntries()][1], "Boot picture: on")
check("a line of the library is a cartridge", isSetting(LIBRARY[1]), false)
check("turning the setting over says what it is now", toggleBootSetting(), "Boot picture: off")
check("and it is kept", bootWanted(), false)
check("turned over again, it is back", toggleBootSetting(), "Boot picture: on")
data.delete(BOOT_SETTING_KEY)
check("a snapshot is kept under the file of the cartridge", entryKey(LIBRARY[1]), LIBRARY[1][2])

print("gameboy session: ALL GREEN")
