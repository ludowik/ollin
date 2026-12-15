## The picture of the Game Boy on the host's screen: the 160 by 144 shades of the video chip (`lcd`, lib/gbppu.ol) drawn into an image when a frame is complete, row by
## row as runs of pixels of one shade. The four shades are the greens of the console's screen; an off screen is the lightest one.

import "../lib/gbppu.ol"

const PIC_W = 160
const PIC_H = 144

const SHADE_COLOURS = [Color(224 / 255, 248 / 255, 208 / 255), Color(136 / 255, 192 / 255, 112 / 255), Color(52 / 255, 104 / 255, 86 / 255), Color(8 / 255, 24 / 255, 32 / 255)]

global vidImage = nil           ## the image the picture is drawn into: made by the host once there is a screen, nil without one (the tests)

func shadeColour(v)
    return SHADE_COLOURS[v + 1]
end

func paintBlank()
    gfx.noStroke()
    gfx.fill(shadeColour(0))
    gfx.rect(0, 0, PIC_W, PIC_H)
end

## The picture of `lcd` is drawn into the image: a rectangle for each run of equal shades of a row, in the order of the shades so that one colour is set once per run.
func renderLcd()
    if vidImage == nil then
        return
    end
    image.beginDraw(vidImage)
    paintBlank()
    var at = 0
    for y = 0, PIC_H - 1 do
        var x = 0
        while x < PIC_W do
            var v = lcd[at + x + 1]
            var e = x + 1
            while e < PIC_W and lcd[at + e + 1] == v do
                e += 1
            end
            if v <> 0 then
                gfx.fill(SHADE_COLOURS[v + 1])
                gfx.rect(x, y, e - x, 1)
            end
            x = e
        end
        at += PIC_W
    end
    image.endDraw()
end

## The screen of a console that is off: the lightest shade all over.
func renderBlank()
    if vidImage == nil then
        return
    end
    image.beginDraw(vidImage)
    paintBlank()
    image.endDraw()
end
