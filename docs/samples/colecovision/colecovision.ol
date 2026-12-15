## A ColecoVision in Ollin: the Z80, the TMS9918A video chip, the SN76489 sound chip and the two controllers, running the console's own BIOS (bios.rom) and the
## cartridges of the No-Intro set (library.ol). This file is the screen, the controllers and the sound output; README.md says what the other files are, which ROMs
## it runs and what is verified.

import "session.ol"
import "video.ol"
import "programs.ol"
import "touchpad.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"

const ROM_FILE = "bios.rom"
const MAX_CYCLES_PER_FRAME = 120000     ## what one frame of the host may run: a slower machine plays in slow motion

global biosBytes = nil
global audioOut = nil
global typedKey = nil           ## a keypad key typed on the host's keyboard (* and #, which no key of it holds), pressed for a moment
global typedUntil = 0

const BOOT_SPEED = 16           ## the BIOS shows its title for twelve seconds of a real console: until the cartridge has started (cartEntered) it is run this many times faster


const HOST_DIRS = [["up", 1], ["right", 2], ["down", 4], ["left", 8]]
const HOST_DIGITS = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"]

func keepBios(bytes)
    biosBytes = bytes
    loadBios(bytes)
end

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    startGuarded(func()
        powerOn(biosBytes, file.read(entries[i][2]))
        quickOpen(snapshotName(entries[i]))
        padReset()
    end)
end

## F9: the snapshot is put back, and with it whether the BIOS is still on its title.
func goBack()
    if not quickLoad() then
        return false
    end
    padReset()
    return true
end

func setup()
    setupCanvas("Ollin ColecoVision")
    loadBackdrop("menu.jpg")
    gfx.antialias(false)
    requireFile(ROM_FILE, keepBios)
    onActivate = startProgram
    snapshotSave = quickSave
    snapshotLoad = goBack
    entries = menuEntries()
    chooseTitle("Zaxxon")
    machineReset()
    vidImage = image.create(PIC_W, PIC_H)
    vblankHook = renderTiles
    audioOut = sound.stream(snRate)
    audioOut.start()
    afterRun = func()
        if not cartEntered then
            snDiscard()
        else
            snFeed(audioOut)
        end
    end
end

## Once a frame: the controllers are what the host's keys and the fingers hold together.
func controllersTick()
    var dirs = touchDirs
    for d in HOST_DIRS do
        if hostKeyDown(d[1]) then
            dirs = dirs | d[2]
        end
    end
    padDirs[1] = dirs
    padFire[1] = touchFire or hostKeyDown("space") or hostKeyDown("z")
    padArm[1] = touchArm or hostKeyDown("x")
    var key = touchKey
    for digit in HOST_DIGITS do
        if hostKeyDown(digit) then
            key = digit
        end
    end
    if typedKey <> nil and elapsedTime < typedUntil then
        key = typedKey
    end
    padKey[1] = key
end

func update()
    if not playing() then
        speedReset()
        return
    end
    controllersTick()
    var budget = frameBudget(MAX_CYCLES_PER_FRAME)
    if not cartEntered then
        budget = budget * BOOT_SPEED
    end
    runMachine(budget)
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
        drawProblem("OLLIN COLECOVISION")
        return
    end
    if inMenu then
        drawMenu("OLLIN COLECOVISION")
        return
    end
    gfx.noStroke()
    gfx.fill(shade(0))
    gfx.rect(0, 0, W, H)
    var x, y, w, h, s = pictureRect()
    image.draw(vidImage, x, y, w, h)
    if shownOn and vdpMode <> VDP_MODE_TEXT then
        drawSprites(x, y, s)
    end
    drawPad()
    drawSpeed(W - 4)
    drawNotice(y, Color(1, 0.8, 0.2))
    if not touchSeen and elapsedTime < 8 then
        label("arrows move, space and z fire, x is the other button, 0-9 the keypad (* and # typed); tab is the menu", CX, H - 16, 13, Color(1, 0.5), "center")
    end
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A press: on the menu it may be the start of a scroll, which a release without movement turns into a tap; the program's own buttons act, and the rest is what the fingers hold.
func press(id, x, y)
    if menuPressDown(id, x, y) then
        return
    end
    if menuTap(x, y) then
        return
    end
    var button = padPress(id, x, y)
    if button == "KEYPAD" then
        if firstThisFrame("keypad") then
            keypadOpen = not keypadOpen
        end
    elseif button <> nil then
        shellButton(button)
    end
end

func release(id)
    padRelease(id)
    menuLift(id)
end

func keyboard.pressed(key)
    if not menuKey(key, ["tab"]) then
        snapshotKey(key)
    end
end

## On the menu a letter or a digit goes to the first title that begins with it; in a game a * or a # is the key of the keypad that no key of the keyboard holds.
func keyboard.typed(text)
    if choosing() then
        typeAhead(text)
    elseif playing() and (text == "*" or text == "#") then
        typedKey = text
        typedUntil = elapsedTime + 0.12
    end
end

func mouse.scrolled(x, y, dx, dy)
    menuWheel(dy)
end

func mouse.pressed(x, y)
    press("mouse", x, y)
end

func mouse.moved(x, y)
    padMove("mouse", x, y)
    menuDragTo("mouse", y)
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
    menuDragTo(id, y)
end

func touch.released(id, x, y)
    release(id)
end
