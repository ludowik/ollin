## What a course (course.ol) looks like in 3D: the tiles, baked once for a level, what moves, the ball that turns as it rolls, and the clouds under it all. The game aims `courseCam`, and
## draws what is its own between `beginCourse` and gfx.end3d(). Imported with "../lib/coursedraw.ol".

import "course.ol"
import "draw.ol"

const FOV = 46

global LOOKS = [
    {top: [0.30, 0.56, 0.84, 1], bottom: [0.80, 0.91, 0.98, 1], tiles: [Color(0.98, 0.90, 0.72), Color(0.86, 0.74, 0.54)], wall: Color(0.20, 0.46, 0.60), cloud: Color(0.90, 0.95, 1)},
    {top: [0.22, 0.16, 0.42, 1], bottom: [0.96, 0.62, 0.48, 1], tiles: [Color(0.98, 0.90, 0.82), Color(0.78, 0.66, 0.72)], wall: Color(0.52, 0.28, 0.50), cloud: Color(0.92, 0.62, 0.62)},
    {top: [0.02, 0.04, 0.13, 1], bottom: [0.16, 0.30, 0.50, 1], tiles: [Color(0.72, 0.80, 0.94), Color(0.54, 0.62, 0.80)], wall: Color(0.30, 0.34, 0.62), cloud: Color(0.22, 0.30, 0.50)}
]
global MOVERS = {mover: Color(0.93, 0.80, 0.36), piston: Color(0.86, 0.30, 0.30)}

global courseCam = nil
global baked = {number: 0, chunk: nil}
global clouds = []
global eye = {x: 0.0, y: 0.0, z: 0.0}   ## what the camera follows (followPoint)
global followed = nil                   ## the run that it was following
global ballSkin = nil
global ballTurn = nil

## `reach` is how far the shadows go: short of the clouds, which the course would darken. `skin` is a picture, wrapped round the ball.
func buildCourse(reach, skin)
    courseCam = gfx.camera(0, 10, 10, 0, 0, 0, FOV)
    gfx.ambient(0.44)
    ## From straight above: the shadow of the ball is where it is over, which is what a jump is aimed with.
    gfx.light("dir", 0, -1, 0, Color(0.53, 0.52, 0.49))
    gfx.shadows(reach)
    gfx.specular(0.12)
    ballTurn = gfx.quat()
    ballSkin = skin
    for look in LOOKS do
        look.sky = gradientImage(look.top, look.bottom)
    end
    var rng = Random(7)
    for i = 1, 26 do
        clouds.push({x: rng.rand(-24, 34), y: rng.rand(-18, -10), z: rng.rand(-22, 26), r: rng.rand(1.6, 3.6)})
    end
end

func lookOf(number)
    return LOOKS[(number - 1) % #LOOKS + 1]
end

## Goes to a point of a surface that has these slopes, and lies on it. Between push and pop.
func layOn(x, y, z, sx, sz)
    gfx.translate(x, y, z)
    gfx.rotateZ(math.deg(math.atan(sx)))
    gfx.rotateX(-math.deg(math.atan(sz)))
end

## How far down a tile is drawn: under the lowest of those that it touches, so that a step up shows a side and not a gap.
func bottomOf(course, cell)
    var low = middleOf(cell)
    for d in AROUND do
        var near = cellAt(course, cell.row + d[1], cell.col + d[2])
        if near then
            low = math.min(low, 2 * middleOf(near) - highestOf(near))
        end
    end
    return low - SLAB
end

func drawTile(course, cell)
    if cell.kind == "ramp" then
        gfx.push()
        layOn(cell.x + 0.5, middleOf(cell), cell.z + 0.5, cell.sx, cell.sz)
        gfx.cube(0, -SLAB / 2, 0, math.sqrt(1 + cell.sx * cell.sx), SLAB, math.sqrt(1 + cell.sz * cell.sz))
        gfx.pop()
    else
        var bottom = bottomOf(course, cell)
        gfx.cube(cell.x + 0.5, (cell.h + bottom) / 2, cell.z + 0.5, 1, cell.h - bottom, 1)
    end
end

## What does not move is baked once for a level: the tiles, in the colour that `colourOf(look, cell)` gives, those for which it is nil being left to the game, then what `more()` draws.
## Outside begin3d.
func bakeCourse(run, look, colourOf, more)
    if baked.number == run.number then
        return
    end
    if baked.chunk <> nil then
        gfx.freeChunk(baked.chunk)
    end
    baked.number = run.number
    gfx.beginChunk()
    gfx.noStroke()
    for cell in run.course.list do
        var colour = colourOf(look, cell)
        if colour <> nil then
            gfx.fill(colour)
            drawTile(run.course, cell)
        end
    end
    if more <> nil then
        more()
    end
    baked.chunk = gfx.endChunk()
end

func rollBall(ball, dt)
    var speed = rollSpeed(ball)
    if speed > 0.01 then
        ballTurn = gfx.quatAxis(ball.rollZ / speed, 0, -ball.rollX / speed, math.deg(speed * dt / ball.radius)).mul(ballTurn).normalize()
    end
end

## Behind a title, the course goes round.
func aimRound(course)
    var far = gfx.fitDistance(math.hypot(course.rows, course.cols) / 2, FOV)
    courseCam.lookAt(course.cols / 2, 0, course.rows / 2)
    courseCam.orbit(elapsedTime * 0.2, far * 0.8, far * 0.6)
    courseCam.setUp(0, 1, 0)
    courseCam.fovy = FOV
end

func drawClouds(look, low)
    gfx.segments(14)
    gfx.fill(look.cloud)
    for i, c in clouds do
        gfx.push()
        gfx.translate(c.x + math.sin(elapsedTime * 0.05 + i) * 2, c.y + low, c.z)
        gfx.scale(1.5, 0.55, 1)
        gfx.sphere(0, 0, 0, c.r)
        gfx.sphere(c.r * 0.8, -0.2, 0.4, c.r * 0.7)
        gfx.sphere(-c.r * 0.8, -0.1, -0.3, c.r * 0.65)
        gfx.pop()
    end
end

func drawMovers(course)
    for m in course.movers do
        gfx.fill(MOVERS[m.kind])
        gfx.cube(m.body.x, m.body.y, m.body.z, m.w, m.thick, m.d)
    end
end

func drawBall(ball)
    gfx.segments(32)
    gfx.push()
    gfx.translate(ball.x, ball.y, ball.z)
    gfx.rotateQuat(ballTurn)
    gfx.texture(ballSkin)
    gfx.fill(1, 1, 1)
    gfx.sphere(0, 0, 0, ball.radius)
    gfx.noTexture()
    gfx.pop()
end

## The sky and the course, in the eyes of courseCam, which is left open for what the game adds. `colourOf` and `more` are those of bakeCourse.
func beginCourse(run, colourOf, more = nil)
    var look = lookOf(run.number)
    bakeCourse(run, look, colourOf, more)
    gfx.clear(1, 1, 1)                 ## for the depth: the sky covers the colour
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    image.draw(look.sky, 0, 0, W, H)
    gfx.begin3d(courseCam)
    drawClouds(look, run.course.low)
    gfx.fill(1, 1, 1)
    gfx.drawChunk(baked.chunk)
    drawMovers(run.course)
end

## Moves `eye`, which the camera of a game goes by, towards a point, a little late: `rate` across and `rateUp` in height. It is there at once for another run, and when `atOnce`.
func followPoint(run, x, y, z, rate, rateUp, atOnce = false)
    if followed <> run or atOnce then
        followed = run
        eye.x = x
        eye.y = y
        eye.z = z
    end
    eye.x = math.approach(eye.x, x, rate, deltaTime)
    eye.y = math.approach(eye.y, y, rateUp, deltaTime)
    eye.z = math.approach(eye.z, z, rate, deltaTime)
end
