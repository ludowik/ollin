## A Vectrex console in Ollin, work in progress: this file is the screen, the keyboard and the sound output; README.md says what the
## other files are, which ROMs it runs on and what is verified.

import "bus.ol"
import "machine.ol"
import "beam.ol"
import "controls.ol"
import "psg.ol"
import "touchpad.ol"
import "../lib/gamekit.ol"

const BIOS_FILE = "bios.bin"
const GAME_FILE = "game.bin"

global audioOut = nil          ## the stream the chip's samples go to
global biosLoaded = false
global gameLoaded = false
global problem = nil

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

func loadRoms()
    biosLoaded = tryLoad(BIOS_FILE, loadBios)
    gameLoaded = tryLoad(GAME_FILE, loadCartridge)
end

## The console runs once it has its system ROM and nothing has gone wrong.
func running()
    return biosLoaded and problem == nil
end

const CPU_HZ = 1500000
const PERSISTENCE = 30000       ## cycles a line stays lit: one frame of the console's 50 Hz
const MAX_CYCLES_PER_FRAME = 100000

func setup()
    gfx.canvas(480, 640, "Ollin Vectrex")
    gfx.fitArea()
    loadRoms()
    audioOut = sound.stream(PSG_RATE)
    audioOut.start()
    if biosLoaded then
        machineReset()
    end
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

func touch.pressed(id, x, y)
    padPressed(id, x, y)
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
    if audio.isReady() and audioOut.queued() < PSG_RATE * MAX_QUEUED_SECONDS then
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

func draw()
    gfx.clear(palette.BLACK)
    if running() then
        drawBeam()
        drawPad()
        if not touchSeen and elapsedTime < 8 then
            label("arrows and A S D F, or touch the screen", CX, H - 16, 13, Color(1, 0.5), "center")
        end
        return
    end
    label("OLLIN VECTREX", CX, 90, 32, palette.WHITE, "center")
    label("system ROM ({BIOS_FILE}): {biosLoaded and "loaded" or "not found"}", CX, 230, 18, biosLoaded and palette.GREEN or palette.ORANGE, "center")
    label("cartridge ({GAME_FILE}): {gameLoaded and "loaded" or "none"}", CX, 262, 18, gameLoaded and palette.GREEN or palette.GRAY, "center")
    if problem <> nil then
        label("{problem}", CX, 330, 14, palette.RED, "center")
    end
end
