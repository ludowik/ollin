## A Vectrex console in Ollin, work in progress: so far the memory bus (bus.ol) and the 6809 processor; no screen, no sound yet.
##
## It runs on the console's own ROMs, which this repository does not carry: put bios.bin (the 8 KB system ROM) beside this file, and
## game.bin (a cartridge) if you have one.

import "bus.ol"
import "cpu.ol"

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
            cpuReset()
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

func setup()
    gfx.canvas(480, 640, "Ollin Vectrex")
    busReset()
    loadRoms()
end

func line(text, y, size, color)
    gfx.fontSize(size)
    gfx.fill(color)
    gfx.text(text, CX, y)
end

func draw()
    gfx.clear(palette.BLACK)
    line("OLLIN VECTREX", 90, 32, palette.WHITE)
    line("a work in progress: the memory bus and the 6809", 135, 15, palette.GRAY)
    line("system ROM ({BIOS_FILE}): {biosLoaded and "loaded" or "not found"}", 230, 18, biosLoaded and palette.GREEN or palette.ORANGE)
    line("cartridge ({GAME_FILE}): {gameLoaded and "loaded" or "none"}", 262, 18, gameLoaded and palette.GREEN or palette.GRAY)
    if biosLoaded then
        line("the 6809 would start at 0x{regPC:04X}", 290, 14, palette.GRAY)
    end
    if problem <> nil then
        line("{problem}", 330, 14, palette.RED)
    end
    line("The console's ROMs are not part of this repository:", 520, 14, palette.GRAY)
    line("put them beside this file to run them.", 542, 14, palette.GRAY)
end
