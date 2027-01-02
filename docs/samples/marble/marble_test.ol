## The marble (docs/samples/marble/) without its pictures: the maps, the way the ball moves, the runs, every level played to its end, what is kept, and the screens.

import "marble_testlib.ol"
import "screens.ol"
import "../lib/i18n_testlib.ol"
import "../lib/course_testlib.ol"
import "../lib/coursegame.ol"

func runOf(map, movers = nil)
    return runOver(LEVELS, map, {movers: movers}, func(number) return Run(number) end)
end

## A map: the ramps go evenly between two heights, a letter takes the height beside it, a wall stands over what it touches.
var course = readCourse({map: ["3G ", "^^#", "^^ ", "1S1"]}, PADS)
var foot = cellAt(course, 3, 1)
var head = cellAt(course, 2, 1)
assert(cellAt(course, 1, 3) == false and cellAt(course, 0, 1) == nil and cellAt(course, 5, 1) == nil, "the void and the outside")
assert(near(topAt(foot, 0.5, 3), STEP) and near(topAt(foot, 0.5, 2), 2 * STEP) and near(topAt(head, 0.5, 1), 3 * STEP), "a ramp joins its two ends")
assert(near(course.goal.h, 3 * STEP) and near(course.start.h, STEP), "a letter is level with its neighbours")
assert(near(cellAt(course, 2, 3).h, 3 * STEP + WALL), "a wall is over the highest that it touches")
var side = readCourse({map: ["S<2", "1<G"]}, PADS)
assert(near(topAt(cellAt(side, 1, 2), 1, 0.5), STEP) and near(topAt(cellAt(side, 1, 2), 2, 0.5), 2 * STEP), "a ramp seen from its head: the sign says which way it goes up, the tiles how far")

## At rest it stays where it is, and the clock waits for the first tilt.
var still = runOf(["111", "1S1", "11G"])
still.update(1.0, 0, 0)
assert(near(still.ball.x, 1.5) and near(still.ball.z, 1.5) and near(still.ball.y, STEP + RADIUS, 0.01) and still.ball.grounded and still.time == 0)
still.update(0.25, 1, 0)
assert(still.ball.vx > 1 and near(still.ball.vz, 0) and near(still.time, 0.25, 0.01), "it goes where the world leans")

## The same time played in other pieces is the same run.
var fine = runOf(["1111111", "1S1111G"])
var coarse = runOf(["1111111", "1S1111G"])
for i = 1, 60 do
    fine.update(1 / 60, 0.6, -0.1)
end
for i = 1, 20 do
    coarse.update(1 / 20, 0.6, -0.1)
end
assert(near(fine.ball.x, coarse.ball.x, 0.06) and near(fine.time, coarse.time, 0.01), "the pictures a second change nothing")

## A wall stops it, at any speed.
var walled = runOf(["#######", "#S1111#", "#####1#", "    #G#"])
walled.update(3.0, 1, 0)
assert(walled.ball.x <= 6 - RADIUS + 0.001 and walled.falls == 0 and eventsOf(walled).has("thud"), "a wall holds")
var fast = runOf(["#######", "#S1111#", "#####1#", "    #G#"])
fast.ball.vx = 25.0
fast.update(0.5, 0, 0)
assert(fast.ball.x > 1 and fast.ball.x < 6, "a wall holds a fast ball")

## A step up stops it too, and a ramp does not.
var stepped = runOf(["S1122G"])
stepped.update(2.0, 1, 0)
assert(stepped.ball.x < 3 and stepped.falls == 0, "a step up is a wall")
var climbing = runOf(["S11>>33G"])
climbing.update(2.5, 1, 0)
assert(climbing.over or climbing.ball.y > 2 * STEP, "a ramp is climbed")
var resting = runOf(["3>1", "S>G"])
putBall(resting.ball, 1.5, topAt(cellAt(resting.course, 1, 2), 1.5, 0.5) + RADIUS, 0.5)
resting.update(0.3, 0, 0)
assert(resting.ball.vx > 0.3, "a slope takes the ball down with no tilt")

## Over the edge it falls, and starts again from the last checkpoint; the clock goes on.
var dropped = runOf(["S1c", "  1", "G11"])
putBall(dropped.ball, 2.5, STEP + RADIUS, 0.5)
dropped.update(0.1, 0, 0)
assert(dropped.spawn.kind == "check" and eventsOf(dropped).has("check"), "a checkpoint is taken by touching it")
dropped.update(0.8, 1, 0)
assert(dropped.falling and eventsOf(dropped).filter(func(n) return n == "fall" end).join() == "fall", "a fall is told once")
dropped.update(1.0, 0.1, 0)
assert(eventsOf(dropped).last() == "respawn")
assert(dropped.falls == 1 and near(dropped.ball.x, 2.5, 0.6) and near(dropped.ball.z, 0.5, 0.1) and dropped.time > 1.5, "back to the checkpoint")

## A tile that crumbles holds for a while, then lets the ball through; a new start puts it back.
var crumbly = runOf(["Sx1G"])
putBall(crumbly.ball, 1.5, STEP + RADIUS, 0.5)
crumbly.update(CRUMBLE - 0.1, 0, 0)
var tile = cellAt(crumbly.course, 1, 2)
assert(not tile.gone and crumbly.ball.grounded and eventsOf(crumbly).has("crack"))
crumbly.update(0.4, 0, 0)
assert(tile.gone and not crumbly.ball.grounded and crumbly.ball.y < STEP, "it gives way")
crumbly.update(1.0, 0, 0)
assert(crumbly.falls == 1 and not tile.gone and near(crumbly.ball.x, 0.5), "and is there again")
putBall(crumbly.ball, 1.5, STEP + RADIUS, 0.5)
crumbly.update(CRUMBLE - 0.1, 0, 0)
assert(crumbly.ball.grounded and near(crumbly.ball.y, STEP + RADIUS, 0.01) and not tile.gone, "it holds as the first time")
crumbly.update(0.4, 0, 0)
assert(tile.gone and crumbly.ball.y < STEP, "and gives way again")

## A spring throws the ball higher than a step.
var springy = runOf(["Sj1G"])
putBall(springy.ball, 1.5, STEP + RADIUS, 0.5)
var highest = 0
for i = 1, 60 do
    springy.update(1 / 60, 0, 0)
    highest = math.max(highest, springy.ball.y)
end
assert(highest > STEP + RADIUS + 1.6 and eventsOf(springy).has("spring"))

## What moves takes the ball along, sideways and up; a piston pushes it.
var ferry = runOf(["1S      G1"], [{size: [2, 1], from: [3.5, 1, 0.5], to: [6.5, 1, 0.5], period: 4}])
putBall(ferry.ball, 3.5, STEP + RADIUS, 0.5)
ferry.update(2.0, 0, 0)
assert(ferry.falls == 0 and near(ferry.course.movers[1].body.x, 6.5, 0.02) and near(ferry.ball.x, 6.5, 0.1), "a ferry carries the ball")

## Off the side of a ferry, the ball keeps the speed it left with, whatever the ferry does next.
var left = runOf(["1S      G1"], [{size: [2, 1], from: [3.5, 1, 0.5], to: [6.5, 1, 0.5], period: 4}])
putBall(left.ball, 3.5, STEP + RADIUS, 0.5)
left.update(0.6, 0, 0)
left.ball.vz = 6.0
left.update(0.2, 0, 0)
assert(not left.ball.grounded and left.ball.vx > 0.5 and near(left.ball.rollX, 0, 0.01))
var drift = left.ball.vx
var from = left.ball.x
left.update(0.25, 0, 0)
assert(left.ball.vx == drift and near(left.ball.x - from, drift * 0.25, 0.02) and near(left.ball.rollX, 0, 0.01) and left.ball.rollZ > 5)
var lift = runOf(["1S  G1"], [{size: [1.9, 1], from: [3, 1, 0.5], to: [3, 5, 0.5], period: 4}])
putBall(lift.ball, 3, STEP + RADIUS, 0.5)
lift.update(2.0, 0, 0)
assert(near(lift.ball.y, 5 * STEP + RADIUS, 0.05), "a lift raises it")
lift.update(2.0, 0, 0)
assert(near(lift.ball.y, STEP + RADIUS, 0.05), "and lowers it")
var pushed = runOf(["11S1111G"], [{size: [1, 1], tall: 0.8, from: [0.5, 1, 0.5], to: [4.5, 1, 0.5], period: 4}])
pushed.update(2.0, 0, 0)
assert(pushed.ball.x > 4.9 and pushed.falls == 0, "a piston pushes it")

## Every level can be finished without a fall, by a player that is not in a hurry, in the time of three stars.
for i, level in LEVELS do
    var won = playLevel(i)
    assert(starsOfTime(level, won.time) == 3, "level {i}: three stars in {level.gold} s, and the player took {won.time:.1f}")
    assert(level.gold < level.silver and eventsOf(won).last() == "goal")
    assert(#level.map[1] == #level.map.last() and level.map.filter(func(line) return #line <> #level.map[1] end).len() == 0, "level {i}: the lines are as long")
end
assert(#WAYS == #LEVELS)
assert(starsOfTime(LEVELS[1], LEVELS[1].silver) == 2 and starsOfTime(LEVELS[1], LEVELS[1].silver + 0.1) == 1)
assert(starsOfTime(LEVELS[1], LEVELS[1].gold + 0.05) == 3, "a time shown as the goal is one that reaches it")
assert(timeText(0) == "0.0" and timeText(9.99) == "9.9" and timeText(61.25) == "1:01.2" and timeText(TIME_MAX) == "99:59.0")

## What is kept: a save that cannot be trusted is put aside, a level opens after the one before it.
for wrong in [nil, 3, {}, {v: 1, best: [1], level: 1, tilt: false}, {v: 1, best: [0].repeat(#LEVELS), level: 99, tilt: false}, {v: 1, best: [-1].repeat(#LEVELS), level: 1, tilt: false}] do
    assert(not progressValid(wrong))
end
data.delete("marble")
loadProgress()
assert(progressValid(progress) and isOpen(1) and not isOpen(2) and allStars() == 0)
assert(countResult(1, 9.0) and not countResult(1, 10.0) and progress.best[1] == 9.0 and isOpen(2) and not isOpen(3) and allStars() == 2)
progress = nil
loadProgress()
assert(progress.best[1] == 9.0, "the times are read back")

checkLanguages()
checkHelpPage()

## The screens: everything is in the field and apart, on any shape of area.
func checkApart(rects, w, h)
    for i, a in rects do
        assert(a.x >= 0 and a.y >= 0 and a.x + a.w <= w and a.y + a.h <= h, "in the field of {w} by {h}")
        for j = i + 1, #rects do
            assert(not overlap(a, rects[j]), "two buttons over each other")
        end
    end
end

run = Run(1)
for size in [[400, 400], [400, 860], [860, 400], [530, 400]] do
    fitField(size[1], size[2])
    var lay = titleLayout()
    assert(#lay.levels == #LEVELS)
    checkApart(lay.levels.concat(lay.controls).concat(lay.languages).concat([lay.help, lay.play]), size[1], size[2])
    checkApart([lay.panel], size[1], size[2])
    for s in ["pause", "won"] do
        state = s
        var panel = panelLayout()
        checkApart(panel.buttons, size[1], size[2])
        assert(panel.buttons.last().y + 46 <= panel.panel.y + panel.panel.h, "the buttons are in the panel")
    end
end
state = "title"

func tap(r)
    pointerDown(1, field.x + (r.x + r.w / 2) * field.scale, field.y + (r.y + r.h / 2) * field.scale)
    pointerUp(1, 0, 0)
end

W = 800
H = 1600
fitField(W, H)
assert(near(field.scale, 2) and near(field.w, 400) and near(field.h, 800))
tap(titleLayout().levels[3])
assert(progress.level == 3 and run.number == 3)
tap(titleLayout().play)
assert(state == "title", "a level that is not open does not start")
tap(titleLayout().levels[2])
tap(titleLayout().play)
assert(state == "play" and run.number == 2 and run.time == 0)

## Another finger does not take the ball from the first one; a pause lets go of it.
pointerDown(0, 400, 1000)
pointerDown(5, 100, 900)
pointerMove(5, 100, 700)
assert(pointerId == 0 and pad.active and pad.px == 400, "a finger can have the number 0")
pointerUp(5, 100, 700)
assert(pointerId == 0, "nor does its lift let go")

## The world leans the way the finger slides.
pointerMove(0, 500, 900)
updateGame(0.1)
assert(lean.x > 0.2 and lean.z < -0.2 and run.ball.vx > 0 and run.ball.vz < 0)
tap(pauseButton())
assert(state == "pause" and pointerId == nil and not pad.active)
var before = run
updateGame(0.5)
assert(run.clock <= 0.11, "nothing moves in a pause")
tap(panelLayout().buttons[1])
assert(state == "play" and run == before, "the run goes on")
keyPressed("r")
assert(state == "play" and run <> before, "or begins again")

## The end of a level: the panel waits a little, then the next level is one tap away.
run.over = true
run.time = 8.0
updateGame(0.01)
assert(state == "won" and isRecord and progress.best[2] == 8.0 and #panelActions() == 3)
tap(panelLayout().buttons[1])
assert(state == "won", "the finger that steered presses nothing")
updateGame(1.0)
updateGame(0.1)
tap(panelLayout().buttons[1])
assert(state == "play" and run.number == 3 and progress.level == 3)
keyPressed("escape")
keyPressed("m")
assert(state == "title")

## The phone: the way it is held when the sensors first answer is level, even if the run has begun by then; a new start forgets how it leaned.
var tilted = {roll: 0, pitch: 0, state: "pending"}
motion = {state: func() return tilted.state end, tilt: func() return tilted.roll, tilted.pitch end, enable: func() end}
progress.tilt = true
keyPressed("space")
updateGame(0.1)
tilted.state = "on"
tilted.pitch = 45
for i = 1, 20 do
    updateGame(0.05)
end
assert(state == "play" and lean.z == 0 and run.time == 0, "a phone that is held still leans nothing")
tilted.pitch = 35
tilted.roll = 10
updateGame(0.2)
assert(lean.x > 0.1 and lean.z > 0.1, "its right side down, its top up")
## Started again while it still leans, the ball waits for it to be held as before, and does not roll off then.
func hold(roll, pitch, seconds)
    tilted.roll = roll
    tilted.pitch = pitch
    for i = 1, seconds * 60 do
        updateGame(1 / 60)
    end
end
keyPressed("r")
hold(10, 35, 0.5)
assert(lean.x == 0 and lean.z == 0 and run.time == 0, "it waits for the phone")
hold(0, 45, 1)
assert(lean.x == 0 and lean.z == 0 and run.time == 0, "level is where it was")
hold(0, 35, 0.2)
assert(lean.x == 0 and lean.z > 0.1, "and it leans at once")
## Laid down meanwhile, it is level there; and so after a pause.
keyPressed("r")
hold(0, 90, 2)
assert(lean.z == 0 and run.time == 0)
hold(0, 100, 0.2)
assert(lean.z < -0.1)
keyPressed("p")
hold(5, 60, 0.5)
keyPressed("p")
hold(5, 60, 2)
assert(lean.x == 0 and lean.z == 0)
hold(5, 50, 0.2)
assert(lean.x == 0 and lean.z > 0.1)
## However little it has moved, the way it is held after a pause is level; and what was rolling waits for that.
for off in [1, 2.5, 20] do
    keyPressed("r")
    hold(5, 60, 2)
    hold(5, 50, 0.4)
    keyPressed("p")
    var clock = run.clock
    keyPressed("p")
    hold(5, 60 + off, 0.4)
    assert(if off == 1 then run.clock > clock else run.clock == clock, "{off}")
    hold(5, 60 + off, 0.8)
    assert(lean.x == 0 and lean.z == 0 and run.clock > clock, "{off}: {lean.z}")
end
## Meanwhile the ball neither turns nor hums.
var heard = 0.0
var turned = 0
mouse = {isDown: func() return false end}
rolling = {freq: func(hz) return {volume: func(v) heard = v end} end}
gfx = {quatAxis: func(x, y, z, angle)
    turned += 1
    return ballTurn
end}
ballTurn = {mul: func(q) return ballTurn end, normalize: func() return ballTurn end}
func updateScene(dt)
end
keyPressed("r")
hold(5, 60, 2)
hold(5, 40, 0.5)
updateCourse(1 / 60)
assert(heard > 0 and turned == 1, "it rolls")
keyPressed("p")
updateCourse(1 / 60)
keyPressed("p")
tilted.pitch = 80
updateCourse(1 / 60)
assert(levelWait > 0 and heard == 0 and turned == 1, "it waits")
hold(5, 80, 1.2)
updateCourse(1 / 60)
assert(heard > 0 and turned == 2, "it goes on")
gfx = nil
## On the title it is level as it is held, which the jolt of a tap does not change.
keyPressed("escape")
keyPressed("m")
hold(-8, 30, 3)
hold(-2, 40, 1 / 60)
keyPressed("space")
hold(-8, 30, 0.5)
assert(near(lean.x, 0, 0.001) and near(lean.z, 0, 0.001) and run.time == 0, "{lean.x} {lean.z}")
hold(-8, 20, 0.2)
assert(near(lean.x, 0, 0.001) and lean.z > 0.1, "the ball does not wait")
progress.tilt = false
keyPressed("escape")
keyPressed("m")
keyPressed("h")
assert(helpOpen)
keyPressed("x")
assert(not helpOpen and state == "title")
tap(titleLayout().controls[2])
assert(progress.tilt)
keyPressed("t")
assert(not progress.tilt)
tap(titleLayout().languages[2])
assert(i18n.lang == i18n.languages[2])
keyPressed("l")
assert(i18n.lang == i18n.languages[1])
keyPressed("left")
keyPressed("up")
assert(progress.level == 2, "no level above the first row")
keyPressed("down")
assert(progress.level == 7)
keyPressed("up")
keyPressed("a")
assert(state == "title")
keyPressed("space")
assert(state == "play")

progress.level = 9
assert(bestText() == tr("locked"))
progress.level = 1
assert(bestText() == tr("best")("9.0"))
progress.tilt = true
tilted.state = "denied"
assert(bestText() == tr("denied"), "what keeps the phone from being tilted comes first")
print("marble ok")
