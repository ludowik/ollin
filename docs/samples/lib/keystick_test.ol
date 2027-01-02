## The joystick that takes the place of the keys of the screen (lib/keystick.ol): when it is there, the keys of the machine it holds, and the way back to the keyboard.

import "keystick.ol"
import "emu_testlib.ol"

keyTable = {"up": [0, 0], "right": [0, 1], "down": [0, 2], "left": [0, 3], "space": [0, 4], "return": [0, 5], "a": [0, 6]}
global shellPressed = []
func shellButton(name, id)
    shellPressed.push(name)
    return SHELL_BUTTONS.has(name)
end
global running = true
func playing()
    return running
end
func besidePicture(x, w)
    return 0
end

W = 844
H = 390
touchSeen = true
keyboard = nil
stickSetup({}, true)
check("the controls are there at first", padShown(), true)
W = 390
H = 844
check("upright too", padShown() and not keysOut(), true)
elapsedTime = 1
hideKeysToggle()
check("with the keys out the controls are not there", padShown() or not keysOut(), false)
check("and a press is not theirs", stickPress(1, 100, 300), false)
stickSetup({typed: true}, true)
check("a program that is typed starts with the keys", keysOut(), true)
stickSetup({}, true)
check("and the next one with the joystick", padShown(), true)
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

stickSetup({stick: ["", "right", "", "left", "a", "return"]}, true)
check("the button says the key it holds", [padSpec.fire, padSpec.arm].join(","), "A,ENTER")
stickSetup({stick: ["", "right", "", "left", "a", "return"], names: ["JUMP", ""]}, true)
check("or what it does", [padSpec.fire, padSpec.arm].join(","), "JUMP,")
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

## A program with buttons of its own
global acted = 0
stickSetup({keypad: true, buttons: [["JUMP", "a"], ["BREAK", ["space", "return"]], ["CAPS", func() acted += 1 end]]}, true)
check("its buttons come first, then those of the keyboard", padSpec.upper.join(","), "JUMP,BREAK,CAPS,KEYS,KBD")
pressNamed(1, "JUMP")
check("one holds its key", [keyRows[1], padLit("JUMP"), padLit("BREAK")].join(","), "64,true,false")
stickRelease(1)
pressNamed(1, "BREAK")
check("one holds two", keyRows[1], 16 | 32)
stickRelease(1)
check("until it is let go", keyRows[1], 0)
elapsedTime = 6
pressNamed(1, "CAPS")
pressNamed("mouse", "CAPS")
check("one calls a function, once for a finger that is also the mouse", acted, 1)

## A game controller
global padHeld = {a: true}
gamepad = fakeGamepad(func() return padHeld end)
elapsedTime = 7
holdOff()
stickTick()
check("the button that started the program is not its own", keyRows[1], 0)
padHeld = {}
stickTick()
padHeld = {a: true, left: [1, 0]}
stickTick()
check("the stick and A are the joystick", keyRows[1], 2 | 16)
padHeld = {b: true, up: true}
stickTick()
check("and so are the cross and B", keyRows[1], 1 | 32)
padHeld = {start: true}
stickTick()
stickTick()
check("START is return", [keyRows[1], keyCount[6]].join(","), "32,1")
padHeld = {x: true}
stickTick()
check("X is the first button of the program", keyRows[1], 64)
padHeld = {y: true}
stickTick()
check("Y is the second one", keyRows[1], 16 | 32)
padHeld = {select: true}
stickTick()
stickTick()
check("SELECT calls the function of the third, once", [keyRows[1], acted].join(","), "0,2")
padHeld = {}
stickTick()
stickSetup({buttons: [["JUMP", "space"], ["PLAY", "a"]]}, true)
padHeld = {y: true}
stickTick()
check("a button with no use holds nothing", keyRows[1], 0)
padHeld = {start: true}
stickTick()
check("START is the button that says so, when the program has one", keyRows[1], 64)
padHeld = {}
stickTick()
keyTable["2"] = [0, 6]
padHeld = {right: [1, 0]}
stickTick()
check("the right stick holds a digit", keyRows[1], 64)
padHeld = {right: [1, 1]}
stickTick()
check("but none between two", keyRows[1], 0)
running = false
padHeld = {start: true}
stickTick()
check("and on the menu they are not the program's", keyRows[1], 0)
running = true
padHeld = {}

## A machine that has no keys on the screen
global raised = 0
keyboard = {show: func() raised += 1 end}
stickSetup({typed: true, stick: false}, false)
check("a program that is typed asks for the system keyboard", raised, 1)
check("which KBD brings back, and there is no KEYS", padSpec.upper.join(","), "KBD")
stickPress(1, padLayout().stick.x, padLayout().stick.y)
check("and so does a touch anywhere but on a button", raised, 2)
stickSetup({keypad: true}, false)
check("a program that asks for digits has the keypad", padSpec.upper.join(","), "KEYPAD,KBD")
stickPress(1, W / 2, H / 2)
check("in a game a touch that misses does not", raised, 2)

print("keystick: ALL GREEN")
