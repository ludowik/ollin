## The drawing contexts: the screen has one and so has each image being drawn into, with its own size, style, transform and 3D block, and
## the one below comes back exactly as it was. It needs a window: Xvfb with the raylib build (tests/run_gfx.sh).

const SHOT = "/tmp/ollin_gfx_context_test_"

global frames = 0
global a = nil
global b = nil
global big = nil
global cam = nil

func setup()
    gfx.canvas(100, 80, "context test")
    gfx.antialias(false)
    a = image.create(20, 20)
    b = image.create(20, 20)
    big = image.create(160, 160)
    cam = gfx.camera(0, 0, 10, 0, 0, 0)
end

func is(img, x, y, r, g, b)
    var pr, pg, pb = image.getPixel(img, x, y)
    return math.abs(pr - r) < 0.01 and math.abs(pg - g) < 0.01 and math.abs(pb - b) < 0.01
end

func refused(what, message)
    var said = nil
    try
        what()
    catch e
        said = "{e}"
    end
    assert(said <> nil and string.find(said, message) <> nil, "{message}: {said}")
end

func fresh()
    gfx.clear(0, 0, 0)
    gfx.noStroke()
end

## An image drawn into while another is
func nested()
    fresh()
    gfx.fill(1, 0, 0)
    gfx.fontSize(30)
    gfx.rectMode("center")
    image.beginDraw(a)
    gfx.clear(0, 0, 0)
    assert(gfx.fontSize() == 30, "an image starts from the style in force")
    gfx.fill(0, 1, 0)
    gfx.fontSize(10)
    gfx.rectMode("corner")
    gfx.push()
    gfx.translate(5, 5)
    image.beginDraw(b)
    gfx.clear(0, 0, 1)
    gfx.pop()                               ## not b's: the push of a stays
    gfx.push()                              ## left open
    gfx.translate(3, 3)
    gfx.fill(1, 1, 1)
    gfx.rect(0, 0, 2, 2)
    image.endDraw()
    gfx.rect(0, 0, 4, 4)
    gfx.pop()
    gfx.rect(15, 15, 5, 5)
    image.endDraw()
    assert(gfx.fontSize() == 30, "the style is back after endDraw")
    image.endDraw()                         ## one too many changes nothing
    gfx.rect(50, 40, 20, 20)
    assert(is(b, 4, 4, 1, 1, 1) and is(b, 10, 10, 0, 0, 1), "b has its own transform")
    assert(is(a, 6, 6, 0, 1, 0) and is(a, 1, 1, 0, 0, 0), "a goes on after b, with the transform it had")
    assert(is(a, 17, 17, 0, 1, 0), "and pops its own push")
end

func nested_shot(s)
    assert(is(s, 42, 32, 1, 0, 0) and is(s, 58, 48, 1, 0, 0), "the screen has its colour and its anchor back")
    assert(is(s, 6, 6, 0, 0, 0), "nothing meant for an image went to the screen")
end

## An image drawn, in 3D, in the middle of a 3D block
func in_3d()
    fresh()
    gfx.begin3d(cam)
    gfx.fill(1, 0, 0)
    gfx.sphere(-2, 0, 0, 1)
    image.beginDraw(a)
    gfx.clear(0, 0, 0)
    gfx.fill(0, 1, 0)
    gfx.rect(0, 0, 5, 5)
    gfx.begin3d(gfx.camera(0, 0, 3, 0, 0, 0))
    gfx.sphere(0, 0, 0, 1)
    var x, y = gfx.project(cam, 0, 0, 0)
    assert(x == 10 and y == 10, "the middle of the image: {x}, {y}")
    image.endDraw()                         ## end3d forgotten
    gfx.push()
    gfx.translate(2, 0, 0)
    gfx.sphere(0, 0, 0, 1)
    gfx.fill(0, 0, 1)
    gfx.sphere(2, 0, -10, 1.5)              ## behind it, seen from the camera
    gfx.pop()
    gfx.end3d()
    gfx.fill(1, 1, 1)
    gfx.rect(0, 0, 5, 5)
    assert(is(a, 2, 2, 0, 1, 0) and is(a, 10, 10, 0, 1, 0) and is(a, 19, 0, 0, 0, 0), "a 2D and a 3D drawing in the image")
end

func in_3d_shot(s)
    var x, y = gfx.project(cam, 2, 0, 0)
    assert(is(s, math.floor(x), 40, 1, 0, 0) and is(s, math.floor(100 - x), 40, 1, 0, 0), "the block goes on, with its camera")
    assert(is(s, 2, 2, 1, 1, 1), "and the 2D after it")
end

## An image left open at the end of draw(): the next frame shows all the same
func left_open()
    fresh()
    gfx.fill(1, 0, 0)
    gfx.rect(10, 10, 20, 20)
    image.beginDraw(a)
    gfx.begin3d(cam)
    gfx.push()
    gfx.translate(5, 5)
end

func left_open_shot(s)
    assert(is(s, 15, 15, 1, 0, 0), "the frame is shown")
end

## A fade covers the whole surface, whatever the size of the canvas
func fade()
    fresh()
    image.beginDraw(big)
    gfx.clear(1, 1, 1)
    gfx.clear(0, 0, 0, 0.5)
    image.endDraw()
    var r = image.getPixel(big, 155, 155)
    assert(r > 0.4 and r < 0.6, "the corner fades: {r}")
    gfx.viewport(200, 200)                  ## from the next frame on
end

## The 3D has the proportions of the viewport, and what tells where a point lands knows it
func viewport()
    fresh()
    gfx.fill(1, 0, 0)
    gfx.begin3d(cam)
    gfx.sphere(0, 0, 0, 2)
    gfx.end3d()
    var x, y = gfx.project(cam, 0, 0, 0)
    assert(x == 100 and y == 100, "the middle of the viewport: {x}, {y}")
end

func viewport_shot(s)
    var across = 0
    var down = 0
    for i = 0, 79 do
        across += if is(s, i + 10, 40, 1, 0, 0) then 1 else 0
        down += if is(s, 50, i, 1, 0, 0) then 1 else 0
    end
    assert(down > 20 and math.abs(across - down) <= 1, "a sphere is round: {across} by {down}")
end

## A 3D block and an image inside a push: the transform is given back, and does not pile up from one frame to the next
func in_a_push()
    fresh()
    gfx.fill(1, 0, 0)
    gfx.push()
    gfx.translate(20, 0)
    gfx.begin3d(cam)
    gfx.end3d()
    gfx.rect(0, 0, 5, 5)
    image.beginDraw(a)
    gfx.begin3d(cam)
    gfx.end3d()
    image.endDraw()
    gfx.rect(20, 0, 5, 5)
    gfx.pop()
    gfx.push()
    gfx.rect(0, 0, 5, 5)
    gfx.pop()
end

func in_a_push_shot(s)
    assert(is(s, 22, 2, 1, 0, 0) and is(s, 42, 2, 1, 0, 0), "the transform goes on after the block")
    assert(is(s, 2, 2, 1, 0, 0), "and ends with its pop")
end

func cube(x)
    gfx.cube(x, 0, 0, 1, 1, 1)
end

## A chunk recorded around an image, another chunk or a 3D block keeps all its solids
func chunks()
    fresh()
    gfx.fill(1, 0, 0)
    gfx.beginChunk()
    cube(0)
    image.beginDraw(a)
    gfx.beginChunk()
    cube(0)
    assert(gfx.endChunk().count == 1, "an image records its own chunk")
    image.endDraw()
    gfx.begin3d(cam)
    cube(2)
    refused(gfx.endChunk, "call gfx.end3d first")
    gfx.end3d()
    var c = gfx.endChunk()
    assert(c.count == 2, "nothing is lost: {c.count}")
    gfx.begin3d(cam)
    gfx.beginChunk()
    refused(gfx.end3d, "call gfx.endChunk first")
    gfx.endChunk()
    gfx.end3d()
end

## The last camera answers after its block, even when the block was in an image
func culling()
    fresh()
    gfx.begin3d(gfx.camera(0, 0, 10, 0, 0, 20))
    gfx.end3d()
    assert(not gfx.inFrustum(0, 0, 0, 0.1), "behind the camera")
    image.beginDraw(a)
    assert(not gfx.inFrustum(0, 0, 0, 0.1), "an image starts from the last camera")
    gfx.begin3d(cam)
    gfx.end3d()
    image.endDraw()
    assert(gfx.inFrustum(0, 0, 0, 0.1), "the camera of the image is the last one")
end

## The pixels of an image being drawn into: read as they are now, never written
func pixels()
    fresh()
    image.beginDraw(a)
    gfx.clear(0, 0, 0)
    assert(is(a, 5, 5, 0, 0, 0), "nothing drawn yet")
    gfx.fill(1, 0, 0)
    gfx.rect(0, 0, 10, 10)
    assert(is(a, 5, 5, 1, 0, 0), "what was drawn since the last reading")
    refused(func() image.setPixel(a, 0, 0, 1, 1, 1) end, "image.setPixel: the image is being drawn into")
    refused(func() image.setPixels(a, []) end, "image.setPixels: the image is being drawn into")
    refused(func() image.beginPixels(a) end, "image.beginPixels: the image is being drawn into")
    refused(func() image.mapPixel(a, func(x, y) return 0 end) end, "image.mapPixel: the image is being drawn into")
    gfx.rect(10, 10, 10, 10)
    image.endDraw()
    assert(is(a, 15, 15, 1, 0, 0) and is(a, 5, 15, 0, 0, 0), "and what came after")
end

func many_pushes()
    for i = 1, 60 do
        gfx.push()
    end
end

func refusals()
    fresh()
    refused(many_pushes, "is a gfx.pop missing?")
    gfx.clear(1, 1, 1, 0.5)                 ## the fade has a push of its own
    refused(func() gfx.begin3d(cam) end, "is a gfx.pop missing?")
    refused(func() image.beginDraw(a) end, "is a gfx.pop missing?")
    for i = 1, 60 do
        gfx.pop()
    end
    image.beginDraw(a)
    refused(func() image.free(a) end, "being drawn into")
    image.beginDraw(b)
    refused(func() image.free(a) end, "being drawn into")
    image.endDraw()
    image.endDraw()
    image.free(b)
    gfx.fill(1, 0, 0)
    gfx.rect(10, 10, 20, 20)
end

func refusals_shot(s)
    assert(is(s, 15, 15, 1, 0, 0), "the pushes are undone")
end

const SCENES = [[nested, nested_shot], [in_3d, in_3d_shot], [left_open, left_open_shot], [in_a_push, in_a_push_shot],
                [in_a_push, in_a_push_shot], [chunks, nil], [culling, nil], [pixels, nil], [refusals, refusals_shot],
                [fade, nil], [viewport, viewport_shot]]

func draw()
    frames += 1
    if frames > 1 and SCENES[frames - 1][2] <> nil then
        var shot = image.load("{SHOT}{frames - 1}.png")
        SCENES[frames - 1][2](shot)
        image.free(shot)
    end
    if frames > #SCENES then
        gfx.quit()
        return
    end
    gfx.screenshot("{SHOT}{frames}.png")
    SCENES[frames][1]()
end
