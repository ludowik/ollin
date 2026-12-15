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

global audioOut = nil
global heldOver = {}            ## key -> whether it was down when the game began and has not been let go since
global menuDrag = nil           ## a finger or the mouse down on the menu: {id, x, y (where it went down), scroll (how far the list had gone), moved}

const BOOT_MAX_DT = 0.05        ## the boot picture's clock does not jump by more than this in an image (a slow load must not end it, or pour its chime into the stream at once)
const DRAG_MIN = 8              ## a press that moves by less than this many pixels is a tap
const WHEEL_STEP = 60

## What the host's keys hold: [key, button].
const HOST_KEYS = [["right", PAD_RIGHT], ["left", PAD_LEFT], ["up", PAD_UP], ["down", PAD_DOWN], ["x", PAD_A], ["z", PAD_B], ["backspace", PAD_SELECT], ["return", PAD_START]]

## Starts the entry `i` of the menu from power-on, or turns the setting over when it is the setting.
func startProgram(i)
    if isSetting(entries[i]) then
        entries[i][1] = toggleBootSetting()
        return
    end
    try
        powerOn(file.read(entries[i][2]), snapshotName(entries[i]))
        padReset()
        machineButtons(0)
        ignoreHeldKeys()
        bootSkip()
        if bootWanted() then
            bootStart()
        end
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

## F9: the snapshot is put back.
func goBack()
    if not quickLoad() then
        return false
    end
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
    entries = menuEntries()
    choice = 1
    for i = 1, #entries do
        if entries[i][1] == "Tetris" then
            choice = i
            break
        end
    end
    vidImage = image.create(PIC_W, PIC_H)
    renderBlank()
    audioOut = sound.stream(APU_RATE)
    audioOut.start()
    afterRun = func()
        machineAudio(audioOut)
    end
end

func hostDown(name)
    return keyboard and keyboard.isDown and keyboard.isDown(name)
end

## The keys that are down now are not the game's until they have been let go: the one that started the cartridge or ended the boot picture is still down when the game begins.
func ignoreHeldKeys()
    for k in HOST_KEYS do
        heldOver[k[1]] = hostDown(k[1])
    end
end

## Once a frame: the buttons are what the host's keys and the fingers hold together. Opposite directions cannot be held on the console, and the game does not get them.
func buttonsTick()
    var mask = touchMask
    for k in HOST_KEYS do
        if not hostDown(k[1]) then
            heldOver[k[1]] = false
        elseif not heldOver[k[1]] then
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
    if bootShowing() then
        bootTick(math.min(deltaTime, BOOT_MAX_DT), audioOut)
        if not bootShowing() then
            ignoreHeldKeys()
        end
        return
    end
    buttonsTick()
    runMachine(frameBudget(MAX_CYCLES_PER_FRAME))
    keepRam(deltaTime)
end

## The picture's place: with the controls of a touch screen, where they leave it; otherwise as large as the area allows, in the middle.
func pictureRect()
    if touchSeen then
        var p = padLayout().pic
        return p.x, p.y, p.w, p.h, p.s
    end
    var room = visibleH()
    var s = math.min(W / PIC_W, room / PIC_H)
    return (W - PIC_W * s) / 2, (room - PIC_H * s) / 2, PIC_W * s, PIC_H * s, s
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
    drawPad()
    drawSpeed(W - 4)
    drawNotice(y, Color(1, 0.8, 0.2))
    if not touchSeen and elapsedTime < 8 then
        label("arrows move, x is A, z is B, return is start, backspace is select; tab is the menu", CX, H - 16, 13, Color(1, 0.5), "center")
    end
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A press: on the menu it may be the start of a scroll, which a release without movement turns into a tap; the boot picture is skipped; the program's own buttons act, and
## the rest is what the fingers hold.
func press(id, x, y)
    if inMenu and problem == nil then
        if elapsedTime <> changedAt then
            menuDrag = {id: id, x: x, y: y, scroll: choiceScroll, moved: false}
        end
        return
    end
    if menuTap(x, y) then
        return
    end
    if bootShowing() then
        var hit = nil
        if touchSeen then
            hit = padHit(x, y)
        end
        if hit <> nil and hit[1] == "strip" and STRIP_MASK[hit[2]] == nil then
            shellButton(hit[2])
        else
            bootSkip()
            ignoreHeldKeys()
        end
        return
    end
    var button = padPress(id, x, y)
    if button <> nil then
        shellButton(button)
    end
end

func dragMenu(id, y)
    if menuDrag <> nil and menuDrag.id == id then
        var dy = y - menuDrag.y
        if math.abs(dy) > DRAG_MIN then
            menuDrag.moved = true
        end
        if menuDrag.moved then
            choiceScroll = menuDrag.scroll
            menuScroll(-dy)
        end
    end
end

func release(id)
    padRelease(id)
    if menuDrag <> nil and menuDrag.id == id then
        var drag = menuDrag
        menuDrag = nil
        if not drag.moved then
            menuTap(drag.x, drag.y)
        end
    end
end

func keyboard.pressed(key)
    if bootShowing() and playing() and key <> "tab" and key <> "f8" and key <> "f9" then
        bootSkip()
        ignoreHeldKeys()
        return
    end
    if not menuKey(key, ["tab"]) then
        snapshotKey(key)
    end
end

## On the menu a letter or a digit goes to the first title that begins with it.
func keyboard.typed(text)
    if choosing() then
        var wanted = text.lower()
        for i = 1, #entries do
            if entries[i][1].lower().startsWith(wanted) then
                choice = i
                break
            end
        end
    end
end

func mouse.scrolled(x, y, dx, dy)
    if inMenu then
        menuScroll(-dy * WHEEL_STEP)
    end
end

func mouse.pressed(x, y)
    press("mouse", x, y)
end

func mouse.moved(x, y)
    padMove("mouse", x, y)
    dragMenu("mouse", y)
end

func mouse.released(x, y)
    release("mouse")
end

func touch.pressed(id, x, y)
    touchSeen = true
    press(id, x, y)
end

func touch.moved(id, x, y)
    padMove(id, x, y)
    dragMenu(id, y)
end

func touch.released(id, x, y)
    release(id)
end
