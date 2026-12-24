## A Game Boy in Ollin: the SM83 processor, the picture chip, the sound chip, the timers and the cartridges' circuits, running the games of a choice of the No-Intro set (library.ol)
## behind a boot picture of its own. This file is the screen, the keys and the sound output; README.md says what the other files are, what is checked and what is not.

import "session.ol"
import "boot.ol"
import "programs.ol"
import "touchpad.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"

const MAX_CYCLES_PER_FRAME = 140000     ## what one frame of the host may run (two frames of the console): a slower machine plays in slow motion
const FAST_RATE = 4             ## fast forward: the machine runs this many times as fast as the real one, and without sound

global audioOut = nil
const BOOT_MAX_DT = 0.05        ## the boot picture's clock does not jump by more than this in an image (a slow load must not end it, or pour its chime into the stream at once)

## What the host's keys hold: [key, button].
const HOST_KEYS = [["right", PAD_RIGHT], ["left", PAD_LEFT], ["up", PAD_UP], ["down", PAD_DOWN], ["c", PAD_A], ["x", PAD_B], ["backspace", PAD_SELECT], ["return", PAD_START]]

## The keys the player holds: those of the buttons, and the one of fast forward.
const HOST_KEY_NAMES = ["right", "left", "up", "down", "c", "x", "backspace", "return", "f"]

global fast = false             ## fast forward is on: a finger on its button or its key held

## Starts the entry `i` of the menu from power-on, or turns the setting over when it is the setting.
func startProgram(i)
    if isSetting(entries[i]) then
        entries[i][1] = toggleBootSetting()
        return
    end
    startGuarded(func()
        powerOn(file.read(entries[i][2]), snapshotName(entries[i]))
        padReset()
        machineButtons(0)
        paused = false
        skipBoot()
        if bootWanted() then
            bootStart()
        end
    end)
end

## The cartridge that is in goes through power-on again: what it kept in its RAM is kept, the rest begins anew. Not the shell's startEntry, which would go
## back to the snapshot.
func restart()
    startProgram(choice)
    showNotice("started over")
end

func togglePause()
    paused = not paused
end

## The buttons of the screen that are not the console's: the shell's (menu, snapshots) and the program's own.
func programButton(name)
    if not firstThisFrame(name) or shellButton(name) then
        return
    end
    if name == "PAUSE" then
        togglePause()
    elseif name == "RESET" then
        restart()
    end
end

## Once the machine runs, the first letter of a button of the program's row acts as the button does; whether `key` was one of them. Fast forward is not: it is held (buttonsTick).
func buttonKey(key)
    for name in UPPER do
        if name <> "FAST" and name.lower().startsWith(key) then
            programButton(name)
            return true
        end
    end
    return false
end

## F9, and the start of a cartridge that has a snapshot: the snapshot is put back.
func goBack()
    if not quickLoad() then
        return false
    end
    paused = false
    padReset()
    bootSkip()
    return true
end

func setup()
    setupCanvas("Ollin Game Boy")
    loadBackdrop("menu.jpg")
    gfx.antialias(false)
    onActivate = startProgram
    snapshotSave = quickSave
    snapshotLoad = goBack
    snapshotOutdated = savedSinceQuick
    saveLabel = SAVE_BUTTON
    loadLabel = LOAD_BUTTON
    entries = menuEntries()
    choice = 1
    chooseTitle("Tetris")
    vidImage = image.create(PIC_W, PIC_H)
    renderBlank()
    audioOut = sound.stream(APU_RATE)
    audioOut.start()
    afterRun = func()
        if fast then
            machineSilence()
        else
            machineAudio(audioOut)
        end
    end
end

## The keys that are down now are not the game's until they have been let go: the one that started the cartridge or ended the boot picture is still down when the game begins.
func ignoreHeldKeys()
    holdOffKeys(HOST_KEY_NAMES)
end

## The boot picture ends (or never began) and the game begins, with the keys that are down not yet its own.
func skipBoot()
    bootSkip()
    ignoreHeldKeys()
end

## Once a frame: the buttons are what the host's keys and the fingers hold together, and fast forward is on while its button or its key is down. Opposite directions cannot be held
## on the console, and the game does not get them.
func buttonsTick()
    fast = touchFast or hostKeyHeld("f")
    var mask = touchMask
    for k in HOST_KEYS do
        if hostKeyHeld(k[1]) then
            mask = mask | k[2]
        end
    end
    if (mask & (PAD_LEFT | PAD_RIGHT)) == (PAD_LEFT | PAD_RIGHT) then
        mask = mask & ~(PAD_LEFT | PAD_RIGHT)
    end
    if (mask & (PAD_UP | PAD_DOWN)) == (PAD_UP | PAD_DOWN) then
        mask = mask & ~(PAD_UP | PAD_DOWN)
    end
    machineButtons(mask)
end

func update()
    if not playing() then
        flushRam()
        speedReset()
        return
    end
    if paused then
        return
    end
    if bootShowing() then
        bootTick(math.min(deltaTime, BOOT_MAX_DT), audioOut)
        if not bootShowing() then
            ignoreHeldKeys()
        end
        return
    end
    buttonsTick()
    runMachine(frameBudget(MAX_CYCLES_PER_FRAME, fast and FAST_RATE or 1))
    if fast then
        speedReset()
    end
    keepRam(deltaTime)
end

## The picture's place: with the controls of a touch screen, where they leave it; otherwise as large as the area allows, in the middle.
func pictureRect()
    if touchSeen then
        var p = padLayout().pic
        return p.x, p.y, p.w, p.h, p.s
    end
    return fitPicture(PIC_W, PIC_H, visibleH())
end

func draw()
    gfx.clear(palette.BLACK)
    if problem <> nil then
        drawProblem("OLLIN GAME BOY")
        return
    end
    if inMenu then
        drawMenu("OLLIN GAME BOY")
        return
    end
    var x, y, w, h, s = pictureRect()
    if bootShowing() then
        drawBoot(x, y, s)
    else
        image.draw(vidImage, x, y, w, h)
    end
    if paused then
        labelOnGround("PAUSED", x + w / 2, y + h / 2, 22, Color(1), "center")
    end
    drawPad()
    drawOverPicture(y)
    if not touchSeen then
        drawHelp("arrows move; c is A; x is B; return is start; backspace is select; m is the menu; s keeps a snapshot; l goes back to it; p pauses; r starts over; f held goes fast")
    end
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A press the menu did not take: the boot picture is skipped; the program's own buttons act, and the rest is what the fingers hold.
func press(id, x, y)
    if menuTap(x, y) then
        return
    end
    if bootShowing() then
        var hit = nil
        if touchSeen then
            hit = padHit(x, y)
        end
        if hit <> nil and hit[1] == "strip" and STRIP_MASK[hit[2]] == nil then
            programButton(hit[2])
        else
            skipBoot()
        end
        return
    end
    var button = padPress(id, x, y)
    if button <> nil then
        programButton(button)
    end
end

func release(id)
    padRelease(id)
end

global lettersForMenu = true    ## the last key went down on the menu: the letter that has just brought it up, and goes on repeating while it is held, does not choose a title

func keyboard.pressed(key)
    lettersForMenu = choosing()
    if playing() and buttonKey(key) then
        return
    end
    if bootShowing() and playing() and key <> "tab" and key <> "f8" and key <> "f9" then
        skipBoot()
        return
    end
    if not menuKey(key, ["tab"]) then
        snapshotKey(key)
    end
end

## On the menu a letter or a digit goes to the first title that begins with it.
func keyboard.typed(text)
    if choosing() and lettersForMenu then
        typeAhead(text)
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, release, padMove)
