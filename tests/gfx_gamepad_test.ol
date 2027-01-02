## The gamepad module, and the keys that a controller holds, with the two controllers of tests/fake_gamepads.c that
## tests/gamepads/ describes: what a program is told, in order, then what it reads. Run by tests/run_gfx.sh.

gfx.canvas(200, 200, "Gamepad")

global told = []
global seen = {}

func tell(what)
    told.push(what)
end

func keyboard.pressed(key)
    tell("+{key}")
    assert(keyboard.isDown(key), "a key that is told is down")
end

func keyboard.released(key)
    tell("-{key}")
    assert(not keyboard.isDown(key), "a key that is let go is up")
end

func gamepad.pressed(button, id)
    tell("{id} {button}")
    assert(gamepad.isDown(button, id) and gamepad.isDown(button) and not gamepad.isDown(button, 3))
    if button == "x" then
        if gamepad.keys.x == nil then
            gamepad.keys.x = "r"
        else
            gamepad.keys.x = nil        ## the key that it holds is let go all the same
        end
    elseif button == "start" then
        finish()
    end
end

func gamepad.released(button, id)
    tell("{id} -{button}")
    assert(not gamepad.isDown(button, id))
end

func update(dt)
    var list = gamepad.list()
    if #list == 2 and seen.list == nil then
        seen.list = list
    end
    var x, y = gamepad.stick("left", 1)
    if x < 0 then
        seen.left = math.min(seen.left or 0, x)
    end
    assert(y == 0 and x <= 0)
    var rx, ry = gamepad.stick("right")         ## whoever it is
    if ry > 0 then
        seen.right = ry
    end
    if gamepad.trigger("right", 1) > 0 then
        seen.trigger = gamepad.trigger("right")
    end
    assert(elapsedTime < 30, "the controllers do nothing: {told.join(" ")}")
end

func draw()
    gfx.clear(0, 0, 0)
end

func finish()
    var want = [
        "+space", "1 a", "2 a", "1 -a", "-space", "2 -a", "+escape", "1 b", "-escape", "1 -b",
        "+left", "1 left", "1 -left", "-left",
        "1 x", "1 -x", "+r", "1 x", "-r", "1 -x",
        "1 r2", "1 -r2", "1 y", "1 -y",
        "+return", "2 start"
    ]
    assert(told.join(" ") == want.join(" "), "told {told.join(" ")}")
    assert(#seen.list == 2 and seen.list[1].id == 1 and seen.list[2].id == 2 and seen.list[1].name.find("ontroller") <> nil, "{seen.list[1].name}")
    assert(math.abs(seen.left + 0.882) < 0.01, "the dead zone is taken off: {seen.left}")
    assert(seen.right == 1)
    assert(math.abs(seen.trigger - 0.753) < 0.01, "{seen.trigger}")
    var list = gamepad.list()
    assert(#list == 1 and list[1].id == 2 and not gamepad.isDown("y"), "the second one keeps its number")
    print("gamepad ok")
    gfx.quit()
end
