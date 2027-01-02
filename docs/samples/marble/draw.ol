## What the marble looks like: what its tiles do, and the camera that leans. It only reads the state.

import "screens.ol"
import "../lib/coursedraw.ol"
import "../lib/levelscreens.ol"

const LEAN_ANGLE = 11           ## degrees, for the full tilt
const BACK = [0, 6.6, 6.2]      ## from the ball to the camera
const AHEAD = 2.0               ## how far before the ball the camera looks
const FOV_ACROSS = 44           ## the least that is seen across, which an upright phone would not have
const FOV_MOST = 74

const SHADOW_REACH = 16
const DISC = 0.05               ## how thick the disc of a spring is

global PIECES = {goal: Color(0.42, 0.78, 0.40), check: Color(0.42, 0.66, 0.92), spring: Color(0.98, 0.62, 0.22), crumble: Color(0.66, 0.47, 0.34)}
global RING_OFF = Color(0.20, 0.42, 0.78)
global RING_ON = Color(0.45, 1.0, 0.85)

global eye = {x: 0.0, y: 0.0, z: 0.0}   ## what the camera follows: the ball, a little late
global followed = nil                   ## the run that it was following

func buildScene()
    buildCourse(SHADOW_REACH, image.fromPattern(["rwrw", "wrwr"], {r: Color(0.90, 0.20, 0.22), w: WHITE}))
end

## The tiles that crumble are not still: nil, they are drawn apart.
func tileColour(look, cell)
    if cell.kind == "crumble" then
        return nil
    end
    return if cell.kind == "wall" then look.wall else PIECES[cell.kind] or look.tiles[(cell.row + cell.col) % 2 + 1]
end

func updateScene(dt)
    var ball = run.ball
    if state == "play" then
        rollBall(ball, dt)
    end
    var y = math.max(ball.y, run.course.low - 1)
    ## A new start is not followed: the camera is there at once.
    if followed <> run or run.events.map(func(e) return e.name end).has("respawn") then
        followed = run
        eye.x = ball.x
        eye.y = y
        eye.z = ball.z
    end
    eye.x = math.approach(eye.x, ball.x, 9, dt)
    eye.y = math.approach(eye.y, y, 5, dt)
    eye.z = math.approach(eye.z, ball.z, 9, dt)
end

## The world leans under the ball: it is the camera that turns the other way, which is the same picture.
func aimPlay()
    var turn = gfx.quatAxis(1, 0, 0, lean.z * LEAN_ANGLE).mul(gfx.quatAxis(0, 0, 1, -lean.x * LEAN_ANGLE)).inverse()
    var from = turn.rotateVec(BACK[1], BACK[2], BACK[3])
    var to = turn.rotateVec(0, 0, -AHEAD)
    var up = turn.rotateVec(0, 1, 0)
    courseCam.setPos(eye.x + from[1], eye.y + from[2], eye.z + from[3])
    courseCam.lookAt(eye.x + to[1], eye.y + to[2], eye.z + to[3])
    courseCam.setUp(up[1], up[2], up[3])
    courseCam.fovy = gfx.fitFov(FOV_ACROSS, FOV, FOV_MOST)
end

## The tiles that crumble shake once they are touched, then fall.
func drawCrumbles()
    gfx.fill(PIECES.crumble)
    for cell in run.course.list do
        if cell.kind == "crumble" then
            var since = if cell.since <> nil then run.clock - cell.since else 0
            var fallen = math.max(since - CRUMBLE, 0)
            if fallen < 1.2 then
                var shake = if since > 0 and fallen == 0 then math.sin(since * 70) * 0.03 else 0
                gfx.cube(cell.x + 0.5 + shake, cell.h - SLAB / 2 - 8 * fallen * fallen, cell.z + 0.5, 0.94, SLAB, 0.94)
            end
        end
    end
end

func drawRings()
    gfx.segments(28)
    for cell in run.course.list do
        var x = cell.x + 0.5
        var z = cell.z + 0.5
        if cell.kind == "goal" then
            gfx.push()
            gfx.translate(x, cell.h + 0.75, z)
            gfx.rotateY(elapsedTime * 80)
            gfx.scale(1, 1, 0.55)                  ## a flat band, which is seen from afar
            gfx.fill(GOLD)
            gfx.torus(0, 0, 0, 0.55, 0.165)
            gfx.pop()
        elseif cell.kind == "check" then
            gfx.push()
            gfx.translate(x, cell.h + 0.03, z)
            gfx.rotateX(90)
            gfx.scale(1, 1, 0.44)
            gfx.fill(if cell == run.spawn then RING_ON else RING_OFF)
            gfx.torus(0, 0, 0, 0.38, 0.114)
            gfx.pop()
        elseif cell.kind == "spring" then
            gfx.fill(WHITE)
            gfx.cylinder(x, cell.h, z, 0.3, DISC)
        end
    end
end

func drawGame()
    if state == "title" then
        aimRound(run.course)
    else
        aimPlay()
    end
    beginCourse(run, tileColour)
    drawCrumbles()
    drawRings()
    drawBall(run.ball)
    gfx.end3d()
    if state == "play" and pad.active then
        pad.draw()
    end
    drawLevelScreens()
end
