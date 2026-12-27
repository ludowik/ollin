## What the tests of the ZX81 and of the Spectrum share, and the tools that type their programs (tools/). The machine comes first: `runSession` and its keyboard are used.

import "emu_testlib.ol"
import "tapestore.ol"

func images(n)
    for i = 1, n do
        runSession(CPU_HZ // 50)
    end
end

## Runs until `done()`, at most `limit` images; returns whether it came.
func runUntil(done, limit = 1000)
    return waitFor(done, limit, func() runSession(CPU_HZ // 50) end)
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

## Runs until `text` is on the screen, the machine going through a snapshot, as the store gives it back, after each image: what starts a program is typed all the same.
func shownThroughSnapshots(text)
    return runUntil(func()
        data.set("through", sessionState())
        var state = data.get("through")
        data.delete("through")
        if not sessionStateValid(state) then
            throw "a snapshot is refused"
        end
        sessionRestore(state)
        return onScreen(text)
    end)
end
