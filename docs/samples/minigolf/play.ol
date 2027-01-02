## A hole that is played: the strokes, the ball that rolls, what the tiles and the obstacles do to it, the cup it falls into and the water. No drawing here.

import "holes.ol"
import "../lib/course.ol"

const PADS = {S: "start", G: "goal", s: "sand", i: "ice", "~": "water"}
const RADIUS = 0.17
const CLEAR = RADIUS + 0.05     ## how far from the water and the void a ball is put back
const GRAVITY = 14.0
const SOFT = 1.0                ## under this speed a contact does not bounce
const LOW_WALL = 0.3            ## a ball behind a wall is still seen
const HELD = 2.0                ## how far over its top a wall still stops the ball, which the edge of the cup can throw up
const FASTEST = 11.0            ## the speed of the strongest stroke
const CUP = 0.3                 ## from the middle of the hole to its edge: a ball slower than 4 or so falls in, a faster one jumps over it
const CUP_DEPTH = 0.5
const WATER_DEPTH = 0.15        ## how far the water is under the ground beside it
const SLOW = 0.08               ## a ball that has been slower than this for STILL_FOR seconds has stopped
const STILL_FOR = 0.3
const AWAY = 0.8                ## how long a ball is seen in the cup, or is gone once it is in the water or over the edge
const THUD = 0.8                ## a hit weaker than this is not told
const STROKES_MAX = 99
const BAR_WIDTH = 0.22
const BAR_HEIGHT = 0.34

const GREEN = {friction: 0.1, drag: 0.35, bounce: 0.3}
const SURFACES = {sand: {friction: 0.6, drag: 3.0, bounce: 0}, ice: {friction: 0.01, drag: 0.02, bounce: 0.3}, wall: {bounce: 0.7}}

## The eight boxes round the cup, whose top is level with the tile: [the middle, x and z, along, across, the degrees they are turned by]. Four leave a square of the tile, four cut its corners.
func cupSides(cell)
    var sides = []
    for i = 0, 7 do
        var far = if i % 2 == 0 then 0.5 else CUP * 1.45
        var middle = (CUP + far) / 2
        var a = math.rad(45 * i)
        sides.push([cell.x + 0.5 + math.cos(a) * middle, cell.z + 0.5 + math.sin(a) * middle, far - CUP, if i % 2 == 0 then 1 else CUP * 0.9, -45 * i])
    end
    return sides
end

func layGreen(world, course, cell)
    var surface = SURFACES[cell.kind] or GREEN
    if cell.kind <> "goal" then
        if cell.kind == "water" then
            cell.h -= WATER_DEPTH
        end
        layTile(world, course, cell, surface)
        if cell.kind == "wall" then
            world.addBox({x: cell.x + 0.5, y: cell.h + HELD / 2, z: cell.z + 0.5, h: HELD, bounce: surface.bounce})
        end
        return
    end
    var y, h = column(course, cell.h)
    for side in cupSides(cell) do
        var box = world.addBox({
            x: side[1], y: y, z: side[2], w: side[3], h: h, d: side[4], ry: side[5],
            friction: GREEN.friction, drag: GREEN.drag, bounce: GREEN.bounce
        })
        box.cell = cell
    end
    y, h = column(course, cell.h - CUP_DEPTH)
    world.addBox({x: cell.x + 0.5, y: y, z: cell.z + 0.5, h: h, friction: 1, drag: 8})
end

## The height of the ground at a point.
func groundAt(course, x, z)
    return topAt(cellAt(course, math.floor(z) + 1, math.floor(x) + 1), x, z)
end

## Whether the ground goes on all round a ball that lies there, with no water and no void that it could slide into.
func isSafe(course, x, z)
    for d in AROUND do
        var near = cellAt(course, math.floor(z + d[1] * CLEAR) + 1, math.floor(x + d[2] * CLEAR) + 1)
        if not near or near.kind == "water" then
            return false
        end
    end
    return true
end

## Where a ball that was struck from (x, y, z) is put back: there, but for one that only the edge of its tile held, which would slide off again and again. That one goes inside the nearest
## flat tile.
func safeSpot(course, x, y, z)
    if isSafe(course, x, z) then
        return [x, y, z]
    end
    var spot = nil
    var least = math.INF
    for cell in course.list do
        if not ["water", "wall", "goal", "ramp"].has(cell.kind) then
            var nx = math.clamp(x, cell.x + CLEAR, cell.x + 1 - CLEAR)
            var nz = math.clamp(z, cell.z + CLEAR, cell.z + 1 - CLEAR)
            var far = math.hypot(nx - x, nz - z)
            if far < least then
                least = far
                spot = [nx, cell.h + RADIUS, nz]
            end
        end
    end
    return spot
end

class Hole extends CourseRun
    func init(number)
        super.init(HOLES[number], PADS, {gravity: GRAVITY, bounceOver: SOFT}, layGreen, {radius: RADIUS}, LOW_WALL)
        self.number = number
        self.strokes = 0
        self.stillFor = STILL_FOR
        self.holed = false
        self.lost = false       ## in the water or over the edge
        self.away = 0.0         ## what is left of AWAY
        self.turning = []
        self.setObstacles()
        var c = self.course.start
        self.spot = [c.x + 0.5, c.h + RADIUS, c.z + 0.5]        ## where the ball was struck from last
        self.putBack()
    end

    func setObstacles()
        var course = self.course
        course.planks = []
        for p in self.level.planks or [] do
            var plank = {x: p[1], y: groundAt(course, p[1], p[2]) + LOW_WALL / 2, z: p[2], w: p[3], h: LOW_WALL, d: BAR_WIDTH, ry: -p[4], bounce: SURFACES.wall.bounce}
            course.planks.push(plank)
            self.world.addBox(plank)
        end
        course.posts = []
        for p in self.level.posts or [] do
            var y = groundAt(course, p[1], p[2])
            course.posts.push({x: p[1], y: y, z: p[2], radius: p[3]})
            ## A sphere whose middle is at the height of that of the ball meets it as an upright post does.
            self.world.addSphere({kind: "fixed", x: p[1], y: y + RADIUS, z: p[2], radius: p[3], bounce: 0.95})
        end
        course.mills = self.level.mills or []
        for b in self.level.bars or [] do
            self.addTurning({
                kind: "moved", x: b.at[1], y: groundAt(course, b.at[1], b.at[2]) + BAR_HEIGHT / 2 + 0.02, z: b.at[2], w: 2 * b.arm, h: BAR_HEIGHT, d: BAR_WIDTH
            }, "ry", b.period, 0)
        end
        for m in course.mills do
            m.y = groundAt(course, m.at[1], m.at[2]) + m.arm + 0.03
            for start in [0, 90] do
                self.addTurning({kind: "moved", x: m.at[1], y: m.y, z: m.at[2], w: 2 * m.arm, h: BAR_HEIGHT, d: BAR_WIDTH / 2, rz: start}, "rz", m.period, start)
            end
        end
    end

    func addTurning(box, axis, period, start)
        box.bounce = 0.3
        self.turning.push({body: self.world.addBox(box), axis: axis, speed: 360 / period, start: start})
    end

    func putBack()
        putBall(self.ball, self.spot[1], self.spot[2], self.spot[3])
        self.lost = false
    end

    ## Whether the ball has stopped, and waits to be struck.
    func ready()
        return self.stillFor >= STILL_FOR
    end

    ## Strikes the ball towards `angle`, in degrees from x to z, with `power` from 0 to 1.
    func strike(angle, power)
        var ball = self.ball
        self.spot = safeSpot(self.course, ball.x, ball.y, ball.z)
        self.strokes = math.min(self.strokes + 1, STROKES_MAX)
        self.stillFor = 0.0
        ball.vx += math.cos(math.rad(angle)) * power * FASTEST
        ball.vz += math.sin(math.rad(angle)) * power * FASTEST
        self.tell("strike", power)
    end

    func step()
        var ball = self.ball
        super.step()
        for t in self.turning do
            t.body[t.axis] = t.start + t.speed * self.clock
        end
        self.stepWorld()
        if self.away > 0 then
            self.away -= DT
            if self.away <= 0 then
                self.comeBack()
            end
            return
        end
        self.tellHit(THUD)
        self.stillFor = if ball.grounded and rollSpeed(ball) < SLOW then self.stillFor + DT else 0.0
        self.look()
    end

    ## Whether the ball is in the cup, in the water or over the edge.
    func look()
        var ball = self.ball
        var goal = self.course.goal
        if math.hypot(ball.x - goal.x - 0.5, ball.z - goal.z - 0.5) < CUP and ball.y < goal.h then
            self.holed = true
            self.leave("goal")
        elseif (ball.on <> nil and ball.on.cell <> nil and ball.on.cell.kind == "water") or ball.y < self.course.low - 1 then
            self.lost = true
            self.strokes = math.min(self.strokes + 1, STROKES_MAX)
            self.leave("splash")
        end
    end

    func leave(event)
        self.tell(event)
        self.away = AWAY
        self.stillFor = 0.0
    end

    func comeBack()
        if self.holed then
            self.over = true
        else
            self.putBack()
            self.tell("back")
        end
    end
end
