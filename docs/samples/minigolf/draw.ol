## What the mini-golf looks like: the cup and its flag, the obstacles, the stroke that is aimed, and the camera. It only reads the state.

import "screens.ol"
import "../lib/coursedraw.ol"
import "../lib/levelscreens.ol"

const LEAN = 62                 ## degrees: how steeply the camera looks down
const FOV_ACROSS = 44           ## the least that is seen across, which an upright phone would not have
const FOV_MOST = 80
const NEAREST = 8               ## how far the camera is: as the course asks, but never so far that the ball is lost to the eye
const FARTHEST = 14
const SHADOW_REACH = 18
const ARROW_LONG = 3.2          ## the arrow of the strongest stroke
const FLAG_HIGH = 1.3
const EDGES = 24                ## the pieces of the ring round the cup
const FLAG_UP = 1.2             ## how near the cup the ball is when the flag goes up out of its way

global GROUND = {
    sand: Color(0.93, 0.82, 0.55), ice: Color(0.78, 0.92, 0.98), water: Color(0.16, 0.45, 0.78), green: [Color(0.38, 0.68, 0.34), Color(0.34, 0.62, 0.31)], wall: Color(0.55, 0.34, 0.20),
    plank: Color(0.78, 0.55, 0.32), post: Color(0.88, 0.26, 0.30), bar: Color(0.95, 0.75, 0.25), mark: Color(0.72, 0.90, 0.62), cup: Color(0.05, 0.07, 0.06), mill: Color(0.93, 0.90, 0.84), roof: Color(0.72, 0.26, 0.22)
}
global eye = {x: 0.0, y: 0.0, z: 0.0}   ## what the camera looks at
global followed = nil                   ## the run that it was following
global flagUp = 0.0

func buildScene()
    ## Nearly white, with marks that show that it rolls.
    buildCourse(SHADOW_REACH, image.fromPattern(["wwgwwwgw", "wgwwwgww", "wwwgwwwg", "gwwwgwww"], {w: WHITE, g: Color(0.74, 0.77, 0.82)}))
end

func groundColour(look, cell)
    if cell.kind == "goal" then
        return nil
    end
    return GROUND[cell.kind] or GROUND.green[(cell.row + cell.col) % 2 + 1]
end

## A mark on each tile of a slope, that points the way the ball rolls down it.
func drawSlopes(course)
    gfx.fill(GROUND.mark)
    for cell in course.list do
        if cell.kind == "ramp" then
            gfx.push()
            layOn(cell.x + 0.5, middleOf(cell), cell.z + 0.5, cell.sx, cell.sz)
            gfx.rotateY(math.deg(math.atan2(cell.sz, -cell.sx)))
            for side in [-1, 1] do
                gfx.push()
                gfx.translate(0, 0, side * 0.12)
                gfx.rotateY(side * 45)
                gfx.cube(0, 0, 0, 0.4, 0.02, 0.07)
                gfx.pop()
            end
            gfx.pop()
        end
    end
end

## What is built on the ground and does not move.
func drawBuilt(look)
    var course = run.course
    var goal = course.goal
    gfx.fill(GROUND.green[(goal.row + goal.col) % 2 + 1])
    for side in cupSides(goal) do
        drawTurned(side[1], goal.h - SLAB / 2, side[2], side[3], SLAB, side[4], side[5])
    end
    gfx.fill(GROUND.cup)
    gfx.cube(goal.x + 0.5, goal.h - SLAB, goal.z + 0.5, 1, 0.1, 1)
    drawSlopes(course)
    gfx.fill(GROUND.plank)
    for p in course.planks do
        drawTurned(p.x, p.y, p.z, p.w, p.h, p.d, p.ry)
    end
    gfx.segments(28)
    gfx.fill(WHITE)
    for i = 1, EDGES do
        var a = i * math.TAU / EDGES
        drawTurned(goal.x + 0.5 + math.cos(a) * CUP, goal.h, goal.z + 0.5 + math.sin(a) * CUP, 0.05, 0.03, CUP * 7 / EDGES, -math.deg(a))
    end
    for p in course.posts do
        gfx.fill(GROUND.post)
        gfx.cylinder(p.x, p.y, p.z, p.radius, LOW_WALL)
        gfx.fill(WHITE)
        gfx.cylinder(p.x, p.y + LOW_WALL, p.z, p.radius * 0.6, 0.04)
    end
    for m in course.mills do
        drawMill(m)
    end
end

func drawTurned(x, y, z, w, h, d, ry)
    gfx.push()
    gfx.translate(x, y, z)
    gfx.rotateY(ry)
    gfx.cube(0, 0, 0, w, h, d)
    gfx.pop()
end

## The tower stands over the way, behind its sails.
func drawMill(m)
    var z = m.at[2] - 0.7
    gfx.fill(GROUND.mill)
    gfx.cube(m.at[1], m.y + 0.2, z, 1.5, 1.6, 0.9)
    gfx.fill(GROUND.roof)
    gfx.cube(m.at[1], m.y + 1.1, z, 1.7, 0.25, 1.1)
end

func drawTurning()
    for t in run.turning do
        var b = t.body
        gfx.push()
        gfx.translate(b.x, b.y, b.z)
        gfx.rotateY(b.ry)
        gfx.rotateZ(b.rz)
        gfx.fill(GROUND.bar)
        gfx.cube(0, 0, 0, b.w, b.h, b.d)
        gfx.pop()
    end
end

func drawFlag()
    var goal = run.course.goal
    var x = goal.x + 0.5
    var z = goal.z + 0.5
    var y = goal.h - CUP_DEPTH + flagUp * 2.2
    gfx.segments(12)
    gfx.fill(WHITE)
    gfx.cylinder(x, y, z, 0.025, FLAG_HIGH + CUP_DEPTH)
    gfx.fill(GROUND.post)
    gfx.push()
    gfx.translate(x + 0.26, goal.h + flagUp * 2.2 + FLAG_HIGH - 0.18, z)
    gfx.rotateX(-50)                   ## towards the light, which comes from straight above
    gfx.cube(0, 0, 0, 0.5, 0.34, 0.03)
    gfx.pop()
end

## Where the camera looks along one side of the course, `long`, when it sees `half` on each side of it: the middle if all of it is seen, the ball otherwise, without going past the ends.
func heldIn(at, long, half)
    var room = half - 0.5
    return if 2 * room >= long then long / 2 else math.clamp(at, room, long - room)
end

func aimPlay(dt)
    var course = run.course
    var ball = run.ball
    courseCam.fovy = gfx.fitFov(FOV_ACROSS, FOV, FOV_MOST)
    var up = math.tan(math.rad(courseCam.fovy / 2))
    var steep = math.sin(math.rad(LEAN))
    var flat = math.cos(math.rad(LEAN))
    var far = math.clamp(math.max((course.cols / 2 + 0.3) / (up * W / H) + course.rows / 4 * flat, (course.rows / 2 + 1) * steep / up), NEAREST, FARTHEST)
    var x = heldIn(ball.x, course.cols, far * up * W / H)
    var z = heldIn(ball.z, course.rows, far * up / steep * 0.9)
    if followed <> run then
        followed = run
        eye.x = x
        eye.y = ball.y
        eye.z = z
    end
    eye.x = math.approach(eye.x, x, 4, dt)
    eye.y = math.approach(eye.y, math.max(ball.y, course.low), 4, dt)
    eye.z = math.approach(eye.z, z, 4, dt)
    courseCam.setPos(eye.x, eye.y + far * steep, eye.z + far * flat)
    courseCam.lookAt(eye.x, eye.y, eye.z)
    courseCam.setUp(0, 1, 0)
end

## The arrow of the stroke, drawn over the picture so that no wall hides it, and a ring round a ball that waits.
func drawAim()
    var ball = run.ball
    if not run.ready() then
        return
    end
    var x, y = gfx.project(courseCam, ball.x, ball.y, ball.z)
    gfx.noFill()
    gfx.strokeSize(2 * field.scale)
    gfx.stroke(Color(1, 1, 1, 0.55 + 0.35 * math.sin(elapsedTime * 4)))
    gfx.circle(x, y, 14 * field.scale)
    if aim.by <> nil and aim.power > 0 then
        var long = 0.5 + aim.power * ARROW_LONG
        var a = math.rad(aim.angle)
        var tx, ty = gfx.project(courseCam, ball.x + math.cos(a) * long, ball.y, ball.z + math.sin(a) * long)
        drawArrow(x, y, tx, ty, Color(1, 1 - 0.75 * aim.power, 0.25 * (1 - aim.power)))
    end
    gfx.noStroke()
end

func drawArrow(x, y, tx, ty, colour)
    var d = math.max(math.hypot(tx - x, ty - y), 1)
    var ux = (tx - x) / d
    var uy = (ty - y) / d
    var s = 11 * field.scale
    for part in [[Color(0, 0, 0, 0.55), 8], [colour, 5]] do
        gfx.stroke(part[1])
        gfx.strokeSize(part[2] * field.scale)
        gfx.line(x + ux * s * 1.4, y + uy * s * 1.4, tx, ty)
        gfx.line(tx, ty, tx - (ux + uy * 0.7) * s, ty - (uy - ux * 0.7) * s)
        gfx.line(tx, ty, tx - (ux - uy * 0.7) * s, ty - (uy + ux * 0.7) * s)
    end
end

func updateScene(dt)
    var ball = run.ball
    if state == "play" then
        rollBall(ball, dt)
    end
    var goal = run.course.goal
    var near = math.hypot(ball.x - goal.x - 0.5, ball.z - goal.z - 0.5) < FLAG_UP
    flagUp = math.approach(flagUp, if near then 1 else 0, 7, dt)
end

func drawGame()
    if state == "title" then
        aimRound(run.course)
    else
        aimPlay(deltaTime)
    end
    beginCourse(run, groundColour, drawBuilt)
    drawTurning()
    drawFlag()
    if not run.lost then
        drawBall(run.ball)
    end
    gfx.end3d()
    if state == "play" then
        drawAim()
    end
    drawLevelScreens()
end
