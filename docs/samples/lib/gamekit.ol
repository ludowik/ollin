## What the board games against the computer share (connect4, tictactoe, backgammon): playing a sound that may not have been built, three sounds the
## games make alike, the search the computer runs in a coroutine and is given a few milliseconds of a frame, the dots of "Thinking...", a
## text placed by its middle, and a button. The sounds and the drawing need the engine (`sound`, `gfx`, `elapsedTime`); `checkpoint` and
## `thinkFor` need none, which is what a test runs. Imported with a path relative to the importing file, "../lib/gamekit.ol".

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

## The click of a button of a menu.
func clickSound()
    return sound.tone(640, 0.04, "square").envelope(0.002, 0.01, 0.4, 0.015).volume(0.1)
end

## A short knock: a tone that slides down from `f0` by `slide` Hz a second, with `noise` mixed in, dying away at `decay`: a checker put down,
## a disc landing.
func thudSound(dur, f0, slide, tone, noise, decay)
    return sound.generate(dur, func(t)
        return (math.sin(t * math.TAU * (f0 - slide * t)) * tone + (math.rand() * 2 - 1) * noise) * math.exp(-t * decay)
    end)
end

## A buffer of `dur` seconds that steps from the pitch `base` by `step` Hz, `rate` times a second, and dies away: a rising run for a win, a falling
## one for a loss.
func arpeggioSound(dur, base, step, rate, decay)
    return sound.generate(dur, func(t)
        return math.sin(t * math.TAU * (base + step * math.floor(t * rate))) * math.exp(-t * decay)
    end)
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

## The same on a dark ground of its own, so that a light colour reads over any picture (at 80 % of black, a yellow has a contrast of 8 over white).
## `h` is "center" or "right". Square corners: with gfx.antialias off, as the emulators have it, rounded ones come out speckled.
func labelOnGround(str, x, y, size, col, h)
    gfx.push()
    gfx.fontSize(size)
    var w = gfx.measureText(str)
    var left = if h == "center" then x - w / 2 else x - w
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.8))
    gfx.rect(left - 6, y - size / 2 - 3.5, w + 12, size + 7)
    gfx.pop()
    label(str, x, y, size, col, h)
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

## What comes after `current` in the list, the first after the last.
func nextOf(list, current)
    return list[list.indexOf(current) % #list + 1]
end

## The size of the letters for `text` to be in the width `w`: `most`, or smaller.
func fittingSize(text, w, most)
    return math.clamp(math.floor(w / (text.len() * 0.62)), 6, most)
end
