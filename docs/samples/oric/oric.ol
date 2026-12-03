## An Oric Atmos in Ollin: the 6502, the 6522 VIA, the sound chip, the video chip and the keyboard of the 48 KB machine, running the BASIC 1.1 ROM
## (atmos.rom). This file is the screen, the keyboard and the sound output; README.md says what the other files are, which ROM it runs on and what is
## verified.

import "machine.ol"
import "ula.ol"
import "keys.ol"
import "tape.ol"
import "programs.ol"
import "../lib/gamekit.ol"
import "../lib/choices.ol"

const ROM_FILE = "atmos.rom"
const FRAME_CYCLES = 20000          ## 50 images a second
const MAX_CYCLES_PER_FRAME = 100000 ## what one frame of the host may run: a slower machine plays in slow motion
const TURBO_CYCLES = 300000         ## while the machine boots, which takes 2.5 million cycles, it runs faster than it would
const BOOT_LIMIT = 4000000
const LOAD_DELAY = 40               ## host frames between the end of a tape and the RUN typed for it

const COLORS = [Color(0, 0, 0), Color(1, 0, 0), Color(0, 1, 0), Color(1, 1, 0), Color(0, 0, 1), Color(1, 0, 1), Color(0, 1, 1), Color(1, 1, 1)]

global romBytes = nil
global problem = nil
global entries = []                 ## the lines of the program menu
global choice = 1
global inMenu = true
global changedAt = -1               ## when the screen last changed between menu and machine (elapsedTime), so that a tap is not taken twice
global audioOut = nil
global vidImage = nil
global frameClock = 0               ## emulated cycles since the last image
global booting = false
global autoText = nil               ## what is typed once the machine is at its prompt
global runAfter = false             ## a BASIC program that does not start by itself: RUN when the tape is loaded
global runDelay = 0
global touchSeen = false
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
        tapeEject()
        loadRom(romBytes)
        machineReset()
        videoWrite = ulaWrite
        ulaReset()
        keysReset()
        frameClock = 0
        autoText = nil
        runAfter = false
        runDelay = 0
        booting = true
        var entry = entries[i]
        if entry[2] <> "" then
            var bytes = file.read(entry[2])
            var info = tapeInfo(bytes)
            tapeInsert(bytes)
            autoText = "CLOAD" + string.fromCode(34) + string.fromCode(34) + string.fromCode(10)
            runAfter = info <> nil and info[1] == TYPE_BASIC and info[2] == AUTO_NONE
        end
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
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
    entries = programMenu()
    machineReset()
    audioOut = sound.stream(psgRate)
    audioOut.start()
    vidImage = image.create(SCREEN_W, SCREEN_H)
end

## The prompt is on the screen: the text of its fourth row begins with READY when it has booted (the line above it is the memory the machine reports).
func atPrompt()
    for row = 1, 27 do
        if mem[0xBB80 + row * 40 + 2 + 1] == 0x52 and mem[0xBB80 + row * 40 + 3 + 1] == 0x65 and mem[0xBB80 + row * 40 + 4 + 1] == 0x61 then
            return true
        end
    end
    return false
end

func update()
    if inMenu or problem <> nil then
        return
    end
    var budget = math.min(math.floor(CPU_HZ * deltaTime), MAX_CYCLES_PER_FRAME)
    if booting then
        budget = TURBO_CYCLES
    end
    try
        var ran = machineRun(budget)
        frameClock += ran
        while frameClock >= FRAME_CYCLES do
            frameClock -= FRAME_CYCLES
            ulaFrame()
        end
    catch e
        problem = e
        return
    end
    if booting and (atPrompt() or totalCycles > BOOT_LIMIT) then
        booting = false
        if autoText <> nil then
            typeText(autoText)
            autoText = nil
        end
    end
    if runAfter and tapeFinished() then
        runAfter = false
        runDelay = LOAD_DELAY
    end
    if runDelay > 0 then
        runDelay -= 1
        if runDelay == 0 then
            typeText("RUN" + string.fromCode(10))
        end
    end
    keysTick()
    psgFeed(audioOut)
end

## ── The picture ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

func paintLine(x, y, w, h, colour)
    gfx.fill(COLORS[colour + 1])
    gfx.rect(x, y, w, h)
end

## The controls for a touch screen, under the picture: two rows of keys the system keyboard has not, and the one that raises it.
const ROW1 = [["KBD", ""], ["ESC", "escape"], ["CTRL", "ctrl"], ["DEL", "backspace"], ["RET", "return"], ["MENU", ""]]
const ROW2 = [["<", "left"], ["^", "up"], ["v", "down"], [">", "right"], ["SPACE", "space"]]

func stripHeight()
    return math.clamp(SIZE * 0.1, 40, 56)
end

## The rectangle of button `n` of row `row` (1 or 2); the last of the second row is two cells wide.
func buttonRect(row, n)
    var cell = W / 6
    var h = stripHeight()
    var y = H - (3 - row) * h - 4
    var w = cell
    if row == 2 and n == 5 then
        w = cell * 2
    end
    return (n - 1) * cell + 2, y, w - 4, h - 4
end

func buttonAt(x, y)
    var rows = [ROW1, ROW2]
    for row = 1, 2 do
        for n = 1, #rows[row] do
            var bx, by, bw, bh = buttonRect(row, n)
            if x >= bx and x <= bx + bw and y >= by and y <= by + bh then
                return rows[row][n]
            end
        end
    end
    return nil
end

func drawStrip()
    var rows = [ROW1, ROW2]
    for row = 1, 2 do
        for n = 1, #rows[row] do
            var bx, by, bw, bh = buttonRect(row, n)
            var down = rows[row][n][2] <> "" and holding.values().has(rows[row][n][2])
            gfx.strokeSize(1)
            gfx.fill(down and Color(0.3) or Color(0.1))
            gfx.stroke(Color(0.5))
            gfx.rect(bx, by, bw, bh, 8)
            gfx.noStroke()
            label(rows[row][n][1], bx + bw / 2, by + bh / 2, 15, Color(0.85), "center")
        end
    end
end

## The picture's place: as large as the area above the controls allows, the pixels all the same size, in the middle.
func pictureRect()
    var room = touchSeen and H - 2 * stripHeight() - 10 or H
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
        var labels = []
        for p in entries do
            labels.push(p[1])
        end
        drawChoices("OLLIN ORIC", "choose a program", labels, choice, "up and down, then return - or touch a line")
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
    if touchSeen then
        drawStrip()
    elseif elapsedTime < 8 then
        label("type on the keyboard; tab is the program menu", CX, H - 16, 13, Color(1, 0.5), "center")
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
        var i = choiceAt(x, y, #entries)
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
    else
        holding[id] = b[2]
        var key = KEY_AT[b[2]]
        setKey(key[1], key[2], true)
    end
end

func release(id)
    var name = holding[id]
    if name <> nil then
        var key = KEY_AT[name]
        setKey(key[1], key[2], false)
        holding[id] = nil
    end
end

func keyboard.pressed(key)
    if problem <> nil then
        if key == "return" or key == "escape" then
            backToMenu()
        end
    elseif inMenu then
        if key == "up" then
            choice = math.max(1, choice - 1)
        elseif key == "down" then
            choice = math.min(#entries, choice + 1)
        elseif key == "return" or key == "space" then
            startProgram(choice)
        end
    elseif key == "tab" then
        backToMenu()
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
