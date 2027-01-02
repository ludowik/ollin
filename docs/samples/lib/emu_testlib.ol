## What the tests of the emulators (Vectrex, Oric) and of the chips they share: the assertions, and a way to see what a call refuses.

func check(name, got, want)
    assert(got == want, "{name}: got {got}, expected {want}")
end

func checkHex(name, got, want)
    assert(got == want, "{name}: got 0x{got:X}, expected 0x{want:X}")
end

## A number that tells the elements `from` to `last` of `list` from others; `h` is that of what comes before them.
func hashOf(list, from, last, h = 0)
    for i = from, last do
        h = (h * 31 + list[i]) & 0xFFFFFFF
    end
    return h
end

## Two numbers are the same to a millionth: the levels of a sound, the output of a filter.
func near(a, b)
    return math.abs(a - b) < 0.000001
end

func checkNear(name, got, want)
    assert(near(got, want), "{name}: got {got}, expected {want}")
end

## How many times a sound goes up through `level`: its number of periods.
func risings(samples, level = 0)
    var n = 0
    for i = 2, #samples do
        if samples[i - 1] < level and samples[i] >= level then
            n += 1
        end
    end
    return n
end

## The largest value of a sound, whatever its sign.
func peakOf(samples)
    return samples.reduce(func(most, v) return math.max(most, math.abs(v)) end, 0)
end

global seed = 1                 ## a test sets its own

## A number from 0 to n - 1, the same ones in the same order from the same seed.
func rnd(n)
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
    return (seed >> 8) % n
end

## The error `f` raises, or nil when it raises none.
func failure(f)
    var message = nil
    try
        f()
    catch e
        message = e
    end
    return message
end

## A keyboard module whose keys down are those that are true in the map `keysDown()` gives, which a test may replace.
func fakeKeyboard(keysDown)
    return {isDown: func(name) return keysDown()[name] == true end}
end

## The same for the game controller: `held()` gives the buttons that are down, and `left` and `right`, when they are there, the [x, y] of a stick.
func fakeGamepad(held)
    return {
        isDown: func(name) return held()[name] == true end,
        stick: func(side)
            var at = held()[side] or [0, 0]
            return at[1], at[2]
        end
    }
end

## Whether a rectangle, or a disc {x, y, r}, is in the area.
func inside(r)
    return r.x >= 0 and r.y >= 0 and r.x + r.w <= W + 0.001 and r.y + r.h <= H + 0.001
end

func discInside(c)
    return inside({x: c.x - c.r, y: c.y - c.r, w: 2 * c.r, h: 2 * c.r})
end

func apart(a, b)
    return math.hypot(a.x - b.x, a.y - b.y) >= a.r + b.r
end

## Whether the buttons beside a picture are in the area, clear of the picture, of the discs `controls` and of one another (the test's program imports
## area.ol, for `overlap`).
func columnsClear(rects, pic, controls)
    for i, r in rects do
        if not inside(r) or overlap(r, pic) then
            return false
        end
        for c in controls do
            if not discClearOf(c, r) then
                return false
            end
        end
        for j = 1, i - 1 do
            if overlap(r, rects[j]) then
                return false
            end
        end
    end
    return true
end

## Whether a disc is clear of a rectangle.
func discClearOf(c, r)
    return math.hypot(c.x - math.clamp(c.x, r.x, r.x + r.w), c.y - math.clamp(c.y, r.y, r.y + r.h)) >= c.r - 0.001
end

## Runs images, each made by `step()`, until `done()`, at most `limit` of them; whether it came.
func waitFor(done, limit, step)
    for i = 1, limit do
        if done() then
            return true
        end
        step()
    end
    return done()
end

## What `read()` gives over `limit` images, each value as it changes.
func valuesOf(read, limit, step)
    var list = []
    for i = 1, limit do
        step()
        var v = read()
        if #list == 0 or list[#list] <> v then
            list.push(v)
        end
    end
    return list
end

## The controls that a machine describes (lib/keystick.ol): each is for a program of its list, the keys exist on the machine (in `keys`, or in `made` for those it makes of others), and the buttons fit beside the picture.
func checkControls(programs, controls, keys, made = nil)
    var known = func(key) return key == "" or keys.has(key) or (made <> nil and made.has(key)) end
    for title in controls.keys() do
        var c = controls[title]
        check("{title}: a program of the list", #programs.filter(func(e) return e[1] == title end), 1)
        check("{title}: the joystick has six keys of the machine", c.stick == nil or c.stick == false or (#c.stick == 6 and #c.stick.filter(known) == 6), true)
        check("{title}: at most eight buttons", #(c.buttons or []) <= 8, true)
        for b in c.buttons or [] do
            var held = if typeof(b[2]) == "string" then [b[2]] else b[2]
            check("{title}: {b[1]} is a key of the machine", typeof(held) == "function" or #held.filter(known) == #held, true)
        end
    end
end
