## A player for the levels of the marble: it rolls from one point to the next, and waits at a point for a mover to be there. Its time is a careful one, which the stars are measured against.

import "play.ol"

const HOLD = 60                 ## seconds after which a level is given up
const NEAR = 0.3

## Whether the mover `n` of a run is at the point `phase` of its way there and back, from 0 (where it sets off) to 0.5 (the other end) and 1, or no later than `late` after it.
func moverAt(n, phase, late = 0.02)
    return func(run)
        var m = run.course.movers[n]
        return (run.clock / m.period - phase + 1) % 1 < late
    end
end

## The way through each level: [x, z], then the speed, and what is waited for before going there.
const WAYS = [
    [[6.5, 9.5, 5], [6.5, 2.5, 5], [2.5, 2.5, 5]],
    [[7.5, 10, 4], [1.5, 10, 4], [1.5, 6, 4], [7.5, 6, 4], [7.5, 0.8, 4], [1.5, 0.8, 4], [1.5, 1.5, 3]],
    [[1.5, 12.5, 5], [1.5, 1.5, 5]],
    [[1.5, 7.5, 4.5], [7.5, 7.5, 4.5], [7.5, 1.5, 4.5]],
    [[6.5, 12.5, 2.5], [1.5, 12.5, 2.5], [1.5, 5.5, 2.5], [5.5, 5.5, 2.5], [5.5, 1.5, 2.5]],
    [[2.5, 8.5, 3.5], [2.5, 1.5, 3.8]],
    [[4.5, 12.4, 3], [4.5, 8.5, 6, moverAt(1, 0.3, 0.05)], [4.5, 7.4, 3], [4.5, 5.8, 4, moverAt(2, 0.95)], [4.5, 2.5, 4, moverAt(2, 0.45)], [4.5, 1.5, 4]],
    [[4.5, 11, 3], [4.5, 7.5, 5, moverAt(1, 0.75)], [4.5, 1.5, 6, moverAt(2, 0.7)]],
    [[4.5, 14.4, 3], [4.5, 11, 6, moverAt(1, 0.2)], [4.5, 5.4, 4], [4.5, 4, 4, moverAt(2, 0.95)], [4.5, 1.5, 4, moverAt(2, 0.47)]],
    [[7.5, 19, 3], [7.5, 16, 3], [7.5, 11.5, 4], [6.4, 11.5, 3], [5, 11.5, 3, moverAt(1, 0.95)], [2, 11.5, 3, moverAt(1, 0.45)], [1.5, 11.5, 3], [1.5, 10.4, 3], [1.5, 9, 3, moverAt(2, 0.95)],
     [1.5, 6.5, 4, moverAt(2, 0.47)], [7.5, 6.5, 4.5], [7.5, 1.5, 4.5]]
]

## Plays a level to its end, and gives the run, or fails where it stopped.
func playLevel(number)
    var run = Run(number)
    var at = [run.ball.x, run.ball.z]
    for i, leg in WAYS[number] do
        var when = leg[4]
        var waiting = when <> nil
        while not run.over and (waiting or math.hypot(run.ball.x - leg[1], run.ball.z - leg[2]) > NEAR) do
            if waiting and when(run) then
                waiting = false
            end
            var target = if waiting then at else leg
            if waiting and run.ball.on <> nil and run.ball.on.cell == nil then
                target = [run.ball.on.x, run.ball.on.z]
            end
            steer(run, target, leg[3])
            assert(run.time < HOLD and run.falls == 0, "level {number}, leg {i}: at {run.ball.x:.1f}, {run.ball.z:.1f} after {run.time:.1f} s, {run.falls} falls")
        end
        at = leg
    end
    for i = 1, 200 do
        if not run.over then
            steer(run, at, 2)
        end
    end
    assert(run.over, "level {number} is not finished: at {run.ball.x:.1f}, {run.ball.z:.1f}")
    return run
end

func steer(run, target, speed)
    var ball = run.ball
    var dx = target[1] - ball.x
    var dz = target[2] - ball.z
    var d = math.max(math.hypot(dx, dz), 0.001)
    var want = math.min(speed, d * 3)
    run.update(DT * 2, math.clamp((dx / d * want - ball.rollX) * 0.8, -1, 1), math.clamp((dz / d * want - ball.rollZ) * 0.8, -1, 1))
end
