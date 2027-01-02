## What a game controller says, shown on a drawing of one: its sticks, its triggers, its buttons, and the keys that it holds for the programs written for a keyboard.

const ON = Color(0.35, 0.75, 1)
const OFF = Color(0.22, 0.25, 0.33)
const TEXT = Color(0.85, 0.88, 0.95)

## Where the buttons are, in a drawing 100 wide and 60 high: [x, y].
const PLACES = {
    a: [82, 32], b: [88, 26], x: [76, 26], y: [82, 20], up: [34, 38], down: [34, 48], left: [29, 43], right: [39, 43],
    select: [43, 26], start: [57, 26], l1: [18, 8], r1: [82, 8]
}
const STICKS = {left: [18, 26, "l3"], right: [66, 43, "r3"]}
const TRIGGERS = {left: 12, right: 76}

global heldKeys = []
global lastTold = ""
global unit = 1
global left = 0
global top = 0

gfx.fitArea()

func keyboard.pressed(key)
    heldKeys.push(key)
end

func keyboard.released(key)
    heldKeys = heldKeys.filter(func(held) return held <> key end)
end

func gamepad.pressed(button, id)
    lastTold = "controller {id}: {button} pressed"
end

func gamepad.released(button, id)
    lastTold = "controller {id}: {button} released"
end

func text(words, x, y, size)
    gfx.fontSize(size * unit)
    gfx.fill(TEXT)
    gfx.textMode("center", "center")
    gfx.text(words, left + x * unit, top + y * unit)
end

func disc(x, y, r, color)
    gfx.noStroke()
    gfx.fill(color)
    gfx.circle(left + x * unit, top + y * unit, r * unit)
end

func drawButton(name, place)
    disc(place[1], place[2], if #name > 2 then 3.4 else 3, if gamepad.isDown(name) then ON else OFF)
    text(name, place[1], place[2], if #name > 2 then 1.8 else 2.4)
end

func drawStick(side, place)
    var x, y = gamepad.stick(side)
    disc(place[1], place[2], 8, OFF)
    disc(place[1] + x * 5, place[2] + y * 5, 4, if gamepad.isDown(place[3]) or x <> 0 or y <> 0 then ON else Color(0.45, 0.5, 0.6))
    text("{x:.2f}  {y:.2f}", place[1], place[2] + 10.5, 2.2)
end

func drawTrigger(side, x)
    gfx.noStroke()
    gfx.fill(OFF)
    gfx.rect(left + x * unit, top, 12 * unit, 3 * unit)
    gfx.fill(ON)
    gfx.rect(left + x * unit, top, 12 * unit * gamepad.trigger(side), 3 * unit)
    text("{gamepad.trigger(side):.2f}", x + 6, 1.5, 2)
end

func draw()
    gfx.clear(0.1, 0.12, 0.18)
    unit = math.min(W / 106, H / 84)
    left = (W - 100 * unit) / 2
    top = (H - 78 * unit) / 2
    for name, place in PLACES do
        drawButton(name, place)
    end
    for side, place in STICKS do
        drawStick(side, place)
    end
    for side, x in TRIGGERS do
        drawTrigger(side, x)
    end
    var pads = gamepad.list()
    if #pads == 0 then
        text("No controller yet: connect one, then press one of its buttons", 50, 64, 3)
    end
    for i, one in pads do
        text("{one.id}: {one.name}", 50, 60 + 3.5 * i, 2.4)
    end
    text(if #heldKeys == 0 then "no key held" else "keys held: " + heldKeys.join(", "), 50, 74, 2.4)
    text(lastTold, 50, 77.5, 2.4)
end
