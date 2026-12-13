## What the tests of the emulators (Vectrex, Oric) and of the chips they share: the assertions, and a way to see what a call refuses.

func check(name, got, want)
    assert(got == want, "{name}: got {got}, expected {want}")
end

func checkHex(name, got, want)
    assert(got == want, "{name}: got 0x{got:X}, expected 0x{want:X}")
end

## Two numbers are the same to a millionth: the levels of a sound, the output of a filter.
func near(a, b)
    return math.abs(a - b) < 0.000001
end

func checkNear(name, got, want)
    assert(near(got, want), "{name}: got {got}, expected {want}")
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
