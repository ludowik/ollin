## The image module for real: textures, render targets, pixel access, loading. It needs a window and a GL
## context, so it runs under Xvfb with the raylib build (tests/run_gfx.sh) — the headless build has no
## `image` (nil).

const PNG_2X2 = "iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAYAAABytg0kAAAAE0lEQVR4nGP4z8DwHwyBNAgwAABIyQj4ccUx4AAAAABJRU5ErkJggg=="
## One row of 256 pixels, every grey from black to white, one byte for each.
const PNG_GREYS = "iVBORw0KGgoAAAANSUhEUgAAAQAAAAABCAAAAAAUMi+rAAAADUlEQVR42mNkYBzZAACBggEBldWUnAAAAABJRU5ErkJggg=="
const Q = string.fromCode(34)   ## a double quote: a string has no escape for it
const SHOT = "/tmp/ollin_gfx_image_test.png"

global frames = 0

## Runs f() and returns the message it fails with, "" when it does not fail.
func refusal(f)
    var msg = ""
    try
        f()
    catch e
        msg = e
    end
    return msg
end

func near(a, b)
    return math.abs(a - b) < 0.01
end

func pixel_is(img, x, y, r, g, b, a)
    var pr, pg, pb, pa = image.getPixel(img, x, y)
    return near(pr, r) and near(pg, g) and near(pb, b) and near(pa, a)
end

func setup()
    gfx.canvas(64, 48, "image test")
    gfx.antialias(false)   ## the pixels read back from the screenshot must be the drawn ones, not blurred edges
end

## ── loading ────────────────────────────────────────────────────────────────
func check_loading()
    var img = image.loadData("png", PNG_2X2)
    assert(img.width == 2 and img.height == 2)
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1))
    assert(pixel_is(img, 1, 0, 0, 1, 0, 1))
    assert(pixel_is(img, 0, 1, 0, 0, 1, 1))
    assert(pixel_is(img, 1, 1, 1, 1, 1, 0))
    var dotted = image.loadData(".png", PNG_2X2)
    assert(dotted.width == 2)
    assert(refusal(func() image.loadData("png", "") end) == "image.loadData: empty or invalid base64 data")
    assert(refusal(func() image.loadData("png", "AAAA") end) == "image: failed to decode image (ext: .png)")
    assert(refusal(func() image.loadData(5, "AAAA") end) == "image.loadData: expected format string and base64 string")
    assert(refusal(func() image.load(5) end) == "image.load: expected path string")
    assert(refusal(func() image.filter(img) end) == "image.filter: expected img, mode")
    var modes = Q + "nearest" + Q + ", " + Q + "linear" + Q + " or " + Q + "mipmap" + Q
    assert(refusal(func() image.filter(img, 3) end) == "image.filter: expected " + modes)
    assert(refusal(func() image.filter(img, "cubic") end) == "image.filter: unknown mode 'cubic' (expected " + modes + ")")
    assert(refusal(func() image.load("no_such_image.png") end) == "image.load: cannot open 'no_such_image.png'")
    image.free(img)
    image.free(dotted)
end

## ── render targets and pixel access ───────────────────────────────────────
func check_pixels()
    var rt = image.create(8, 6)
    assert(rt.width == 8 and rt.height == 6)
    assert(pixel_is(rt, 0, 0, 0, 0, 0, 0))

    ## setPixel by Color and by components; outside the image is ignored, and reads back transparent.
    image.setPixel(rt, 1, 1, Color(1, 0, 0))
    image.setPixel(rt, 2, 1, 0, 1, 0, 1)
    image.setPixel(rt, 3, 1, 0, 0, 1, 0.5)
    image.setPixel(rt, -1, 0, Color(1, 1, 1))
    image.setPixel(rt, 8, 0, Color(1, 1, 1))
    image.setPixel(rt, 0, 6, Color(1, 1, 1))
    assert(pixel_is(rt, 1, 1, 1, 0, 0, 1))
    assert(pixel_is(rt, 2, 1, 0, 1, 0, 1))
    assert(pixel_is(rt, 3, 1, 0, 0, 1, 0.5))
    assert(pixel_is(rt, -1, 0, 0, 0, 0, 0))
    assert(pixel_is(rt, 8, 0, 0, 0, 0, 0))
    assert(pixel_is(rt, 0, 6, 0, 0, 0, 0))
    assert(refusal(func() image.setPixel(rt, 0, 0, 5) end) == "image: expected Color object")
    image.endPixels(rt)
    image.endPixels(rt)
    assert(pixel_is(rt, 1, 1, 1, 0, 0, 1))

    ## beginPixels / endPixels bracket a batch; mapPixel visits every pixel with its channels, and a
    ## function that returns fewer values leaves the others alone.
    image.beginPixels(rt)
    image.beginPixels(rt)
    image.setPixel(rt, 0, 0, Color(0.5, 0.5, 0.5))
    image.endPixels(rt)
    var visited = 0
    image.mapPixel(rt, func(x, y, r, g, b, a)
        visited += 1
        if x == 0 and y == 0 then
            return 1 - r, 1 - g
        end
    end)
    assert(visited == 48)
    assert(pixel_is(rt, 0, 0, 0.5, 0.5, 0.5, 1))
    assert(pixel_is(rt, 1, 1, 1, 0, 0, 1))
    assert(refusal(func() image.mapPixel(rt, 5) end) == "image.mapPixel: second argument must be a function")
    assert(refusal(func() image.mapPixel(rt) end) == "image.mapPixel: expected img, fn")
    var thrown = refusal(func() image.mapPixel(rt, func(x, y, r, g, b, a) throw "stop" end) end)
    assert(thrown == "stop")
    image.setPixel(rt, 4, 4, Color(0, 1, 1))
    assert(pixel_is(rt, 4, 4, 0, 1, 1, 1))

    ## Drawing INTO the target, then reading it back: the rows come back top-down.
    image.beginDraw(rt)
    gfx.clear(0, 0, 1)
    gfx.fill(1, 1, 0)
    gfx.noStroke()
    gfx.rect(0, 0, 4, 3)
    image.endDraw()
    assert(pixel_is(rt, 1, 1, 1, 1, 0, 1))
    assert(pixel_is(rt, 6, 5, 0, 0, 1, 1))
    image.setPixel(rt, 7, 0, Color(1, 0, 0))
    assert(pixel_is(rt, 7, 0, 1, 0, 0, 1))
    assert(pixel_is(rt, 1, 1, 1, 1, 0, 1))
    image.free(rt)
    image.free(rt)
    image.free(5)
    image.free()
    assert(refusal(func() image.getPixel(rt, 0, 0) end) == "image.getPixel: expected image handle")

    ## The checks every function makes on its arguments.
    assert(refusal(func() image.getPixel({}, 0, 0) end) == "image.getPixel: expected image handle")
    assert(refusal(func() image.getPixel() end) == "image.getPixel: expected img, x, y")
    assert(refusal(func() image.setPixel() end) == "image.setPixel: expected img, x, y, color")
    assert(refusal(func() image.draw() end) == "image.draw: expected img, x, y")
    assert(refusal(func() image.beginDraw() end) == "image.beginDraw: expected image handle")
    assert(refusal(func() image.beginPixels() end) == "image.beginPixels: expected image handle")
    assert(refusal(func() image.endPixels() end) == "image.endPixels: expected image handle")
    assert(refusal(func() image.create(4) end) <> "")
    for size in [[0, 4], [4, -5], [1e9, 4], [math.sqrt(-1), 4]] do
        assert(refusal(func() image.create(size[1], size[2]) end) == "image.create: the width and the height must be between 1 and 16384")
    end
    var loaded = image.loadData("png", PNG_2X2)
    assert(refusal(func() image.beginDraw(loaded) end) == "image.beginDraw: not a render texture — use image.create()")
    ## Writing into a loaded image: its pixels are read back from the GPU first, then the write is kept.
    image.setPixel(loaded, 0, 0, Color(0, 0, 0))
    image.endPixels(loaded)
    assert(pixel_is(loaded, 0, 0, 0, 0, 0, 1))
    assert(pixel_is(loaded, 1, 0, 0, 1, 0, 1))
    image.free(loaded)
    ## The pixels that nobody wrote keep their grey, on the graphics card too.
    var greys = image.loadData("png", PNG_GREYS)
    image.setPixel(greys, 0, 0, Color(1, 0, 0))
    image.endPixels(greys)
    var seen = image.create(256, 1)
    image.beginDraw(seen)
    image.draw(greys, 0, 0)
    image.endDraw()
    assert(pixel_is(seen, 0, 0, 1, 0, 0, 1))
    for x = 1, 255 do
        var r, g, b, a = image.getPixel(seen, x, 0)
        assert(math.round(r * 255) == x, "grey {x}")
    end
    image.free(greys)
    image.free(seen)
    assert(refusal(func() image.load("tests") end) == "image.load: cannot open 'tests'")          ## a folder
    assert(refusal(func() image.load("tests/run.sh") end) == "image.load: cannot decode 'tests/run.sh'")
end

## ── every pixel at once ───────────────────────────────────────────────────
func check_set_pixels()
    const RED = Color(1, 0, 0)
    const HALF_BLUE = Color(0, 0, 1, 0.5)
    var img = image.create(3, 2)

    ## Row by row from the top left; Colors, then the keys of a palette: an array counts from 1, a map takes any key.
    image.setPixels(img, [RED, HALF_BLUE, HALF_BLUE, HALF_BLUE, HALF_BLUE, RED])
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 1, 0, 0, 0, 1, 0.5))
    assert(pixel_is(img, 2, 1, 1, 0, 0, 1) and pixel_is(img, 0, 1, 0, 0, 1, 0.5))
    image.setPixels(img, [2, 1, 1, 1, 1, 1], [RED, HALF_BLUE])
    assert(pixel_is(img, 0, 0, 0, 0, 1, 0.5) and pixel_is(img, 1, 0, 1, 0, 0, 1))
    image.setPixels(img, [0, -7, 1000, "x", 1.5, 0], {[0]: RED, [-7]: HALF_BLUE, [1000]: Color(0, 1, 0), x: Color(1, 1, 1), [1.5]: Color(0, 0, 0)})
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 1, 0, 0, 0, 1, 0.5) and pixel_is(img, 2, 0, 0, 1, 0, 1))
    assert(pixel_is(img, 0, 1, 1, 1, 1, 1) and pixel_is(img, 1, 1, 0, 0, 0, 1) and pixel_is(img, 2, 1, 1, 0, 0, 1))
    var many = [HALF_BLUE].repeat(300)
    many[299] = RED
    image.setPixels(img, [299, 300, 255, 256, 257, 299], many)
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 1, 0, 0, 0, 1, 0.5) and pixel_is(img, 2, 1, 1, 0, 0, 1))
    image.setPixels(img, [RED].repeat(6), nil)

    ## A value whose palette entry is an array stands for several pixels, and a row may be given: the others stay.
    image.setPixels(img, [1, 2, 1, 2], [[RED, HALF_BLUE], RED])
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 1, 0, 0, 0, 1, 0.5) and pixel_is(img, 2, 0, 1, 0, 0, 1) and pixel_is(img, 1, 1, 0, 0, 1, 0.5))
    image.setPixels(img, [2000], {[2000]: [HALF_BLUE, HALF_BLUE, RED]}, 1)
    assert(pixel_is(img, 1, 0, 0, 0, 1, 0.5) and pixel_is(img, 0, 1, 0, 0, 1, 0.5) and pixel_is(img, 2, 1, 1, 0, 0, 1))
    image.setPixels(img, [RED, RED, RED], nil, 0)
    assert(pixel_is(img, 1, 0, 1, 0, 0, 1) and pixel_is(img, 1, 1, 0, 0, 1, 0.5))
    const BY_PAIRS = [[RED, RED]]
    assert(refusal(func() image.setPixels(img, [1, 1], BY_PAIRS) end) == "image.setPixels: expected 6 values (3 x 2), got 4")
    assert(refusal(func() image.setPixels(img, [1], BY_PAIRS, 1) end) == "image.setPixels: expected whole rows of 3 pixels, at most 3 (3 x 1), got 2")
    assert(refusal(func() image.setPixels(img, [1, 1, 1], BY_PAIRS, 1) end) == "image.setPixels: expected whole rows of 3 pixels, at most 3 (3 x 1), got 6")
    assert(refusal(func() image.setPixels(img, [1], [[RED, 3]], 0) end) == "image.setPixels: value 1 has no Color in the palette")
    assert(refusal(func() image.setPixels(img, [1], [[]], 0) end) == "image.setPixels: value 1 has no Color in the palette")
    for bad in [-1, 2, 0.5, "0"] do
        assert(refusal(func() image.setPixels(img, [RED, RED, RED], nil, bad) end) == "image.setPixels: the first row must be an integer from 0 to 1")
    end
    image.setPixels(img, [RED].repeat(6))

    ## A refusal writes nothing.
    const FN = "image.setPixels: "
    assert(refusal(func() image.setPixels(img) end) == FN + "expected img, values")
    assert(refusal(func() image.setPixels({}, []) end) == FN + "expected image handle")
    assert(refusal(func() image.setPixels(img, "abcdef") end) == FN + "the values must be an array, one per pixel")
    assert(refusal(func() image.setPixels(img, [1, 1, 1, 1, 1, 1], 5) end) == FN + "the palette must be an array or a map of Colors")
    assert(refusal(func() image.setPixels(img, [RED]) end) == FN + "expected 6 values (3 x 2), got 1")
    assert(refusal(func() image.setPixels(img, [HALF_BLUE].repeat(7)) end) == FN + "expected 6 values (3 x 2), got 7")
    assert(refusal(func() image.setPixels(img, [HALF_BLUE, 4, RED, RED, RED, RED]) end) == FN + "value 2 is not a Color")
    for bad in [0, 2, -1, 1.5, "1", true] do
        assert(refusal(func() image.setPixels(img, [1, 1, 1, 1, 1, bad], [HALF_BLUE]) end) == FN + "value 6 has no Color in the palette")
    end
    assert(refusal(func() image.setPixels(img, [1, 1, 1, 1, nil, 1], {[1]: HALF_BLUE}) end) == FN + "value 5 has no Color in the palette")
    assert(refusal(func() image.setPixels(img, [1, 1, 1, 1, 1, 2], {[1]: HALF_BLUE, [2]: "red"}) end) == FN + "value 6 has no Color in the palette")
    for i = 0, 5 do
        assert(pixel_is(img, i % 3, i // 3, 1, 0, 0, 1))
    end

    ## Colours of their own for each row: the palette then holds their numbers.
    var rowsOfColors = [[RED, HALF_BLUE], [HALF_BLUE, RED]]
    image.setPixels(img, [7, 8, 7, 8], {[7]: [1], [8]: [2, 1]}, 0, rowsOfColors)
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 1, 0, 0, 0, 1, 0.5) and pixel_is(img, 2, 0, 1, 0, 0, 1))
    assert(pixel_is(img, 0, 1, 0, 0, 1, 0.5) and pixel_is(img, 1, 1, 1, 0, 0, 1) and pixel_is(img, 2, 1, 0, 0, 1, 0.5))
    image.setPixels(img, [2, 2, 2], nil, 1, [[RED, HALF_BLUE]])
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 0, 1, 0, 0, 1, 0.5))
    assert(refusal(func() image.setPixels(img, [1, 1, 3, 1, 1, 1], nil, 0, rowsOfColors) end) == FN + "row 1 has no color 3")
    assert(refusal(func() image.setPixels(img, [1].repeat(6), nil, 0, [[RED]]) end) == FN + "no Colors for row 2")
    assert(refusal(func() image.setPixels(img, [1].repeat(6), nil, 0, [[RED], ["red"]]) end) == FN + "color 1 of row 2 is not a Color")
    assert(refusal(func() image.setPixels(img, [RED].repeat(6), nil, 0, rowsOfColors) end) == FN + "value 1 is not a number of a color")

    ## Between beginPixels and endPixels, and over what was drawn into the target.
    image.beginPixels(img)
    image.setPixels(img, [HALF_BLUE].repeat(6))
    image.setPixel(img, 1, 1, RED)
    image.endPixels(img)
    assert(pixel_is(img, 1, 1, 1, 0, 0, 1) and pixel_is(img, 0, 0, 0, 0, 1, 0.5))
    image.beginDraw(img)
    gfx.clear(0, 1, 0)
    image.endDraw()
    image.setPixels(img, [1, 1, 1, 2, 2, 2], [RED, HALF_BLUE])
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 0, 1, 0, 0, 1, 0.5))

    ## Drawing over pixels that were written leaves the others where they are.
    image.beginDraw(img)
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    gfx.rect(2, 0, 1, 1)
    image.endDraw()
    assert(pixel_is(img, 0, 0, 1, 0, 0, 1) and pixel_is(img, 0, 1, 0, 0, 1, 0.5) and pixel_is(img, 2, 0, 1, 1, 1, 1))
    image.free(img)

    var loaded = image.loadData("png", PNG_2X2)
    image.setPixels(loaded, [2, 1, 1, 1], [RED, HALF_BLUE])
    assert(pixel_is(loaded, 0, 0, 0, 0, 1, 0.5) and pixel_is(loaded, 1, 1, 1, 0, 0, 1))
    image.free(loaded)
end

## ── sprites from a pattern ────────────────────────────────────────────────
func check_patterns()
    var plain = image.fromPattern(["#.", ".#"])
    assert(plain.width == 2 and plain.height == 2)
    assert(pixel_is(plain, 0, 0, 1, 1, 1, 1))
    assert(pixel_is(plain, 1, 0, 0, 0, 0, 0))
    assert(pixel_is(plain, 1, 1, 1, 1, 1, 1))
    var painted = image.fromPattern(["o #", "#o "], {"#": Color(0, 0, 1), "o": Color(1, 0.4, 0.4)})
    assert(painted.width == 3 and painted.height == 2)
    assert(pixel_is(painted, 0, 0, 1, 0.4, 0.4, 1))
    assert(pixel_is(painted, 1, 0, 0, 0, 0, 0))
    assert(pixel_is(painted, 2, 0, 0, 0, 1, 1))
    assert(pixel_is(painted, 0, 1, 0, 0, 1, 1))
    var viaNil = image.fromPattern(["#"], nil)
    assert(pixel_is(viaNil, 0, 0, 1, 1, 1, 1))
    assert(refusal(func() image.fromPattern() end) == "image.fromPattern: expected an array of strings, one per row")
    assert(refusal(func() image.fromPattern([]) end) == "image.fromPattern: the pattern has no row")
    assert(refusal(func() image.fromPattern(["#", 5]) end) == "image.fromPattern: row 2 is not a string")
    assert(refusal(func() image.fromPattern(["##", "#"]) end) == "image.fromPattern: row 2 is 1 characters wide, row 1 is 2")
    assert(refusal(func() image.fromPattern([""]) end) == "image.fromPattern: the rows are empty")
    assert(refusal(func() image.fromPattern(["#"], 5) end) == "image.fromPattern: the palette must be a map of character to Color")
    assert(refusal(func() image.fromPattern(["#x"], {"#": Color(1, 1, 1)}) end) == "image.fromPattern: 'x' at row 1, column 2 is not in the palette")
    image.free(plain)
    image.free(painted)
    image.free(viaNil)
end

## ── drawing images on the screen ──────────────────────────────────────────
global stamp = nil
global ramp = nil
global blended = nil
global mipped = nil
global target = nil
global repainted = nil
global drawnOver = nil

func prepare_images()
    stamp = image.fromPattern(["##", "##"], {"#": Color(1, 0, 0)})
    ramp = image.fromPattern(["ab"], {"a": Color(1, 0, 0), "b": Color(0, 0, 1)})
    blended = image.fromPattern(["ab"], {"a": Color(1, 0, 0), "b": Color(0, 0, 1)})
    mipped = image.fromPattern(["ab"], {"a": Color(1, 0, 0), "b": Color(0, 0, 1)})
    image.filter(blended, "linear")
    image.filter(mipped, "mipmap")
    image.filter(ramp, "linear")
    image.filter(ramp, "nearest")                        ## and back
    target = image.create(4, 4)
    image.beginDraw(target)
    gfx.clear(0, 1, 0)
    image.endDraw()
end

func draw_images()
    gfx.clear(0, 0, 0)
    image.draw(stamp, 2, 2)                              ## its own size
    image.draw(stamp, 10, 2, 6, 6)                       ## stretched
    image.draw(stamp, 20, 2, 4, 4, Color(0, 0, 1))       ## an explicit tint
    gfx.tint(0.5, 0.5, 0.5)
    image.draw(stamp, 30, 2)                             ## the global tint
    gfx.noTint()
    gfx.spriteMode("center")
    image.draw(stamp, 44, 10, 8, 8)                      ## anchored by its centre
    gfx.spriteMode("corner")
    image.draw(target, 2, 20, 8, 8)                      ## a render target, rows flipped back
    gfx.sprite(stamp, 14, 20, 4, 4)
    image.draw(ramp, 0, 34, 40, 4)                       ## nearest: two flat halves
    image.draw(blended, 0, 39, 40, 4)                    ## linear: a ramp from red to blue between the pixel centres
    image.draw(mipped, 0, 44, 40, 3)                     ## mipmap: the same, seen bigger than it is
    image.setPixels(repainted, [Color(1, 0, 0)])
    image.draw(repainted, 24, 20, 4, 4)                  ## the same image twice in a frame, each time with the pixels it had
    image.setPixels(repainted, [Color(0, 0, 1)])
    image.draw(repainted, 30, 20, 4, 4)
    image.setPixels(drawnOver, [1, 2], [Color(1, 0, 0), Color(0, 0, 1)])
    image.draw(drawnOver, 36, 20, 4, 8)                  ## drawn, then drawn into: the first one stays the right way up
    image.beginDraw(drawnOver)
    image.endDraw()
    image.draw(drawnOver, 42, 20, 4, 8)
    gfx.screenshot(SHOT)
end

## A photo is kept without an alpha channel: what is written there is drawn all the same.
func check_photo()
    var photo = image.load("docs/samples/gameboy/menu.jpg")
    for y = 0, 9 do
        for x = 0, photo.width - 1 do
            image.setPixel(photo, x, y, 1, 0, 0, 1)
        end
    end
    var copy = image.create(20, 20)
    image.beginDraw(copy)
    image.draw(photo, 0, 0)
    image.endDraw(copy)
    assert(pixel_is(copy, 5, 5, 1, 0, 0, 1) and pixel_is(copy, 19, 9, 1, 0, 0, 1))
    assert(not pixel_is(copy, 5, 15, 1, 0, 0, 1))
    image.free(copy)
    image.free(photo)
end

func draw()
    frames += 1
    if frames == 1 then
        check_loading()
        check_pixels()
        check_set_pixels()
        check_photo()
        repainted = image.create(1, 1)
        drawnOver = image.create(1, 2)
        check_patterns()
        prepare_images()
    end
    draw_images()
    if frames == 3 then
        ## The screenshot written at the end of frame 2 is a PNG on disk: image.load reads it back.
        var shot = image.load(SHOT)
        assert(shot.width >= 64 and shot.height >= 48)
        assert(pixel_is(shot, 3, 3, 1, 0, 0, 1))
        assert(pixel_is(shot, 12, 4, 1, 0, 0, 1))
        assert(pixel_is(shot, 22, 4, 0, 0, 0, 1))
        assert(pixel_is(shot, 31, 3, 0.5, 0, 0, 1))
        assert(pixel_is(shot, 44, 10, 1, 0, 0, 1))
        assert(pixel_is(shot, 5, 23, 0, 1, 0, 1))
        assert(pixel_is(shot, 15, 21, 1, 0, 0, 1))
        assert(pixel_is(shot, 25, 21, 1, 0, 0, 1) and pixel_is(shot, 31, 21, 0, 0, 1, 1))
        for x in [37, 43] do
            assert(pixel_is(shot, x, 21, 1, 0, 0, 1) and pixel_is(shot, x, 26, 0, 0, 1, 1), "rows at {x}")
        end
        assert(pixel_is(shot, 60, 44, 0, 0, 0, 1))
        assert(pixel_is(shot, 18, 35, 1, 0, 0, 1) and pixel_is(shot, 22, 35, 0, 0, 1, 1))
        var mr, mg, mb, ma = image.getPixel(shot, 20, 40)
        assert(mr > 0.3 and mr < 0.7 and mb > 0.3 and mb < 0.7)
        var lr, lg, lb, la = image.getPixel(shot, 10, 40)
        assert(lr > 0.9, "left {lr} {lg} {lb} {la}")
        mr, mg, mb, ma = image.getPixel(shot, 20, 45)
        assert(mr > 0.3 and mr < 0.7 and mb > 0.3 and mb < 0.7)
        image.free(shot)
        gfx.quit()
    end
end
