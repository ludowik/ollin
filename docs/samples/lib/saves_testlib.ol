## What the tests of the saved programs of the ZX81 and of the Spectrum share. The machine comes first: `runSession` and its keyboard are used.

import "emu_testlib.ol"
import "tapestore.ol"

func images(n)
    for i = 1, n do
        runSession(CPU_HZ // 50)
    end
end

## Runs until `done()`, at most 1000 images; returns whether it came.
func runUntil(done)
    return waitFor(done, 1000, func() runSession(CPU_HZ // 50) end)
end

## Types a line, and lets the machine run for `n` images once the keys are up.
func enter(line, n)
    enterLine(line)
    runUntil(func() return not keysBusy() end)
    images(n)
end

func forgetAll()
    for name in savedNames() do
        forgetTape(name)
    end
end
