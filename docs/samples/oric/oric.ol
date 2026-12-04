## An Oric Atmos in Ollin: the 6502, the 6522 VIA, the sound chip, the video chip and the keyboard of the 48 KB machine, running the BASIC 1.1 ROM
## (atmos.rom). This file is the screen, the keyboard and the sound output; README.md says what the other files are, which ROM it runs on and what is
## verified.

import "session.ol"
import "programs.ol"
import "../lib/gamekit.ol"
import "../lib/speedmeter.ol"
import "../lib/area.ol"
import "../lib/hidekeys.ol"
import "../lib/choices.ol"

const ROM_FILE = "atmos.rom"
const NOTICE_SECONDS = 3
const MAX_CYCLES_PER_FRAME = 100000 ## what one frame of the host may run: a slower machine plays in slow motion

const COLORS = [Color(0, 0, 0), Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1), Color(1, 0, 1), Color(0, 1, 1), Color(1, 1, 1)]

global romBytes = nil
global problem = nil
global entries = []                 ## the lines of the program menu
global choice = 1
global inMenu = true
global changedAt = -1               ## when the screen last changed between menu and machine (elapsedTime), so that a tap is not taken twice
global audioOut = nil
global vidImage = nil
global touchSeen = false
global notice = ""                 ## a short message over the picture, for NOTICE_SECONDS
global noticeUntil = 0
global holding = {}                 ## finger -> the button it holds

func tryLoadRom()
    if not file.exists(ROM_FILE) then
        problem = "{ROM_FILE} not found"
        return
    end
    try
        romBytes = file.read(ROM_FILE)
        loadRom(romBytes)
    catch e
        problem = e
    end
end

## Starts the entry `i` of the menu from power-on.
func startProgram(i)
    try
        var tape = nil
        if entries[i][4] <> nil then
            tape = savedTape(entries[i][4])
            if tape == nil then
                throw "the program {entries[i][4]} cannot be read"
            end
        elseif entries[i][2] <> "" then
            tape = file.read(entries[i][2])
        end
        powerOn(romBytes, tape)
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

## A CSAVE of the machine is complete: the program is kept, and the menu lists it from now on. A failure to keep it (a full storage) is told, not fatal.
func programSaved(name, bytes)
    try
        saveTape(name, bytes)
        entries = menuEntries()
        notice = "saved {name}"
    catch e
        notice = "could not save {name}"
    end
    noticeUntil = elapsedTime + NOTICE_SECONDS
end

func backToMenu()
    problem = nil
    inMenu = true
    changedAt = elapsedTime
end

func setup()
    gfx.canvas(480, 640, "Ollin Oric")
    gfx.fitArea()
    gfx.antialias(false)
    tryLoadRom()
    entries = menuEntries()
    tapeLibrary = savedTape
    tapeWritten = programSaved
    machineReset()
    audioOut = sound.stream(psgRate)
    audioOut.start()
    vidImage = image.create(SCREEN_W, SCREEN_H)
end

func update()
    if inMenu or problem <> nil then
        speedReset()
        return
    end
    speedBegin(totalCycles)
    try
        runSession(math.min(math.floor(CPU_HZ * deltaTime), MAX_CYCLES_PER_FRAME))
    catch e
        problem = e
        return
    end
    psgFeed(audioOut)
    speedEnd(totalCycles, CPU_HZ)
end

## ── The picture ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

func paintLine(x, y, w, h, colour)
    gfx.fill(COLORS[colour + 1])
    gfx.rect(x, y, w, h)
end

## The controls for a touch screen, under the picture: two rows of keys the system keyboard has not, and the one that raises it.
const ROW1 = [["KBD", ""], ["ESC", "escape"], ["CTRL", "ctrl"], ["DEL", "backspace"], ["RET", "return"], ["MENU", ""]]
const ROW2 = [["<", "left"], ["^", "up"], ["v", "down"], [">", "right"], ["SPACE", "space"], ["CAPS", ""]]
const ROWS = [ROW1, ROW2]

## The height of the area that the keyboard of a phone leaves: the picture and the keys stay above it.
func visibleH()
    if keyboard and keyboard.covered then
        return H * (1 - keyboard.covered())
    end
    return H
end

## The system keyboard is up: it has the letters, so the keys of the strip are put away and the picture takes their room.
func keyboardUp()
    return visibleH() < H
end

func stripHeight()
    return math.clamp(SIZE * 0.1, 40, 56)
end

## The rectangle of button `n` of row `row` (1 or 2): six cells to a row.
func buttonRect(row, n)
    var cell = W / 6
    var h = stripHeight()
    return (n - 1) * cell + 2, H - (3 - row) * h - 4, cell - 4, h - 4
end

func buttonAt(x, y)
    if keyboardUp() or keysCollapsed() then
        return nil
    end
    for row = 1, 2 do
        for n = 1, #ROWS[row] do
            if inRect(x, y, rectOf(buttonRect(row, n))) then
                return ROWS[row][n]
            end
        end
    end
    return nil
end

func drawStrip()
    for row = 1, 2 do
        for n = 1, #ROWS[row] do
            var bx, by, bw, bh = buttonRect(row, n)
            var down = ROWS[row][n][2] <> "" and holding.values().has(ROWS[row][n][2])
            gfx.strokeSize(1)
            gfx.fill(down and Color(0.3) or Color(0.1))
            gfx.stroke(Color(0.5))
            gfx.rect(bx, by, bw, bh, 8)
            gfx.noStroke()
            label(ROWS[row][n][1], bx + bw / 2, by + bh / 2, 15, Color(0.85), "center")
        end
    end
end

## The picture's place: as large as the area above the controls allows, the pixels all the same size, in the middle.
func pictureRect()
    var room = visibleH()
    if touchSeen and not keyboardUp() and not keysCollapsed() then
        room -= 2 * stripHeight() + 10
    end
    var s = math.min(W / SCREEN_W, room / SCREEN_H)
    var w = SCREEN_W * s
    var h = SCREEN_H * s
    return (W - w) / 2, (room - h) / 2, w, h
end

func draw()
    gfx.clear(palette.BLACK)
    if problem <> nil then
        label("OLLIN ORIC", CX, 90, 32, palette.WHITE, "center")
        label("{problem}", CX, 230, 14, palette.RED, "center")
        label("press return or touch the screen for the menu", CX, 280, 14, palette.GRAY, "center")
        return
    end
    if inMenu then
        var hint = "up and down, then return - or touch a line"
        if entries[choice][4] <> nil then
            hint = "delete forgets the saved program"
        end
        drawChoices("OLLIN ORIC", "choose a program", choiceLabels(entries), choice, hint, choiceGroups(entries))
        return
    end
    if ulaDirty() then
        image.beginDraw(vidImage)
        gfx.noStroke()
        ulaRender(paintLine)
        image.endDraw()
    end
    var x, y, w, h = pictureRect()
    image.draw(vidImage, x, y, w, h)
    drawSpeed(x + w - 110)
    if elapsedTime < noticeUntil then
        label(notice, CX, y + 14, 15, Color(1, 0.8, 0.2), "center")
    end
    if touchSeen and not keyboardUp() then
        drawHideKeys()
        if not keysCollapsed() then
            drawStrip()
        end
    elseif elapsedTime < 8 then
        label("type on the keyboard; F2 is the caps lock, tab the program menu", CX, H - 16, 13, Color(1, 0.5), "center")
    end
end

## ── The inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A tap or a click: it chooses an entry of the menu, or leaves an error for the menu. A touch on a single finger comes as a touch and as a click
## both, in the same frame: the second would act on the screen the first has just brought up, so it is ignored.
func tap(x, y)
    if elapsedTime == changedAt then
        return
    end
    if problem <> nil then
        backToMenu()
    elseif inMenu then
        var i = choiceAt(x, y, #entries, choiceGroups(entries))
        if i <> nil then
            choice = i
            startProgram(i)
        end
    end
end

## A press on the machine's screen: a button of the strip holds its key while it is down, the others act; anything else raises the system keyboard.
func press(id, x, y)
    if inMenu or problem <> nil then
        tap(x, y)
        return
    end
    if touchSeen and not keyboardUp() and hideKeysAt(x, y) then
        hideKeysToggle()
        return
    end
    var b = touchSeen and buttonAt(x, y) or nil
    if b == nil then
        if keyboard.show then
            keyboard.show()
        end
        return
    end
    if b[1] == "KBD" then
        keyboard.show()
    elseif b[1] == "MENU" then
        backToMenu()
    elseif b[1] == "CAPS" then
        toggleCaps()
    else
        holding[id] = b[2]
        pressKey(b[2], true)
    end
end

func release(id)
    var name = holding[id]
    if name <> nil then
        pressKey(name, false)
        holding[id] = nil
    end
end

func keyboard.pressed(key)
    if problem <> nil then
        if key == "return" or key == "escape" then
            backToMenu()
        end
    elseif inMenu then
        var moved = moveChoice(key, choice, #entries)
        if moved <> nil then
            choice = moved
        elseif key == "return" or key == "space" then
            startProgram(choice)
        elseif (key == "delete" or key == "backspace") and entries[choice][4] <> nil then
            forgetTape(entries[choice][4])
            entries = menuEntries()
            choice = math.min(choice, #entries)
        end
    elseif key == "tab" then
        backToMenu()
    elseif key == "f2" then
        toggleCaps()
    end
end

func keyboard.typed(text)
    if not inMenu and problem == nil then
        typeText(text)
    end
end

func mouse.pressed(x, y)
    press("mouse", x, y)
end

func mouse.released(x, y)
    release("mouse")
end

func touch.pressed(id, x, y)
    touchSeen = true
    press(id, x, y)
end

func touch.released(id, x, y)
    release(id)
end
