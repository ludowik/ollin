## A Vectrex console in Ollin, work in progress: this file is the screen, the keyboard and the sound output; README.md says what the
## other files are, which ROMs it runs on and what is verified.

import "bus.ol"
import "machine.ol"
import "beam.ol"
import "controls.ol"
import "../lib/psg.ol"
import "touchpad.ol"
import "cartridges.ol"
import "../lib/gamekit.ol"

const BIOS_FILE = "bios.bin"

global audioOut = nil          ## the stream the chip's samples go to
global biosLoaded = false
global problem = nil
global entries = []            ## the lines of the cartridge menu
global choice = 1              ## the line the menu stands on
global inMenu = true
global changedAt = -1          ## when the screen last changed between menu and game (elapsedTime), so that a tap is not taken twice

## Loads the file `name` through `loader` when it exists; true when something was loaded.
func tryLoad(name, loader)
    if not file.exists(name) then
        return false
    end
    try
        loader(file.read(name))
    catch e
        problem = e
        return false
    end
    return true
end

## The console runs once it has its system ROM, a cartridge has been chosen and nothing has gone wrong.
func running()
    return biosLoaded and problem == nil and not inMenu
end

## Puts a cartridge in the slot and starts the console from power-on.
func startCartridge(i)
    try
        insertCartridge(entries[i])
        machineReset()
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

## Back to the menu, whatever the console was doing: an error does not keep the player from choosing again.
func backToMenu()
    problem = nil
    inMenu = true
    changedAt = elapsedTime
end

const CPU_HZ = 1500000
const SPEAKER_CUT_HZ = 90       ## 1 / (2 pi * 8 ohms * 220 uF), the capacitor of the power board that couples the speaker
const PERSISTENCE = 30000       ## cycles a line stays lit: one frame of the console's 50 Hz
const MAX_CYCLES_PER_FRAME = 100000

func setup()
    gfx.canvas(480, 640, "Ollin Vectrex")
    gfx.fitArea()
    biosLoaded = tryLoad(BIOS_FILE, loadBios)
    entries = cartridgeMenu()
    psgSetClock(CPU_HZ, SPEAKER_CUT_HZ)
    audioOut = sound.stream(psgRate)
    audioOut.start()
end

## Joystick 1 from the keyboard (the arrows, and A S D F for the four buttons) and from the touch pad: what the keyboard says wins on
## an axis it moves, a button is down if either holds it.
const BUTTON_KEYS = ["a", "s", "d", "f"]

func readControls()
    var x = 0
    var y = 0
    if keyboard.isDown("left") then
        x -= 128
    end
    if keyboard.isDown("right") then
        x += 127
    end
    if keyboard.isDown("down") then
        y -= 128
    end
    if keyboard.isDown("up") then
        y += 127
    end
    joystick(1, x <> 0 and x or stickX(), y <> 0 and y or stickY())
    for i = 1, #BUTTON_KEYS do
        button(1, i, keyboard.isDown(BUTTON_KEYS[i]) or buttonHeld(i))
    end
end

## The menu: one button a cartridge, standing in the upper part of the area; while a game runs, a small MENU button in a corner, which is
## shown once the screen has been touched (the keyboard has M).
func entryRect(i)
    var w = math.min(W - 40, 420)
    return (W - w) / 2, H * 0.32 + (i - 1) * 68, w, 54
end

func menuButtonRect()
    return W - 78, 10, 68, 32
end

func inRect(x, y, rx, ry, rw, rh)
    return x >= rx and x <= rx + rw and y >= ry and y <= ry + rh
end

func entryAt(x, y)
    for i = 1, #entries do
        if inRect(x, y, entryRect(i)) then
            return i
        end
    end
    return nil
end

func onMenuButton(x, y)
    return touchSeen and inRect(x, y, menuButtonRect())
end

## A tap or a click: it chooses an entry of the menu, or leaves a game or an error for the menu. A touch on a single finger comes as a touch
## and as a click both, in the same frame: the second would act on the screen the first has just brought up, so it is ignored.
func tap(x, y)
    if elapsedTime == changedAt then
        return
    end
    if problem <> nil then
        backToMenu()
    elseif inMenu then
        var i = entryAt(x, y)
        if i <> nil then
            choice = i
            startCartridge(i)
        end
    elseif onMenuButton(x, y) then
        backToMenu()
    end
end

func mouse.pressed(x, y)
    tap(x, y)
end

func keyboard.pressed(key)
    if problem <> nil then
        if key == "m" or key == "escape" or key == "return" then
            backToMenu()
        end
    elseif inMenu then
        if key == "up" then
            choice = math.max(1, choice - 1)
        elseif key == "down" then
            choice = math.min(#entries, choice + 1)
        elseif key == "return" or key == "space" then
            startCartridge(choice)
        end
    elseif key == "m" or key == "escape" then
        backToMenu()
    end
end

func touch.pressed(id, x, y)
    touchSeen = true
    if inMenu or problem <> nil or onMenuButton(x, y) then
        tap(x, y)
    else
        padPressed(id, x, y)
    end
end

func touch.moved(id, x, y)
    padMoved(id, x, y)
end

func touch.released(id, x, y)
    padReleased(id)
end

## The samples are queued only once the device plays, and only while the queue is short: before the first gesture of a browser nobody reads
## it, and what piled up would play late for good, the queue staying as long as it was when playing began.
const MAX_QUEUED_SECONDS = 0.25

func sendSound()
    if audio.isReady() and audioOut.queued() < psgRate * MAX_QUEUED_SECONDS then
        audioOut.write(psgTake())
    else
        psgDiscard()
    end
end

func update()
    if not running() then
        return
    end
    readControls()
    try
        cpuRun(math.min(math.floor(CPU_HZ * deltaTime), MAX_CYCLES_PER_FRAME))
    catch e
        problem = e
    end
    psgRun(totalCycles)
    sendSound()
    beamForget(PERSISTENCE)
end

## The picture's place: the largest 33 x 41 rectangle the area holds, centred, or at the top while the touch controls need the room below.
func screenRect()
    var w = math.min(W, H * SCREEN_W / SCREEN_H)
    var h = w * SCREEN_H / SCREEN_W
    var y = (H - h) / 2
    if touchSeen and H - h >= 150 then
        y = 0
    end
    return (W - w) / 2, y, w, h
end

## One grey for each brightness a line can have (1 to 127), built once: a colour is an object, and a frame draws hundreds of lines.
global lineColors = []
for b = 0, 127 do
    lineColors.push(Color(b / 127))
end

func drawBeam()
    var left, top, w, h = screenRect()
    var k = w / SCREEN_W
    var cx = left + w / 2
    var cy = top + h / 2
    gfx.strokeSize(2)
    for ln in beamLines do
        gfx.stroke(lineColors[ln[5] + 1])
        gfx.line(cx + ln[1] * k, cy - ln[2] * k, cx + ln[3] * k, cy - ln[4] * k)
    end
end

func drawMenu()
    label("OLLIN VECTREX", CX, H * 0.14, 32, palette.WHITE, "center")
    label("choose a cartridge", CX, H * 0.14 + 40, 16, palette.GRAY, "center")
    for i = 1, #entries do
        var x, y, w, h = entryRect(i)
        var on = i == choice
        gfx.strokeSize(2)
        gfx.fill(on and Color(0.22) or Color(0.08))
        gfx.stroke(on and palette.WHITE or Color(0.5))
        gfx.rect(x, y, w, h, 12)
        gfx.noStroke()
        label(entries[i][1], x + w / 2, y + h / 2, 22, on and palette.WHITE or Color(0.75), "center")
    end
    label("up and down, then return - or touch a line", CX, H - 24, 13, Color(1, 0.5), "center")
end

func draw()
    gfx.clear(palette.BLACK)
    if running() then
        drawBeam()
        drawPad()
        if touchSeen then
            var x, y, w, h = menuButtonRect()
            gfx.strokeSize(1)
            gfx.fill(Color(0.08))
            gfx.stroke(Color(0.5))
            gfx.rect(x, y, w, h, 8)
            gfx.noStroke()
            label("MENU", x + w / 2, y + h / 2, 14, Color(0.75), "center")
        elseif elapsedTime < 8 then
            label("arrows and A S D F, or touch the screen; M is the menu", CX, H - 16, 13, Color(1, 0.5), "center")
        end
        return
    end
    if biosLoaded and problem == nil then
        drawMenu()
        return
    end
    label("OLLIN VECTREX", CX, 90, 32, palette.WHITE, "center")
    label("system ROM ({BIOS_FILE}): {biosLoaded and "loaded" or "not found"}", CX, 230, 18, biosLoaded and palette.GREEN or palette.ORANGE, "center")
    if problem <> nil then
        label("{problem}", CX, 330, 14, palette.RED, "center")
        label("press M or touch the screen for the menu", CX, 380, 14, palette.GRAY, "center")
    end
end
