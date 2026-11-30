## Perlin noise drawn pixel by pixel: a buffer of square cells (math.noise, the third dimension being
## time) recomputed every frame, then scaled up to the window: a smooth animated field.
const CELL = 7        ## the side of a cell of the buffer in pixels of the window: square, whatever the shape of the window
const SCALE = 0.044   ## small = broader blobs

global canvas = nil
global lowW = 0
global lowH = 0

## The buffer for a window of w x h, one cell for each CELL pixels each way, so that the noise is as tall as it is wide.
func makeBuffer(w, h)
    if canvas <> nil then
        image.free(canvas)
    end
    lowW = math.ceil(w / CELL)
    lowH = math.ceil(h / CELL)
    canvas = image.create(lowW, lowH)
end

func setup()
    gfx.canvas(W, H, "Perlin per pixel")
    gfx.fitArea()
    math.noiseSeed(7)
    ## The buffer is a texture, so it is built once the window exists.
    makeBuffer(W, H)
end

func window.resized(w, h)
    makeBuffer(w, h)
end

func draw()
    var t = elapsedTime * 0.3
    image.beginPixels(canvas)
    for y = 0, lowH-1 do
        var ny = y * SCALE
        for x = 0, lowW-1 do
            var n = math.noise(x * SCALE, ny, t)
            var v = math.clamp((n - 0.5) * 2.0 + 0.5, 0, 1)   ## stretches the contrast; the noise is tight around 0.5
            image.setPixel(canvas, x, y, 0.1 + 0.9 * v * v, 0.2 + 0.8 * v, 0.4 + 0.6 * v, 1)   ## a gradient from blue through cyan to white
        end
    end
    image.endPixels(canvas)

    gfx.clear(palette.BLACK)
    image.draw(canvas, 0, 0, lowW * CELL, lowH * CELL)
    gfx.stroke(Color(1, 1, 1))
    gfx.text("Perlin per pixel", 12, 12)
end
