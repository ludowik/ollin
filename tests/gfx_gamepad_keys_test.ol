## gamepad.keys gives a button a key that does not exist: the first press says so. Run by tests/run_gfx.sh, with the
## controllers of tests/fake_gamepads.c, which waits for the error.

gfx.canvas(200, 200, "Gamepad")
gamepad.keys.a = "jump"

func draw()
    gfx.clear(0, 0, 0)
    if elapsedTime > 20 then
        gfx.quit()
    end
end
