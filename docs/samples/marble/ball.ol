## The ball and the course (course.ol) as the physics of the engine sees them: a tile is a box that goes all the way down, what moves over the course is a box that is moved, and the ball is the
## only thing that is free. No drawing here.

import "course.ol"

const DT = 1 / 120              ## a run is the same on every device: its steps do not follow the pictures
const RADIUS = 0.28
const GRAVITY = 14.0
const PUSH = 8.0                ## the acceleration of the full tilt
const AIR_PUSH = 0.45           ## the part of it that is left in the air
const ROLLING = 0.55            ## the part of the speed lost in a second of rolling
const BOUNCE = 0.35
const SOFT = 1.8                ## under this speed a contact does not bounce
const DEEP = 6.0                ## how far under the lowest tile they all go: a ball that fell never comes back under the course

func layTile(world, course, cell)
    var top = middleOf(cell)
    var low = course.low - DEEP
    var tile = world.addBox({x: cell.x + 0.5, y: (top + low) / 2, z: cell.z + 0.5, h: top - low, slopeX: cell.sx, slopeZ: cell.sz})
    tile.cell = cell
end

func worldOf(course)
    var world = physics.World({gravity: GRAVITY, bounceOver: SOFT, timeStep: DT})
    for cell in course.list do
        layTile(world, course, cell)
    end
    for m in course.movers do
        placeMover(m, 0)        ## before its box is made: one that was put there afterwards would throw what is on it
        m.body = world.addBox({kind: "moved", x: m.x, y: m.y - m.thick / 2, z: m.z, w: m.w, h: m.thick, d: m.d})
    end
    return world
end

## Everything that moves over a course, where it is at the time `t`.
func placeMovers(course, t)
    for m in course.movers do
        placeMover(m, t)
        m.body.x = m.x
        m.body.y = m.y - m.thick / 2
        m.body.z = m.z
    end
end

func addBall(world)
    var ball = world.addSphere({radius: RADIUS, bounce: BOUNCE, drag: ROLLING})
    putBall(ball, 0, 0, 0)
    return ball
end

func putBall(ball, x, y, z)
    ball.x = x
    ball.y = y
    ball.z = z
    ball.vx = 0.0
    ball.vy = 0.0
    ball.vz = 0.0
    ball.grounded = false
    ball.rollX = 0.0            ## its speed on what carries it, which it goes on turning with in the air
    ball.rollZ = 0.0
end

## One step of the world. `ax` and `az` are the tilt, from -1 to 1 each.
func stepBall(world, ball, ax, az)
    var push = PUSH * (if ball.grounded then 1 else AIR_PUSH) * DT
    ball.vx += ax * push
    ball.vz += az * push
    world.step()
    if ball.on <> nil then
        ball.rollX = ball.vx - ball.on.vx
        ball.rollZ = ball.vz - ball.on.vz
    end
end

func rollSpeed(ball)
    return math.hypot(ball.rollX, ball.rollZ)
end
