## What setup() sets without calling gfx.canvas is still there in draw(): the canvas the engine then opens by itself keeps it. A gfx.canvas
## the program calls drops it.
global frames = 0

func setup()
    gfx.ambient(0.2)
    gfx.viewport(320, 200)
end

## The brightness of a white cube under the light in force.
func lit()
    var img = image.create(20, 20)
    image.beginDraw(img)
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    gfx.begin3d(gfx.camera(0, 0, 5, 0, 0, 0))
    gfx.cube(0, 0, 0, 3, 3, 3)
    gfx.end3d()
    image.endDraw()
    var r, g, b, a = image.getPixel(img, 10, 10)
    image.free(img)
    return r
end

func draw()
    frames += 1
    if frames == 1 then
        assert(math.abs(lit() - 0.2) < 0.02, "the light of setup() is lost: {lit()}")
        assert(W == 320 and H == 200, "the viewport of setup() is lost: {W} x {H}")
        gfx.canvas(300, 250)
        assert(lit() == 1, "gfx.canvas keeps the light: {lit()}")
        assert(W == 300 and H == 250, "gfx.canvas keeps the viewport: {W} x {H}")
        gfx.quit()
    end
end
