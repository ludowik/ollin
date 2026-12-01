## A Vectrex console in Ollin, work in progress: so far the memory bus (bus.ol), the 6809 processor (cpu.ol), the 6522 VIA (via.ol), the beam (beam.ol) and the controls (controls.ol); no sound yet.
##
## It runs on the console's own system ROM, bios.bin (8 KB, beside this file; its provenance is in README.md), and on a cartridge,
## game.bin, a cartridge (Vexpawn, under the GPL: see README.md).

import "bus.ol"
import "machine.ol"
import "touchpad.ol"

const BIOS_FILE = "bios.bin"
const GAME_FILE = "game.bin"

global biosLoaded = false
global gameLoaded = false
global problem = nil

func loadRoms()
    if file.exists(BIOS_FILE) then
        try
            loadBios(file.read(BIOS_FILE))
            biosLoaded = true
        catch e
            problem = e
        end
    end
    if file.exists(GAME_FILE) then
        try
            loadCartridge(file.read(GAME_FILE))
            gameLoaded = true
        catch e
            problem = e
        end
    end
end

const CPU_HZ = 1500000
const PERSISTENCE = 30000       ## cycles a line stays lit: one frame of the console's 50 Hz
const MAX_CYCLES_PER_FRAME = 100000

func setup()
    gfx.canvas(480, 640, "Ollin Vectrex")
    gfx.fitArea()
    busReset()
    loadRoms()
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
    for i = 1, 4 do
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

func update()
    if not biosLoaded or problem <> nil then
        return
    end
    readControls()
    try
        cpuRun(math.min(math.floor(CPU_HZ * deltaTime), MAX_CYCLES_PER_FRAME))
    catch e
        problem = e
    end
    beamForget(PERSISTENCE)
end

func line(text, y, size, color)
    gfx.fontSize(size)
    gfx.fill(color)
    gfx.text(text, CX, y)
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

func drawBeam()
    var left, top, w, h = screenRect()
    var k = w / SCREEN_W
    var cx = left + w / 2
    var cy = top + h / 2
    for ln in beamLines do
        var v = ln[5] / 127
        gfx.stroke(Color(v, v, v), 2)
        gfx.line(cx + ln[1] * k, cy - ln[2] * k, cx + ln[3] * k, cy - ln[4] * k)
    end
end

func draw()
    gfx.clear(palette.BLACK)
    if biosLoaded and problem == nil then
        drawBeam()
        drawPad()
        if not touchSeen and elapsedTime < 8 then
            gfx.noStroke()
            gfx.fontSize(13)
            gfx.fill(Color(1, 1, 1, 0.5))
            gfx.text("arrows and A S D F, or touch the screen", CX, H - 16)
        end
        return
    end
    line("OLLIN VECTREX", 90, 32, palette.WHITE)
    line("system ROM ({BIOS_FILE}): {biosLoaded and "loaded" or "not found"}", 230, 18, biosLoaded and palette.GREEN or palette.ORANGE)
    line("cartridge ({GAME_FILE}): {gameLoaded and "loaded" or "none"}", 262, 18, gameLoaded and palette.GREEN or palette.GRAY)
    if problem <> nil then
        line("{problem}", 330, 14, palette.RED)
    end
end
