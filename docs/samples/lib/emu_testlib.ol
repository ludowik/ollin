## What the tests of the emulators (Vectrex, Oric) and of the chips they share: the assertions, and a way to see what a call refuses.

func check(name, got, want)
    assert(got == want, "{name}: got {got}, expected {want}")
end

func checkHex(name, got, want)
    assert(got == want, "{name}: got 0x{got:X}, expected 0x{want:X}")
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
