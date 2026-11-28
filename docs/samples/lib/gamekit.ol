## What the board games against the computer share (connect4, backgammon): playing a sound that may not have been built, the search the
## computer runs in a coroutine and is given a few milliseconds of a frame, the dots of "Thinking...", a text placed by its middle, and a
## button. Imported with a path relative to the importing file, "../lib/gamekit.ol".

## Plays a buffer; the tests, which build none, play nothing.
func playSound(snd)
    if snd <> nil then
        snd.play()
    end
end

## A search that runs in a coroutine gives the screen back here; run outside one (the tests), it simply goes on.
func checkpoint()
    if coroutine.isYieldable() then
        yield
    end
end

## Gives the thinker (a coroutine whose end is its answer) a turn for at most `seconds`: the answer when it has found it, nil while it
## is still at work.
func thinkFor(thinker, seconds)
    var start = cpuTime()
    while coroutine.status(thinker) == "suspended" do
        var answer = coroutine.resume(thinker)
        if coroutine.status(thinker) == "dead" then
            return answer
        end
        if cpuTime() - start >= seconds then
            return nil
        end
    end
    return nil
end

func dots()
    return ["", ".", "..", "..."][math.floor(elapsedTime * 3) % 4 + 1]
end

## A text at x, y, in the anchor `h` ("left", "center" or "right"), its middle on y.
func label(str, x, y, size, col, h)
    gfx.push()
    gfx.fontSize(size)
    gfx.textMode(h, "center")
    gfx.stroke(col)
    gfx.text(str, x, y)
    gfx.pop()
end

## A button in the rectangle `r`, in the colours of `look`: ink, primary (the one a screen wants pressed), fill and edge, and off, textOff
## and edgeOff for one that cannot be pressed now.
func drawKey(look, r, text, enabled, primary)
    var ink = look.ink
    gfx.strokeSize(2)
    if enabled and primary then
        gfx.fill(look.primary)
        gfx.stroke(look.ink)
    elseif enabled then
        gfx.fill(look.fill)
        gfx.stroke(look.edge)
    else
        gfx.fill(look.off)
        gfx.stroke(look.edgeOff)
        ink = look.textOff
    end
    gfx.rect(r.x, r.y, r.w, r.h, 12)
    gfx.noStroke()
    label(text, r.x + r.w / 2, r.y + r.h / 2, 20, ink, "center")
end
