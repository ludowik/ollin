## The 2D graphics module for real: styles and modes, the shape primitives, text, transforms, blending
## and the viewport. It needs a window, so it runs under Xvfb with the raylib build (tests/run_gfx.sh);
## the headless build has no `gfx` (nil). The frames are screenshots read back with image.load, so
## what is checked is what reached the screen, with the smoothing off to keep the edges exact.

const SHOT_A = "/tmp/ollin_gfx_graphics_a.png"
const SHOT_B = "/tmp/ollin_gfx_graphics_b.png"
const SHOT_C = "/tmp/ollin_gfx_graphics_c.png"
const SHOT_D = "/tmp/ollin_gfx_graphics_d.png"
const SHOT_E = "/tmp/ollin_gfx_graphics_e.png"
const SHOT_G = "/tmp/ollin_gfx_graphics_g.png"
const SHOT_H = "/tmp/ollin_gfx_graphics_h.png"
const SHOT_I = "/tmp/ollin_gfx_graphics_i.png"
const SHOT_F = "/tmp/ollin_gfx_graphics_f.png"

global frames = 0
global tile = nil
global updates = 0
global lastDt = -1

func update(dt)
    updates += 1
    lastDt = dt
end

func refusal(f)
    var msg = ""
    try
        f()
    catch e
        msg = e
    end
    return msg
end

func expect(got, want)
    assert(got == want, "want [{want}] got [{got}]")
end

func near(a, b)
    return math.abs(a - b) < 0.02
end

func is(img, x, y, r, g, b)
    var pr, pg, pb, pa = image.getPixel(img, x, y)
    return near(pr, r) and near(pg, g) and near(pb, b)
end

## How many pixels of the box are not black.
func lit(img, x0, y0, x1, y1)
    var n = 0
    for y = y0, y1 do
        for x = x0, x1 do
            var r, g, b, a = image.getPixel(img, x, y)
            if r + g + b > 0.05 then
                n += 1
            end
        end
    end
    return n
end

func setup()
    gfx.canvas(100, 80, "gfx test")
    gfx.antialias(false)
    quarterSprite = image.fromPattern(["####", "####"], {"#": Color(0, 1, 0, 0.25)})
    dot = image.fromPattern(["##", "##"], {"#": Color(0, 1, 0)})   ## made OUTSIDE draw: creating a target there unbinds the frame's
    tile = image.create(12, 12)
end

## ── state that can be read back, and what is refused ──────────────────────
func check_state()
    assert(gfx.isOpen() == true)
    assert(gfx.fps() >= 0)
    gfx.stats(false)
    gfx.stats()
    gfx.fitArea(false)
    gfx.fitArea()
    gfx.fitArea(false)

    assert(gfx.fontSize() == 18)
    assert(gfx.fontSize(24) == 24)
    assert(gfx.fontSize() == 24)
    gfx.fontSize(18)
    assert(gfx.font() == "sans")
    assert(gfx.font("mono") == "mono")
    assert(gfx.font("pixel") == "pixel")
    assert(gfx.font(nil) == "pixel")
    gfx.font("sans")
    var w, h = gfx.measureText("Hello")
    assert(w > 20 and h > 10)
    var w2, h2 = gfx.measureText(42)
    var w3, h3 = gfx.measureText("42")
    assert(w2 == w3 and h2 == h3)
    gfx.fontSize(36)
    var wBig, hBig = gfx.measureText("Hello")
    assert(wBig > w * 1.5 and hBig > h * 1.5)
    gfx.fontSize(18)

    expect(refusal(func() gfx.font(5) end), "gfx.font: expected a font name")
    expect(refusal(func() gfx.font("no_such_font") end), "gfx.font: unknown font 'no_such_font' (available: sans, mono, pixel)")
    expect(refusal(func() gfx.measureText() end), "gfx.measureText: expected a text")
    expect(refusal(func() gfx.canvas(0, 10) end), "gfx.canvas: the width and the height must be positive")
    expect(refusal(func() gfx.canvas(10, 10, 5) end), "gfx.canvas: the title must be a string")
    expect(refusal(func() gfx.antialias(true, -1) end), "gfx.antialias: size must not be negative")
    gfx.antialias(false)
    expect(refusal(func() gfx.blendMode("no_such_mode") end), "gfx.blendMode: unknown mode 'no_such_mode'")
    expect(refusal(func() gfx.blendMode(6) end), "gfx.blendMode: unknown mode 6")
    expect(refusal(func() gfx.blendMode(1.5) end), "gfx.blendMode: unknown mode 1.5")
    expect(refusal(func() gfx.blendMode(true) end), "gfx.blendMode: expected a mode name or a blend constant")
    expect(refusal(func() gfx.viewport(10) end), "gfx.viewport: expected a width and a height")
    expect(refusal(func() gfx.viewport(0, 10) end), "gfx.viewport: the width and the height must be positive")
    expect(refusal(func() gfx.line(1, 2) end), "gfx.line: expected x1, y1, x2, y2")
    expect(refusal(func() gfx.rect(1, 2, 3) end), "gfx.rect: expected x, y, w, h[, r]")
    expect(refusal(func() gfx.text("a", 1) end), "gfx.text: expected text, x, y")
    expect(refusal(func() gfx.screenshot() end), "gfx.screenshot: expected a file path")
    expect(refusal(func() gfx.ellipse(1, 2, 3) end), "gfx.ellipse: expected x, y, width, height")
    expect(refusal(func() gfx.circle(1, 2) end), "gfx.circle: expected x, y, radius")
    expect(refusal(func() gfx.arc(1, 2, 3, 4, 5) end), "gfx.arc: expected x, y, w, h, start, stop")
    expect(refusal(func() gfx.point(1) end), "gfx.point: expected x, y")
    expect(refusal(func() gfx.polygon(5) end), "gfx.polygon: expected array of points")
    expect(refusal(func() gfx.polyline(5) end), "gfx.polyline: expected array of points")
    expect(refusal(func() gfx.translate(1) end), "gfx.translate: expected x, y [, z]")
    expect(refusal(func() gfx.rotate(10, 1) end), "gfx.rotate: expected deg [, ax, ay, az] (a whole axis, or none)")
    expect(refusal(func() gfx.scale() end), "gfx.scale: expected s | sx, sy | sx, sy, sz")
    expect(refusal(func() gfx.sprite(1) end), "gfx.sprite: expected img, x, y")
    expect(refusal(func() gfx.sprite(5, 1, 2) end), "gfx.sprite: expected image handle")
    assert(refusal(func() gfx.rectMode("no_such") end) <> "")
    assert(refusal(func() gfx.ellipseMode("no_such") end) <> "")
    assert(refusal(func() gfx.spriteMode("no_such") end) <> "")
    assert(refusal(func() gfx.textMode("no_such") end) <> "")
    assert(refusal(func() gfx.textMode("left", "no_such") end) <> "")
    assert(refusal(func() gfx.fill("red") end) <> "")
    expect(refusal(func() gfx.run() end), "gfx.run: expected callback function")
end

## ── scene A: shapes ────────────────────────────────────────────────────────
func scene_a()
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.rect(5, 5, 20, 10)                        ## a plain rectangle
    gfx.rectMode("center")
    gfx.fill(0, 1, 0)
    gfx.rect(45, 10, 10, 10)                      ## anchored by its centre
    gfx.rectMode("corner")
    gfx.fill(0, 0, 1)
    gfx.rect(60, 5, 24, 24, 8)                    ## rounded corners
    gfx.rect(90, 5, 8, 8, 100)                    ## a radius beyond the half side: a capsule
    gfx.fill(1, 1, 0)
    gfx.circle(15, 45, 8)
    gfx.ellipseMode("corner")
    gfx.ellipse(30, 37, 16, 16)                   ## its box starts at x, y
    gfx.ellipseMode("center")
    gfx.fill(0, 1, 1)
    gfx.polygon([[55, 35], [75, 35], [65, 55]])   ## a triangle
    gfx.fill(1, 0, 1)
    gfx.arc(88, 45, 16, 16, 0, 270)               ## a pie slice
    gfx.stroke(1, 1, 1)
    gfx.strokeSize(2)
    gfx.noFill()
    gfx.rect(5, 60, 20, 16)                       ## an outline: the inside stays black
    gfx.rect(30, 60, 20, 16, 5)                   ## a rounded outline
    gfx.rect(55, 60, 6, 6, 2)                     ## a stroke thicker than half the shorter side
    gfx.strokeSize(8)
    gfx.rect(66, 60, 6, 6)
    gfx.rect(76, 60, 8, 8, 2)
    gfx.strokeSize(2)
    gfx.line(90, 60, 98, 60)
    gfx.polyline([[88, 66], [98, 66], [98, 76]])
    gfx.point(90, 72)
    gfx.segments(12)
    gfx.circle(50, 70, 3)
    gfx.segments(64)
    gfx.screenshot(SHOT_A)
end

func check_a()
    var s = image.load(SHOT_A)
    assert(is(s, 10, 8, 1, 0, 0) and is(s, 4, 8, 0, 0, 0) and is(s, 26, 8, 0, 0, 0))
    assert(is(s, 45, 10, 0, 1, 0) and is(s, 40, 10, 0, 1, 0) and is(s, 39, 10, 0, 0, 0))
    assert(is(s, 72, 17, 0, 0, 1) and is(s, 60, 5, 0, 0, 0))
    assert(is(s, 94, 9, 0, 0, 1))
    assert(is(s, 15, 45, 1, 1, 0) and is(s, 15, 36, 0, 0, 0))
    assert(is(s, 38, 45, 1, 1, 0) and is(s, 30, 37, 0, 0, 0))
    assert(is(s, 65, 40, 0, 1, 1) and is(s, 55, 55, 0, 0, 0))
    assert(is(s, 88, 40, 1, 0, 1))
    assert(is(s, 5, 68, 1, 1, 1) and is(s, 15, 68, 0, 0, 0))
    assert(lit(s, 30, 60, 49, 75) > 40 and is(s, 40, 68, 0, 0, 0))
    assert(lit(s, 55, 60, 61, 66) > 20)
    assert(lit(s, 66, 60, 72, 66) > 20)
    assert(lit(s, 76, 60, 84, 68) > 20)
    assert(lit(s, 90, 59, 98, 61) > 8)
    assert(lit(s, 88, 66, 98, 76) > 15)
    assert(lit(s, 49, 66, 53, 74) > 5)
    image.free(s)
end

## ── scene B: transforms, text, blending, tint, sprites ────────────────────
global dot = nil
global quarterSprite = nil

func scene_b()
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.push()
    gfx.translate(10, 10)
    gfx.rect(0, 0, 10, 10)                        ## moved
    gfx.pop()
    gfx.rect(0, 0, 4, 4)                          ## the origin again
    gfx.pushMatrix()
    gfx.translate(40, 10)
    gfx.scale(2)
    gfx.rect(0, 0, 5, 5)                          ## doubled: 10 x 10
    gfx.scale(1, 2)
    gfx.rect(0, 0, 3, 3)
    gfx.scale(1, 1, 1)
    gfx.popMatrix()
    gfx.pushMatrix()
    gfx.translate(70, 20)
    gfx.rotate(90)
    gfx.fill(0, 1, 0)
    gfx.rect(0, 0, 10, 4)                         ## turned a quarter: it hangs down
    gfx.rotate(-90)
    gfx.rotateZ(90)
    gfx.rotateX(0)
    gfx.rotateY(0)
    gfx.rotate(0, 0, 0, 1)
    gfx.popMatrix()
    gfx.translate(0, 0)
    gfx.resetTransform()
    gfx.rect(0, 30, 2, 2)

    gfx.pushStyle()
    gfx.fill(0, 0, 1)
    gfx.strokeSize(5)
    gfx.fontSize(30)
    gfx.font("mono")
    gfx.rectMode("center")
    gfx.popStyle()
    assert(gfx.fontSize() == 18 and gfx.font() == "sans")
    gfx.rect(10, 30, 4, 4)                        ## the style is back: green, as when pushStyle ran

    gfx.fill(1, 1, 1)
    gfx.stroke(1, 1, 1)
    gfx.fontSize(14)
    gfx.textMode("left", "top")
    gfx.text("Ab", 4, 36)
    gfx.textMode("center", "center")
    gfx.text("Ab", 50, 44)
    gfx.textMode("right", "bottom")
    gfx.text("Ab", 96, 56)
    gfx.textMode("corner", "baseline")
    gfx.text(7, 4, 76)
    gfx.textMode("left", "top")
    gfx.fontSize(18)
    gfx.noStroke()

    gfx.fill(0.5, 0, 0)
    gfx.rect(60, 36, 10, 10)
    gfx.blendMode("add")
    gfx.rect(60, 36, 10, 10)                      ## 0.5 + 0.5 red
    gfx.blendMode("alpha")
    gfx.fill(0, 0, 1, 0.5)
    gfx.rect(74, 36, 10, 10)                      ## half a blue over black
    gfx.blendMode("multiply")
    gfx.blendMode("subtract")
    gfx.blendMode("add_colors")
    gfx.blendMode("premultiply")
    gfx.blendMode(blend.ALPHA)
    gfx.blendMode()

    gfx.tint(0.5, 0.5, 0.5)
    gfx.sprite(dot, 4, 66, 6, 6)                  ## tinted to half
    gfx.noTint()
    gfx.sprite(dot, 14, 66, 6, 6)
    gfx.spriteMode("center")
    gfx.sprite(dot, 30, 69, 6, 6)
    gfx.spriteMode("corner")
    gfx.sprite(dot, 38, 66)
    gfx.sprite(dot, 42, 66, 0, 0)
    gfx.clear(0, 0, 0, 0.5)                       ## a fade: halves what is there
    gfx.screenshot(SHOT_B)
end

func check_b()
    var s = image.load(SHOT_B)
    ## the fade at the end of the frame halved everything: a red is 0.5, a green 0.5, a half blue 0.25
    assert(is(s, 15, 15, 0.5, 0, 0) and is(s, 2, 2, 0.5, 0, 0))
    assert(is(s, 45, 15, 0.5, 0, 0))
    assert(lit(s, 38, 8, 52, 30) > 100)
    assert(lit(s, 66, 20, 70, 30) > 30 and lit(s, 71, 20, 80, 30) == 0)
    assert(is(s, 1, 31, 0, 0.5, 0) and is(s, 10, 30, 0, 0.5, 0))
    assert(lit(s, 4, 36, 30, 52) > 15)
    assert(lit(s, 40, 36, 62, 52) > 15)
    assert(lit(s, 70, 40, 96, 58) > 15)
    assert(lit(s, 4, 56, 30, 78) > 5)
    assert(is(s, 65, 41, 0.5, 0, 0))
    assert(is(s, 79, 41, 0, 0, 0.25))
    assert(is(s, 7, 69, 0, 0.25, 0) and is(s, 17, 69, 0, 0.5, 0))
    assert(lit(s, 27, 66, 34, 72) > 20)
    image.free(s)
end

## ── scene C: outlines, thin strokes, the forms of the style calls ─────────
func scene_c()
    gfx.clear()
    gfx.noFill()
    gfx.stroke(1, 1, 1)
    gfx.strokeSize(4)
    gfx.ellipse(25, 20, 30, 16)                   ## an oval outline
    gfx.arc(70, 20, 30, 30, 0, 180)               ## an arc outline
    gfx.arc(70, 20, 30, 30, 270, 90)              ## through the zero: the stop wraps round
    gfx.arc(70, 20, 30, 30, 10, 10)               ## a degenerate arc
    gfx.strokeSize(0.5)
    gfx.line(5, 40, 40, 40)                       ## thinner than a pixel: a 1 px line, paler
    gfx.strokeSize(2)
    gfx.polyline([50, 40, 70, 40, 70, 50])        ## flat coordinates, two by two
    gfx.polyline([])                              ## nothing to draw
    gfx.polygon([[5, 50], [20, 50], [12, 62]])    ## a polygon outline
    gfx.polygon([[5, 70]])                        ## fewer than three points
    gfx.stroke(Color(0, 1, 0), 6)                 ## a Color and a size together
    gfx.line(30, 55, 45, 55)
    gfx.stroke()                                  ## no argument: stroke back on, same colour
    gfx.noStroke()
    gfx.stroke()
    gfx.line(50, 60, 60, 60)
    gfx.fill()
    gfx.noFill()
    gfx.tint()
    gfx.fill(Color(1, 0, 0))
    gfx.noStroke()
    gfx.rect(80, 60, 10, 10)
    gfx.push()
    gfx.translate(30, 60)
    gfx.scale(3)                                  ## what a dense screen does: a unit is three pixels
    gfx.stroke(Color(0, 0, 1), 1)
    gfx.fill(Color(1, 0, 0))
    gfx.rect(0, 0, 6, 6, 2)
    gfx.pop()
    gfx.screenshot(SHOT_C)
end

func check_c()
    var s = image.load(SHOT_C)
    assert(lit(s, 10, 12, 40, 28) > 100)
    assert(is(s, 25, 20, 0, 0, 0))
    assert(lit(s, 55, 20, 85, 36) > 40)
    assert(lit(s, 5, 39, 40, 41) > 20)
    var pr, pg, pb, pa = image.getPixel(s, 20, 40)
    assert(pr > 0.2 and pr < 0.8)
    assert(lit(s, 50, 38, 71, 52) > 40)
    assert(lit(s, 5, 50, 20, 62) > 20 and is(s, 12, 54, 0, 0, 0))
    assert(is(s, 38, 55, 0, 1, 0))
    assert(lit(s, 50, 59, 60, 61) > 8)
    assert(is(s, 85, 65, 1, 0, 0))
    for x = 30, 32 do
        assert(is(s, x, 69, 0, 0, 1) and is(s, x + 15, 69, 0, 0, 1), "a rounded outline of one unit covers it whole, from the edge of the fill")
    end
    assert(is(s, 33, 69, 1, 0, 0) and is(s, 44, 69, 1, 0, 0) and is(s, 29, 69, 0, 0, 0), "and nothing more")
    image.free(s)
end

## ── scene D: a viewport letterboxes what the script draws ────────────────
func scene_d()
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.rect(0, 0, 40, 40)                        ## the whole viewport
    gfx.screenshot(SHOT_D)
end

func check_d()
    var s = image.load(SHOT_D)
    assert(is(s, 50, 40, 1, 0, 0) and is(s, 12, 4, 1, 0, 0) and is(s, 88, 76, 1, 0, 0))
    assert(is(s, 5, 40, 0, 0, 0) and is(s, 95, 40, 0, 0, 0))
    image.free(s)
end

## ── scene E: the engine fonts are distance fields, drawn sharp at a large size ──
func scene_e()
    gfx.clear(0, 0, 0)
    gfx.stroke(1, 1, 1)
    gfx.fontSize(70)
    gfx.textMode("left", "baseline")
    gfx.text("H", 5, 70)                          ## the capital H has neither descender nor overshoot
    gfx.screenshot(SHOT_E)
end

func check_e()
    var s = image.load(SHOT_E)
    assert(lit(s, 5, 66, 40, 69) > 10)                 ## the stems reach the baseline...
    assert(lit(s, 0, 72, 99, 79) == 0)                 ## ...and nothing hangs below it, margin of the glyph's rectangle included
    assert(lit(s, 0, 0, 99, 23) == 0 and lit(s, 5, 26, 40, 28) > 10)    ## the capital is about 44 px high
    var solid = 0                                      ## the stem is fully white inside: an edge, not a blur
    for x = 5, 50 do
        var r, g, b, a = image.getPixel(s, x, 45)
        if r > 0.97 then
            solid += 1
        end
    end
    assert(solid >= 8)
    image.free(s)
end

## ── scene F: a text leaves its shader bound, and what follows must not be drawn through it ──
## The distance-field shader would cut a soft alpha at one half: a quarter-opaque sprite would vanish, and
## a bitmap-font text would lose its edge. Shapes, which it leaves alone, may follow a text freely.
func scene_f()
    gfx.clear(0, 0, 0)
    gfx.stroke(1, 1, 1)
    gfx.fontSize(20)
    gfx.textMode("left", "top")
    gfx.text("A", 2, 2)                            ## opens the run
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.rect(40, 2, 10, 10)                       ## a shape: the run stays open, the colour is untouched
    gfx.fill(0, 0, 1, 0.5)
    gfx.rect(56, 2, 10, 10)                       ## and so does its translucency
    gfx.spriteMode("corner")
    gfx.sprite(quarterSprite, 2, 40)                    ## a texture: closes the run first
    gfx.stroke(1, 1, 1)
    gfx.text("B", 2, 56)                          ## a text again, after the sprite
    gfx.font("pixel")
    gfx.text("C", 30, 56)                         ## a bitmap font: not read through the shader
    gfx.font("sans")
    gfx.text("D", 72, 16)                         ## waits in the batch...
    gfx.translate(0, 30)                          ## ...when a bare translate edits the matrix the batch is flushed with
    gfx.fill(1, 1, 0)
    gfx.noStroke()
    gfx.rect(90, 2, 8, 8)
    gfx.screenshot(SHOT_F)
end

func check_f()
    var s = image.load(SHOT_F)
    assert(lit(s, 2, 2, 25, 25) > 20)                  ## the first text
    assert(is(s, 45, 7, 1, 0, 0))                      ## the red square after it, exact
    assert(is(s, 61, 7, 0, 0, 0.5))                    ## the half-opaque blue one: half of it, not all or none
    assert(is(s, 3, 41, 0, 0.25, 0))                   ## the quarter-opaque sprite is still a quarter
    assert(lit(s, 2, 56, 25, 78) > 20)                 ## the text after the sprite
    assert(lit(s, 30, 56, 45, 78) > 3)                 ## the bitmap-font text
    assert(lit(s, 72, 16, 88, 36) > 20 and lit(s, 72, 46, 88, 66) == 0)   ## "D" stayed where it was written
    assert(is(s, 94, 36, 1, 1, 0))                     ## and the shape after the translate is moved
    image.free(s)
end

## ── scene G: a transform outside push moves what follows it, never what came before ──
func dotAt(r, g, b)
    gfx.fill(r, g, b)
    gfx.rect(0, 0, 6, 6)
end

func scene_g()
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    gfx.rect(70, 60, 20, 10)                      ## covered by the clear, though it still waits to be sent
    gfx.clear(0, 0, 0)
    gfx.translate(10, 10)
    dotAt(1, 0, 0)                                ## at 10, 10
    gfx.translate(20, 0)
    dotAt(0, 1, 0)                                ## at 30, 10
    gfx.scale(2)
    gfx.translate(5, 0)
    dotAt(0, 0, 1)                                ## at 40, 10, twice as big
    gfx.rotate(90)
    gfx.translate(20, 0)
    dotAt(1, 1, 0)                                ## turned: from 28 to 40 across, from 50 to 62 down
    gfx.rotateQuat(gfx.quatAxis(0, 0, 1, -90))
    gfx.translate(10, 0)
    dotAt(0, 1, 1)                                ## the quaternion turned it back: at 60, 50
    gfx.resetTransform()
    dotAt(1, 0, 1)                                ## the origin again
    image.beginDraw(tile)
    gfx.clear(0, 0, 0)
    gfx.translate(6, 0)
    dotAt(1, 1, 1)
    gfx.resetTransform()
    dotAt(1, 0, 0)
    image.endDraw()
    gfx.translate(70, 0)
    image.draw(tile, 0, 0, 12, 12)
    gfx.translate(10, 40)
    dotAt(1, 0, 0)                                ## at 80, 40, still to be sent when the fade comes
    gfx.clear(0, 0, 0, 0.5)                       ## a fade covers the whole canvas, wherever the origin is
    gfx.translate(10, 0)
    gfx.begin3d(gfx.camera(0, 0, 10, 0, 0, 0))
    gfx.translate(5, 5)
    gfx.end3d()
    dotAt(1, 1, 1)                                ## at 90, 40: the transform is still there after the fade and the 3D
    gfx.screenshot(SHOT_G)
end

func check_g()
    var s = image.load(SHOT_G)
    assert(is(s, 13, 13, 0.5, 0, 0) and is(s, 50, 20, 0, 0, 0.5))
    assert(is(s, 32, 12, 0, 0.5, 0) and is(s, 38, 18, 0, 0, 0) and is(s, 20, 13, 0, 0, 0))
    assert(is(s, 34, 56, 0.5, 0.5, 0) and is(s, 42, 56, 0, 0, 0) and is(s, 65, 55, 0, 0.5, 0.5))
    assert(is(s, 3, 3, 0.5, 0, 0.5) and is(s, 3, 60, 0, 0, 0))
    assert(is(s, 73, 3, 0.5, 0, 0) and is(s, 79, 3, 0.5, 0.5, 0.5) and is(s, 79, 9, 0, 0, 0))
    assert(is(s, 80, 65, 0, 0, 0))
    assert(is(s, 83, 43, 0.5, 0, 0) and is(s, 93, 43, 1, 1, 1) and is(s, 78, 43, 0, 0, 0))
    image.free(s)
end

## ── scene H: what a push left open must not do ─
func scene_h()
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    dotAt(1, 0, 0)
    gfx.push()
    gfx.translate(30, 30)
    dotAt(0, 1, 0)                                ## at 30, 30, and never a pop
    gfx.push()
    gfx.screenshot(SHOT_H)
end

func scene_i()
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    gfx.fill(1, 1, 0)
    gfx.circle(40, 10, 8)                         ## round again: every frame starts from the default style
    gfx.segments(3)
    dotAt(0, 0, 1)
    gfx.push()
    gfx.translate(20, 0)
    dotAt(1, 1, 1)
    gfx.pop()
    gfx.begin3d(gfx.camera(0, 0, 10, 0, 0, 0))
    gfx.translate(40, 0, 0)
    gfx.push()                                    ## forgotten in a 3D block, which leaves the move behind
    gfx.end3d()
    gfx.screenshot(SHOT_I)
end

## The frame that forgot a push is whole, and so are the ones after it.
func check_open_push(file, colour)
    var s = image.load(file)
    assert(is(s, 3, 3, colour[1], colour[2], colour[3]), "{file}: the origin")
    var x = if file == SHOT_H then 33 else 23
    var y = if file == SHOT_H then 33 else 3
    assert(not is(s, x, y, 0, 0, 0) and is(s, 50, 50, 0, 0, 0), "{file}: the moved one")
    if file == SHOT_I then
        for a = 0, 7 do
            assert(is(s, math.floor(40 + 6 * math.cos(a * math.PI / 4)), math.floor(10 + 6 * math.sin(a * math.PI / 4)), 1, 1, 0), "a circle, eighth {a}")
        end
    end
    image.free(s)
end

## ── the viewport variables ────────────────────────────────────────────────
func check_viewport()
    gfx.viewport(50, 40)
    assert(W == 50 and H == 40 and CX == 25 and CY == 20 and SIZE == 40)
    gfx.viewport()
    assert(W == 100 and H == 80)
end

func draw()
    frames += 1
    if frames == 1 then
        check_state()
        check_viewport()
        scene_a()
    elseif frames == 2 then
        check_a()
        scene_b()
    elseif frames == 3 then
        check_b()
        scene_c()
    elseif frames == 4 then
        check_c()
        gfx.viewport(40, 40)                      ## takes effect with the next frame
    elseif frames == 5 then
        scene_d()
    elseif frames == 6 then
        check_d()
        gfx.viewport()                            ## takes effect with the next frame
    elseif frames == 7 then
        scene_e()
    elseif frames == 8 then
        check_e()
        scene_f()
    elseif frames == 9 then
        check_f()
        scene_g()
    elseif frames == 10 then
        check_g()
        scene_h()
    elseif frames == 11 then
        check_open_push(SHOT_H, [1, 0, 0])
        scene_i()
    elseif frames == 12 then
        check_open_push(SHOT_I, [0, 0, 1])
        scene_i()
    elseif frames == 13 then
        check_open_push(SHOT_I, [0, 0, 1])
        assert(updates >= 5 and lastDt >= 0)
        var gone = image.fromPattern(["#"])
        image.free(gone)
        expect(refusal(func() gfx.sprite(gone, 1, 2) end), "")        ## an unloaded image draws nothing
        expect(refusal(func() gfx.sprite({}, 1, 2) end), "gfx.sprite: invalid image handle")
        gfx.quit()
    end
end
