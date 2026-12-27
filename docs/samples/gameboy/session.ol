## A session of the machine, as the program runs it and without anything on the screen: power-on with a cartridge, the picture drawn when a frame is complete, the cartridge's RAM
## kept in the store, and a snapshot at any moment. gameboy.ol puts a screen on top of this; the tests run it as it is.

import "machine.ol"
import "video.ol"
import "../lib/quicksave.ol"
import "../lib/bytes.ol"

const CPU_HZ = 4194304
const SAVE_EVERY = 2            ## seconds between two keepings of a cartridge's RAM that is being written

global totalCycles = 0
global saveName = ""            ## the cartridge in the console: its RAM is kept in the store under this name, and its snapshot too
global saveWait = 0.0
global keptRam = nil            ## the cartridge's RAM as the store has it, nil for none
global shownLit = false         ## the picture in the image is a drawn one (the screen was on)

func saveKey()
    return "save " + saveName
end

## What the game saved in the cartridge, or nil when the store holds nothing that can be trusted.
func keptSave()
    return trusted(data.get(saveKey()), cartSavedValid)
end

## The console is switched on with the cartridge `cart` (the bytes of its file) called `name`, through its boot ROM or not: what its RAM kept last time is put back.
func powerOn(cart, name, boot = false)
    flushRam()
    machineReset(cart, boot)
    totalCycles = clockT
    saveName = name
    saveWait = 0.0
    shownLit = false
    renderLcd()
    keptRam = nil
    if cartBattery then
        var saved = keptSave()
        if saved <> nil then
            cartRestoreSaved(saved)
            keptRam = saved.ram
        end
    end
end

## The player does not wait for the end of the boot ROM.
func skipBoot()
    machineSkipBoot()
    totalCycles = clockT
end

func showFrame()
    renderLcd()
    shownLit = true
end

## One image of the host: the machine runs `budget` T-states and the picture is drawn at the end of each frame it completes; a screen that has gone off goes light.
func runSession(budget)
    machineRunShowing(budget, showFrame)
    if not ppuOn and shownLit then
        renderLcd()
        shownLit = false
    end
    totalCycles = clockT
end

## The cartridge's RAM is kept if it has been written to since it was last kept: a game's save routine writes it over several frames, so it is also kept when the player leaves the game.
func flushRam()
    if cartBattery and cartRamDirty and saveName <> "" then
        var saved = cartSaved()
        data.set(saveKey(), saved)
        keptRam = saved.ram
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

## What a snapshot (lib/quicksave.ol) is made of: the console, with the cartridge's RAM, so that a store that later differs from that RAM is a save the game made after it.
func sessionState()
    flushRam()
    return machineState()
end

func sessionStateValid(state)
    return machineStateValid(state)
end

func sessionRestore(state)
    machineRestore(state)
    totalCycles = clockT
end

## Whether the store holds what the game saved in its cartridge.
func hasGameSave()
    return keptRam <> nil
end

## Whether the game has saved since its last snapshot. The RAM is compared and not a date: going back to a snapshot keeps its RAM again, with a later date.
## A game that uses this RAM to work in (Super Mario Land 2, Pokemon) changes it all the time, and so seems to have saved: the player is asked which to go on from.
func savedSinceQuick()
    var last = latestState()
    if keptRam == nil or last == nil then
        return false
    end
    return not holdsAt(last.cart.ram, 1, keptRam)
end
