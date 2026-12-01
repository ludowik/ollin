## A Vectrex console in Ollin, work in progress: so far the memory bus (bus.ol), the 6809 processor (cpu.ol), the 6522 VIA (via.ol), the beam (beam.ol) and the controls (controls.ol); no sound yet.
##
## It runs on the console's own system ROM, bios.bin (8 KB, beside this file; its provenance is in README.md), and on a cartridge,
## game.bin, a cartridge (Vexpawn, under the GPL: see README.md).

import "bus.ol"
import "machine.ol"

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
    busReset()
    loadRoms()
    if biosLoaded then
        machineReset()
    end
end

## Keyboard as joystick 1: the arrows, and A S D F for its four buttons.
const BUTTON_KEYS = ["a", "s", "d", "f"]

func readKeyboard()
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
    joystick(1, x, y)
    for i = 1, 4 do
        button(1, i, keyboard.isDown(BUTTON_KEYS[i]))
    end
end

func update()
    if not biosLoaded or problem <> nil then
        return
    end
    readKeyboard()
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

func drawBeam()
    var k = math.min(W / SCREEN_W, H / SCREEN_H)
    for ln in beamLines do
        var v = ln[5] / 127
        gfx.stroke(Color(v, v, v), 2)
        gfx.line(CX + ln[1] * k, CY - ln[2] * k, CX + ln[3] * k, CY - ln[4] * k)
    end
end

func draw()
    gfx.clear(palette.BLACK)
    if biosLoaded and problem == nil then
        drawBeam()
        return
    end
    line("OLLIN VECTREX", 90, 32, palette.WHITE)
    line("system ROM ({BIOS_FILE}): {biosLoaded and "loaded" or "not found"}", 230, 18, biosLoaded and palette.GREEN or palette.ORANGE)
    line("cartridge ({GAME_FILE}): {gameLoaded and "loaded" or "none"}", 262, 18, gameLoaded and palette.GREEN or palette.GRAY)
    if problem <> nil then
        line("{problem}", 330, 14, palette.RED)
    end
end
