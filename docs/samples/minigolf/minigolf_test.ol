## The mini-golf (docs/samples/minigolf/) without its pictures: the way the ball rolls, the cup, the water, what turns, every hole played in its par, the score and the way a stroke is aimed.

import "screens.ol"
import "../lib/i18n_testlib.ol"

func near(a, b, margin = 0.001)
    return math.abs(a - b) <= margin
end

## A small hole of its own.
func holeOf(map, more = nil)
    var level = {name: {fr: "", en: ""}, gold: 1, silver: 2, map: map}
    for name, value in more or {} do
        level[name] = value
    end
    HOLES.push(level)
    var hole = Hole(#HOLES)
    HOLES.pop()
    return hole
end

func eventsOf(hole)
    return hole.events.map(func(e) return e.name end)
end

## Plays until the ball waits again, or the hole is done.
func settle(hole)
    for i = 1, 4000 do
        hole.step()
        if hole.over or hole.ready() then
            return hole
        end
    end
    assert(false, "the ball never stops")
end

func rolled(map, power)
    var hole = holeOf(map)
    hole.strike(0, power)
    settle(hole)
    return hole.ball.x - 0.5
end

const LANE = ["################", "S11111111111111G", "################"]
const SAND = ["################", "S1ssssssssssss1G", "################"]
const ICE = ["################", "S1iiiiiiiiiiii1G", "################"]

## The stronger the stroke, the further the ball; sand holds it, ice does not; and it stops.
assert(rolled(LANE, 0.15) > 0.3 and rolled(LANE, 0.3) > rolled(LANE, 0.15) * 2, "the strength counts")
assert(rolled(SAND, 0.35) < rolled(LANE, 0.35) * 0.7 and rolled(ICE, 0.3) > rolled(LANE, 0.3) * 1.5, "the ground counts")
var still = holeOf(LANE)
still.play(0.2)
assert(still.ready() and near(still.ball.x, 0.5) and still.strokes == 0 and #still.events == 0, "it waits to be struck")
still.strike(0, 0.3)
still.play(0.1)
assert(not still.ready() and still.strokes == 1 and eventsOf(still).first() == "strike")

## A ball that comes slowly falls into the cup, a fast one jumps over it.
var slow = holeOf(["########", "#S111G1#", "########"])
slow.strike(0, 0.45)
settle(slow)
assert(slow.over and slow.holed and eventsOf(slow).has("goal") and slow.ball.y < slow.course.goal.h)
var fast = holeOf(["###########", "#S111G1111#", "###########"])
fast.strike(0, 1)
fast.play(0.8)
assert(not fast.holed and fast.ball.x > 6.5, "over it")

## A wall throws it back and never lets it out, however fast; a post throws it back too.
for angle = 0, 350, 10 do
    var closed = holeOf(["#######", "#11111#", "#1S1G1#", "#11111#", "#######"])
    closed.strike(angle, 1)
    settle(closed)
    assert(eventsOf(closed).has("thud") and not eventsOf(closed).has("splash"), "out at {angle}")
end
var post = holeOf(["########", "#S11111#", "#11111G#", "########"], {posts: [[5.5, 1.5, 0.35]]})
post.strike(0, 0.7)
post.play(0.9)
assert(post.ball.vx < 0 and post.ball.x < 5.5 - 0.35 - RADIUS + 0.01)

## A plank turned by 45 degrees sends it round the corner.
var plank = holeOf(["#######", "#S1111#", "#11111#", "#11111#", "#1111G#", "#######"], {planks: [[5.5, 1.5, 1.4, 45]]})
plank.strike(0, 0.6)
plank.play(0.9)
assert(plank.ball.vz > 1 and math.abs(plank.ball.vx) < 1, "down, not back")

## A slope takes back a ball that is not strong enough.
var hill = holeOf(["#######", "1S1>>3G", "#######"])
hill.strike(0, 0.35)
settle(hill)
assert(hill.ball.x < 3 and hill.ball.y < STEP + RADIUS + 0.01)

## In the water, as over the edge, the ball goes back to where it was struck from, for one more stroke.
for map in [["1S1~~~~", "G111111"], ["1S1", "G11"]] do
    var wet = holeOf(map)
    wet.strike(0, 0.3)
    wet.play(1.2)
    assert(wet.lost and wet.strokes == 2 and not wet.ready() and eventsOf(wet).has("splash"))
    wet.play(1.5)
    assert(wet.ready() and near(wet.ball.x, 1.5) and near(wet.ball.z, 0.5) and wet.strokes == 2 and eventsOf(wet).last() == "back")
end

var twice = holeOf(["S11111~~", "G1111111"])
twice.strike(0, 0.22)
settle(twice)
var struckFrom = twice.ball.x
assert(struckFrom > 1)
twice.strike(0, 0.4)
settle(twice)
assert(near(twice.ball.x, struckFrom) and twice.strokes == 3, "back to the last stroke, not to the start")

## Struck from the edge of the water or of the void, which only just held it, it goes back a little inside, where it stays.
for map in [["11111", "1S111", "~~~~~", "G1111"], ["11111", "1S111", "     ", "G1111"]] do
    for over in [-0.1, 0.01, 0.03] do
        var brink = holeOf(map)
        putBall(brink.ball, 2.5, RADIUS + STEP, 2 + over)
        brink.stillFor = STILL_FOR
        brink.strike(90, 0.3)
        brink.play(12)
        assert(brink.ready() and brink.strokes == 2 and near(brink.ball.x, 2.5) and near(brink.ball.z, 2 - CLEAR), "{over}: {brink.strokes} strokes, at {brink.ball.z}")
    end
end

## A bar that turns pushes the ball, and the sails of a mill close the way and open it.
var bar = holeOf(["1111111", "1111111", "111S111", "1111111", "G111111"], {bars: [{at: [2.5, 2.5], arm: 1.4, period: 4}]})
bar.play(2.5)
assert(math.hypot(bar.ball.x - 3.5, bar.ball.z - 2.5) > 0.3 and bar.strokes == 0)
var through = {open: 0, closed: 0}
for wait = 0, 11 do
    var mill = holeOf(["#1#", "#1#", "#1#", "#1#", "#S#", "#G#"], {mills: [{at: [1.5, 2.5], arm: 1.3, period: 6}]})
    mill.play(wait / 8 + 0.001)
    assert(mill.turning[2].body.rz == mill.turning[1].body.rz + 90, "four sails")
    mill.strike(-90, 0.5)
    mill.play(0.8)
    through[if mill.ball.z < 2.3 then "open" else "closed"] += 1
end
assert(through.open >= 3 and through.closed >= 3, "{through.open} went through, {through.closed} did not")

## Every hole can be played in its par: [the time to wait for, the angle, the strength] of each stroke.
const WAYS = [
    [[1, -90, 0.6]],
    [[1, -68, 0.9]],
    [[1, -124, 0.9]],
    [[1, -132, 0.97], [3.4, -176, 0.62]],
    [[1, -92, 0.76]],
    [[1, -52, 0.83]],
    [[1, -64, 0.9], [4.5, -176, 0.97]],
    [[1, -104, 0.83]],
    [[1, -172, 0.83], [4.0, -112, 0.97]]
]
assert(#HOLES == 9 and #WAYS == #HOLES)
for number, way in WAYS do
    var hole = Hole(number)
    for stroke in way do
        while hole.clock < stroke[1] or not hole.ready() do
            hole.step()
            assert(hole.clock < 60 and not hole.lost, "hole {number}: lost")
        end
        hole.strike(stroke[2], stroke[3])
    end
    settle(hole)
    assert(hole.over and hole.strokes == #way and starsFor(hole.level, hole.strokes) == 3, "hole {number}: at {hole.ball.x:.1f}, {hole.ball.z:.1f} after {hole.strokes}")
    assert(hole.level.silver == hole.level.gold + 1 and #hole.level.name.fr > 0 and #hole.level.name.en > 0)
end

assert(starsFor(HOLES[9], 1) == 3 and starsFor(HOLES[9], 4) == 3 and starsFor(HOLES[9], 5) == 2 and starsFor(HOLES[9], 6) == 1)

checkLanguages()
checkHelpPage()

## The screens: a stroke is pulled back, and goes the other way.
W = 800
H = 1600
data.delete("minigolf")
loadProgress()
fitField(W, H)
run = Hole(1)
keyPressed("space")
updateGame(0.01)
assert(state == "play" and run.ready() and #titleLayout().controls == 0 and #titleLayout().levels == 9)
pointerDown(0, 400, 800)
pointerMove(0, 400, 900)
assert(near(aim.angle, -90) and aim.power > 0.2 and aim.power < 1, "a pull towards oneself is a stroke up the screen")
pointerMove(0, 400, 1500)
assert(aim.power == 1)
pointerMove(0, 300, 800)
assert(near(aim.angle, 0))
pointerMove(0, 405, 805)
assert(aim.power == 0)
pointerUp(0, 405, 805)
assert(run.strokes == 0 and aim.by == nil, "back where it began, it is given up")
pointerDown(0, 400, 800)
pointerUp(0, 400, 940)
assert(run.strokes == 1 and run.ball.vz < -3 and near(run.ball.vx, 0), "it is struck when the finger lifts")
pointerDown(0, 400, 800)
updateGame(0.05)
pointerUp(0, 400, 940)
assert(run.strokes == 1, "not while it rolls")
pointerDown(0, 400, 800)
pointerMove(0, 400, 940)
pointerDown(1, field.x + 30 * field.scale, field.y + 30 * field.scale)
assert(state == "pause" and aim.by == nil and pointerId == nil, "a pause gives the stroke up")
keyPressed("r")

## With the keys.
var held = {}
keyboard = {isDown: func(key) return held.has(key) end}
updateGame(0.01)
assert(aim.by == nil)
held.right = true
held.up = true
updateGame(0.1)
updateGame(0.1)
assert(aim.by == "keys" and aim.angle > -90 and aim.power > 0.4)
held = {}
updateGame(0.1)
assert(aim.by == "keys", "the aim stays when the keys are let go")
keyPressed("space")
assert(run.strokes == 1 and aim.by == nil and run.ball.vx > 0)

## The end of a hole.
run = Hole(1)
run.strokes = 2
run.over = true
updateGame(0.01)
assert(state == "won" and isRecord and progress.best[1] == 2 and isOpen(2) and scoreName() == tr("names")[3])
assert(bestOf(1) == tr("best")(tr("strokes")(2)))
for score in [[1, "ace"], [6, "won"]] do
    lastResult = score[1]
    assert(scoreName() == tr(score[2]))
end
lastResult = 3
assert(scoreName() == tr("names")[4])
run = Hole(9)
lastResult = 2
assert(scoreName() == tr("names")[1])
print("minigolf ok")
