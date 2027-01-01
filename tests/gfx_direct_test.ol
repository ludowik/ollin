## Outside gfx.run: a window closed and opened again, frames driven by hand, and what the top level left open when the loop starts. It
## needs a window: Xvfb with the raylib build (tests/run_gfx.sh).

const SHOT = "/tmp/ollin_gfx_direct_test_"

global frames = 0

func red(img, x, y)
    return image.getPixel(img, x, y) > 0.5
end

## A frame driven by hand, after an image: the 3D has the proportions of the window
gfx.canvas(200, 100, "direct test")
image.beginDraw(image.create(20, 20))
image.endDraw()
for i = 1, 3 do
    gfx.beginDraw()
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.begin3d(gfx.camera(0, 0, 10, 0, 0, 0))
    gfx.sphere(0, 0, 0, 2)
    gfx.end3d()
    if i == 2 then gfx.screenshot("{SHOT}hand.png") end
    gfx.endDraw()
end
assert(gfx.fps() > 0, "the rate is counted without gfx.run too")
var hand = image.load("{SHOT}hand.png")
var across = 0
var down = 0
for i = 0, 99 do
    across += if red(hand, i + 50, 50) then 1 else 0
    down += if red(hand, 100, i) then 1 else 0
end
assert(down > 20 and math.abs(across - down) <= 1, "a sphere is round: {across} by {down}")

## Closed with an image and a push open, then opened again
gfx.push()
image.beginDraw(image.create(20, 20))
gfx.close()
gfx.canvas(100, 80, "opened again")

## Left open before the loop: the first frame, the only one, goes to the screen all the same
gfx.translate(30, 30)
image.beginDraw(image.create(20, 20))

func draw()
    gfx.noLoop()
    gfx.clear(0, 0, 0)
    gfx.fill(1, 0, 0)
    gfx.rect(0, 0, 10, 10)
    gfx.screenshot("{SHOT}first.png")
end

func update(dt)
    frames += 1
    if frames == 4 then
        var first = image.load("{SHOT}first.png")
        assert(red(first, 5, 5) and not red(first, 35, 35), "the first frame is shown, without the transform of the top level")
        gfx.close()                         ## in the middle of a frame: ends the loop, like gfx.quit
    end
end
