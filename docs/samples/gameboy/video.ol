## The picture of the Game Boy on the host's screen: the 160 by 144 shades of the video chip (`lcd`, lib/gbppu.ol) put into an image when a frame is complete. The four shades are
## the greens of the console's screen; an off screen is the lightest one.

import "../lib/gbppu.ol"

const PIC_W = LCD_W
const PIC_H = LCD_H

const SHADES = {[0]: Color(224 / 255, 248 / 255, 208 / 255), [1]: Color(136 / 255, 192 / 255, 112 / 255), [2]: Color(52 / 255, 104 / 255, 86 / 255), [3]: Color(8 / 255, 24 / 255, 32 / 255)}
const OFF = [0].repeat(PIC_W * PIC_H)

global vidImage = nil           ## the image the picture is put into: made by the host once there is a screen, nil without one (the tests)

func showShades(shades)
    if vidImage <> nil then
        image.setPixels(vidImage, shades, SHADES)
    end
end

func renderLcd()
    showShades(lcd)
end

func renderBlank()
    showShades(OFF)
end
