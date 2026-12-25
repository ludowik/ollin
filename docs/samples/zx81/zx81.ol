## A Sinclair ZX81 in Ollin: the Z80, the memory, the keyboard and the video (which the processor makes itself) run the machine's own 8 KB ROM, with its BASIC.
## This file is the screen, the keyboard and the menu; README.md says what the other files are, which ROM it runs on and what is verified.

import "session.ol"
import "programs.ol"
import "../lib/emushell.ol"
import "../lib/area.ol"
import "../lib/touchkeys.ol"

const ROM_FILE = "roms/zx81.rom"
const MAX_CYCLES_PER_FRAME = 130000     ## what one frame of the host may run: a slower machine plays in slow motion

const PAPER = Color(0.93)
const INK = Color(0.05)

global vidImage = nil               ## as high as the picture last drawn (`pictureLines`)

## The setting of the RAM goes to the next size, or to the one before, and its line of the menu says so.
func changeSetting(step)
    changeMemory(step)
    entries = menuEntries()
end

## Starts the entry `i` of the menu from power-on, or changes the setting when it is the setting.
func startProgram(i)
    var entry = entries[i]
    if isSetting(entry) then
        changeSetting(1)
        return
    end
    startGuarded(func()
        powerOn(romBytes, entryBytes(entry), entry[4])
        quickOpen(snapshotName(entry))
    end)
end

func setup()
    setupCanvas("Ollin ZX81")
    loadBackdrop("menu.jpg")
    gfx.antialias(false)
    requireRom(ROM_FILE, loadRom)
    onActivate = startProgram
    snapshotSave = quickSave
    snapshotLoad = quickLoad
    recallMemory()
    entries = menuEntries()
end

func update()
    if not playing() then
        speedReset()
        return
    end
    runMachine(frameBudget(MAX_CYCLES_PER_FRAME))
end

## The picture

func paintRun(x, y, w, h, ink)
    gfx.fill(ink and INK or PAPER)
    gfx.rect(x, y, w, h)
end

## Brings the image up to the picture, which grows when a program draws more lines than the ROM does.
func renderPicture()
    if vidImage == nil or vidImage.height <> pictureLines() then
        vidImage = image.create(PIC_W * 8, pictureLines())
        image.beginDraw(vidImage)
        gfx.clear(PAPER)
        image.endDraw()
        pictureRedraw()
    end
    if pictureDirty() then
        image.beginDraw(vidImage)
        gfx.noStroke()
        pictureRender(paintRun)
        image.endDraw()
    end
end

## The keyboard for a touch screen

## The keys, row by row, as the machine has them: [what is written on the key, its name, what a SHIFT makes of it, the keyword it gives at the start of a line].
const KEYS = [
    [["1", "1", "EDIT", ""], ["2", "2", "AND", ""], ["3", "3", "THEN", ""], ["4", "4", "TO", ""], ["5", "5", "<", ""], ["6", "6", "v", ""],
     ["7", "7", "^", ""], ["8", "8", ">", ""], ["9", "9", "GRAPH", ""], ["0", "0", "DEL", ""]],
    [["Q", "q", QUOTE + QUOTE, "PLOT"], ["W", "w", "OR", "UNPLOT"], ["E", "e", "STEP", "REM"], ["R", "r", "<=", "RUN"], ["T", "t", "<>", "RAND"],
     ["Y", "y", ">=", "RETURN"], ["U", "u", "$", "IF"], ["I", "i", "(", "INPUT"], ["O", "o", ")", "POKE"], ["P", "p", QUOTE, "PRINT"]],
    [["A", "a", "STOP", "NEW"], ["S", "s", "LPRINT", "SAVE"], ["D", "d", "SLOW", "DIM"], ["F", "f", "FAST", "FOR"], ["G", "g", "LLIST", "GOTO"],
     ["H", "h", "**", "GOSUB"], ["J", "j", "-", "LOAD"], ["K", "k", "+", "LIST"], ["L", "l", "=", "LET"], ["ENTER", "return", "FUNC", ""]],
    [["SHIFT", "shift", "", ""], ["Z", "z", ":", "COPY"], ["X", "x", ";", "CLEAR"], ["C", "c", "?", "CONT"], ["V", "v", "/", "CLS"],
     ["B", "b", "*", "SCROLL"], ["N", "n", "<", "NEXT"], ["M", "m", ">", "PAUSE"], [".", ".", ",", ""], ["SPACE", "space", "£", ""]]
]
## The buttons of the last row: [what is written on it, the key it holds, a small word over it]; F9 and F8 go back to a snapshot and keep one (the same keys of the keyboard).
const BUTTONS = [["KBD", "", ""], ["BREAK", "escape", ""], ["MENU", "", ""], ["F9", "", ""], ["F8", "", ""]]

## The layout

## The picture's place: as large as the area above the keys allows, the pixels all the same size, in the middle.
func pictureRect()
    return fitClearOfHide(PIC_W * 8, vidImage.height, roomAbove(keyboardHeight()))
end

func draw()
    gfx.clear(Color(0.12))
    if drawFront("OLLIN ZX81", entryHint(entries[choice])) then
        return
    end
    renderPicture()
    var x, y, w, h = pictureRect()
    image.draw(vidImage, x, y, w, h)
    drawOverPicture(y)
    drawHideKeys()
    if keysOut() then
        drawKeyboard(KEYS, BUTTONS, Color(1, 0.8, 0.4))
    else
        drawHelp("type on the keyboard (P is PRINT); tab is the program menu")
    end
end

## The inputs

func press(id, x, y)
    pressKeyboard(id, x, y, KEYS, BUTTONS, ["shift"])
end

func keyboard.pressed(key)
    if choosing() and isSetting(entries[choice]) and (key == "left" or key == "right") then
        changeSetting(key == "right" and 1 or -1)
    elseif not menuKey(key, ["tab"]) then
        snapshotKey(key)
    end
end

func keyboard.typed(text)
    if playing() then
        hostType(text)
    end
end

## The mouse and the fingers (lib/emushell.ol): installed once the functions above exist.
followScreenPointers(press, fingerUp, nil)
