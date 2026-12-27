## The joystick that takes the place of the keys of the screen (lib/keystick.ol): when it is there, the keys of the machine it holds, and the way back to the keyboard.

import "keystick.ol"
import "emu_testlib.ol"

keyTable = {"up": [0, 0], "right": [0, 1], "down": [0, 2], "left": [0, 3], "space": [0, 4], "return": [0, 5], "a": [0, 6]}
global shellPressed = []
func shellButton(name)
    shellPressed.push(name)
    return name <> nil
end
func besidePicture(x, w)
    return 0
end

W = 844
H = 390
touchSeen = true
keyboard = nil
stickSetup(ARROW_STICK)
check("sideways the controls are there at first", padShown(), true)
keysHidden = false
check("with the keys out the controls are not there", padShown(), false)
check("and a press is not theirs", stickPress(1, 100, 300), false)
elapsedTime = 1
hideKeysToggle()
check("put away, the keys give them their place", padShown(), true)
check("with no button left that puts them away", hideKeysAt(10, 10), false)
W = 390
H = 844
check("upright the keys are there again", padShown(), false)
W = 844
H = 390

## The keys
var l = padLayout()
elapsedTime = 2
check("a press is theirs", stickPress(1, l.stick.x, l.stick.y), true)
padMove(1, l.stick.x + l.stick.r, l.stick.y)
stickTick()
check("a thumb to the right holds the right arrow", keyRows[1], 2)
stickTick()
check("the next frame does not hold it twice", keyCount[2], 1)
padMove(1, l.stick.x + l.stick.r, l.stick.y - l.stick.r)
stickPress(2, l.fire.x, l.fire.y)
stickTick()
check("a diagonal holds two, and the button space", keyRows[1], 1 | 2 | 16)
stickRelease(1)
stickTick()
check("the thumb lifted lets go of the arrows only", keyRows[1], 16)
stickPress(3, l.arm.x, l.arm.y)
stickTick()
check("the other button is return", keyRows[1], 16 | 32)
stickRelease(2)
stickRelease(3)
stickTick()
check("and nothing is left", keyRows[1], 0)

stickSetup(["", "right", "", "left", "a", "return"])
check("the button says the key it holds", [padSpec.fire, padSpec.arm].join(","), "A,ENTER")
stickPress(1, l.stick.x, l.stick.y)
padMove(1, l.stick.x, l.stick.y - l.stick.r)
stickTick()
check("a direction with no key holds nothing", keyRows[1], 0)
stickRelease(1)

## The buttons
func pressNamed(id, name)
    for b in padLayout().strip do
        if b.name == name then
            stickPress(id, b.rect.x + 4, b.rect.y + 4)
        end
    end
end
shellPressed = []
pressNamed(1, "MENU")
check("a button of the row is for the shell", shellPressed.join(","), "MENU")
elapsedTime = 3
stickPress(1, l.fire.x, l.fire.y)
stickTick()
pressNamed(2, "KEYS")
check("KEYS brings the keyboard back", keysOut() and not padShown(), true)
stickTick()
check("and lets go of what was held", keyRows[1], 0)
check("the click that comes with that touch is not for the keyboard", stickPress("mouse", 5, 5), true)
elapsedTime = 4
check("the next press is", stickPress(1, 5, 5), false)

## The picture
var x, y, w, h, m = stickPicture(256, 192, 300, 12, 10)
check("above the keys the picture has the border that was asked", m, 12)
elapsedTime = 5
hideKeysToggle()
x, y, w, h, m = stickPicture(256, 192, 300, 12, 10)
l = padLayout()
check("beside the joystick it keeps its shape", math.abs(w / h - 256 / 192) < 0.001, true)
check("with a border of ten of its pixels", math.abs(m - w / 256 * 10) < 0.001, true)
check("and is clear of the joystick with it", discClearOf(l.stick, rectOf(x - m, y - m, w + 2 * m, h + 2 * m)), true)

## A machine with buttons of its own
var acted = []
stickSetup(ARROW_STICK, ["MENU", "KBD"], ["ESC", "RET"], func(id, name) acted.push(name) end)
pressNamed(1, "ESC")
check("its buttons are for it, those of the left too", acted.join(","), "ESC")
check("and are on the left", padLayout().strip.filter(func(b) return b.name == "ESC" end)[1].rect.x < W / 2, true)

print("keystick: ALL GREEN")
