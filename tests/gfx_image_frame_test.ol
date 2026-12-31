## image.beginDraw / image.endDraw inside draw(): a render texture drawn into during a frame must give the frame's own target back, with the
## transform the program had, so what draw() does afterwards still lands in the frame (raylib's EndTextureMode goes to the screen, and the
## composed frame then missed everything drawn after it) — and a pixel read-back made there must not take the frame's target away either. It needs a window: Xvfb with the raylib build (tests/run_gfx.sh).

const SHOT = "/tmp/ollin_gfx_image_frame_test.png"

global frames = 0
global rt = nil

func near(a, b)
    return math.abs(a - b) < 0.01
end

func pixel_is(img, x, y, r, g, b)
    var pr, pg, pb, pa = image.getPixel(img, x, y)
    return near(pr, r) and near(pg, g) and near(pb, b)
end

func setup()
    gfx.canvas(64, 48, "image frame test")
    gfx.antialias(false)
    rt = image.create(8, 8)
end

func draw()
    frames += 1
    gfx.clear(0, 0, 1)                      ## blue, before the nested block
    image.beginDraw(rt)
    gfx.clear(0, 1, 0)
    image.endDraw()
    var gr, gg, gb, ga = image.getPixel(rt, 1, 1)    ## a read-back inside draw(), on a context that does it through a framebuffer of its own
    assert(near(gr, 0) and near(gg, 1) and near(gb, 0), "the render texture reads back what was drawn into it")
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.rect(0, 0, 10, 10)                  ## red, after it
    image.draw(rt, 20, 20, 10, 10)          ## the texture drawn in the frame: green
    gfx.push()
    gfx.translate(40, 30)
    image.beginDraw(rt)
    gfx.clear(1, 1, 0)
    gfx.noStroke()
    gfx.fill(0, 0, 1)
    gfx.rect(4, 4, 4, 4)                    ## the transform around the block is not the image's
    image.endDraw()
    var yr, yg, yb, ya = image.getPixel(rt, 1, 1)   ## and again under a transform: the read must give back the frame target AND its matrix
    assert(near(yr, 1) and near(yg, 1) and near(yb, 0), "the second read sees the new clear")
    var br, bg, bb, ba = image.getPixel(rt, 6, 6)
    assert(near(br, 0) and near(bb, 1), "what is drawn in an image inside a push lands in it")
    gfx.fill(1, 1, 1)
    gfx.rect(0, 0, 6, 6)                    ## white, with the translation still in force: at 40, 30
    gfx.pop()
    var made = image.create(6, 6)           ## neither making an image...
    gfx.fill(1, 0, 1)
    gfx.rect(0, 40, 4, 4)
    image.beginDraw(made)
    gfx.clear(0, 1, 1)
    var other = image.fromPattern(["##", "##"])   ## (inside another one's drawing too)
    image.free(other)
    gfx.rect(0, 0, 3, 6)
    image.endDraw()
    image.draw(made, 10, 40)
    var spare = image.create(6, 6)
    var brief = image.fromPattern(["####", "####", "####", "####"])
    image.draw(brief, 30, 40)
    image.free(brief)                       ## drawn, then freed: it shows all the same
    image.free(spare)                       ## ...nor freeing one takes the target away
    gfx.rect(20, 40, 4, 4)
    gfx.screenshot(SHOT)
    if frames == 3 then
        var shot = image.load(SHOT)
        assert(pixel_is(shot, 5, 5, 1, 0, 0), "what is drawn after endDraw is in the frame")
        assert(pixel_is(shot, 25, 25, 0, 1, 0), "the render texture drawn in the frame shows")
        assert(pixel_is(shot, 55, 5, 0, 0, 1), "and what was drawn before the nested block is kept")
        assert(pixel_is(shot, 43, 33, 1, 1, 1), "the transform in force at beginDraw is back after endDraw")
        assert(pixel_is(shot, 3, 33, 0, 0, 1), "and nothing is drawn where the translation was not")
        assert(pixel_is(shot, 2, 42, 1, 0, 1), "what is drawn after image.create is in the frame")
        assert(pixel_is(shot, 11, 43, 1, 0, 1), "what is drawn in an image after making and freeing another is in it")
        assert(pixel_is(shot, 15, 43, 0, 1, 1), "over what it held")
        assert(pixel_is(shot, 22, 42, 1, 0, 1), "what is drawn after image.free is in the frame")
        assert(pixel_is(shot, 32, 42, 1, 1, 1), "an image freed after being drawn is in the frame")
        image.free(shot)
        gfx.quit()
    end
end
