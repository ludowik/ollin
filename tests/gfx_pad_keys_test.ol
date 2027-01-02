## A program written for a keyboard is played with a controller: this one never names the module of the controllers, which
## the engine then does not make. Run by tests/run_gfx.sh, with the controllers of tests/fake_gamepads.c.

gfx.canvas(200, 200, "Keys")
global told = []

func keyboard.pressed(key)
    told.push("+{key}")
end

func keyboard.released(key)
    told.push("-{key}")
    if #told == 6 then
        assert(told.join(" ") == "+space -space +escape -escape +left -left", "told {told.join(" ")}")
        gfx.quit()
    end
end

func draw()
    gfx.clear(0, 0, 0)
    assert(elapsedTime < 20, "the controllers hold no key: {told.join(" ")}")
end
