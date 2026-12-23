## A session of the machine, as the program runs it and without anything on the screen: power-on with a cartridge, the picture drawn when a frame is complete, the cartridge's RAM
## kept in the store, and a snapshot at any moment. gameboy.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "video.ol"
import "../lib/quicksave.ol"
import "../lib/keep.ol"

const CPU_HZ = 4194304
const SAVE_EVERY = 2            ## seconds between two keepings of a cartridge's RAM that is being written

global totalCycles = 0
global saveName = ""            ## the cartridge in the console: its RAM is kept in the store under this name, and its snapshot too
global saveWait = 0.0
global shownLit = false         ## the picture in the image is a drawn one (the screen was on)

func saveKey()
    return "save " + saveName
end

## What the game saved in the cartridge, or nil when the store holds nothing that can be trusted.
func keptSave()
    return trusted(data.get(saveKey()), cartSavedValid)
end

## The console is switched on with the cartridge `cart` (the bytes of its file) called `name`: what its RAM kept last time is put back.
func powerOn(cart, name)
    flushRam()
    machineReset(cart)
    totalCycles = clockT
    saveName = name
    saveWait = 0.0
    shownLit = false
    renderBlank()
    quickOpen(name)
    if cartBattery then
        var saved = keptSave()
        if saved <> nil then
            cartRestoreSaved(saved)
        end
    end
end

func showFrame()
    renderLcd()
    shownLit = true
end

## One image of the host: the machine runs `budget` T-states and the picture is drawn at the end of each frame it completes; a screen that has gone off goes light.
func runSession(budget)
    machineRunShowing(budget, showFrame)
    if not ppuOn and shownLit then
        renderBlank()
        shownLit = false
    end
    totalCycles = clockT
end

## The cartridge's RAM is kept if it has been written to since it was last kept: a game's save routine writes it over several frames, so it is also kept when the player leaves the game.
func flushRam()
    if cartBattery and cartRamDirty and saveName <> "" then
        data.set(saveKey(), cartSaved())
        cartRamDirty = false
        saveWait = SAVE_EVERY
    end
end

## Once an image of the host, `dt` seconds long: the cartridge's RAM is kept when it has been written to, at most once in SAVE_EVERY seconds.
func keepRam(dt)
    saveWait = math.max(0, saveWait - dt)
    if saveWait <= 0 then
        flushRam()
    end
end

## ── A snapshot at any moment ─────────────────────────────────────────────────────────────────────────────────────────────────────
## `quickSave` keeps the console as it is and `quickLoad` puts it back, on the cartridge that is plugged in (the snapshot is of the console, and is kept under the name of
## the game: lib/quicksave.ol). A snapshot read from the store is only trusted when `machineStateValid` accepts it.
## The cartridge's RAM is kept with it, so that a store that later differs from the snapshot's RAM is a save the game made after it.
func quickSave()
    quickKeep(machineState())
    flushRam()
end

func hasQuick()
    return quickHas(machineStateValid)
end

## Whether the game has saved since the snapshot. The RAM is compared and not a date: going back to a snapshot keeps its RAM again, with a later date.
func savedSinceQuick()
    if not cartBattery or not hasQuick() then
        return false
    end
    var saved = keptSave()
    if saved == nil then
        return false
    end
    var ram = quick.cart.ram
    for i, v in saved.ram do
        if v <> ram[i] then
            return true
        end
    end
    return false
end

## Returns whether there was a snapshot to go back to.
func quickLoad()
    if not hasQuick() then
        return false
    end
    machineRestore(quick)
    totalCycles = clockT
    return true
end
