## A run over a course: the clock, the falls and the checkpoints, what the tiles do, and the stars. No drawing here.

import "levels.ol"
import "../lib/course.ol"

const PADS = {S: "start", G: "goal", c: "check", j: "spring", x: "crumble"}
const RADIUS = 0.28
const GRAVITY = 14.0
const PUSH = 8.0                ## the acceleration of the full tilt
const AIR_PUSH = 0.45           ## the part of it that is left in the air
const ROLLING = 0.55            ## the part of the speed lost in a second of rolling
const BOUNCE = 0.35
const SOFT = 1.8                ## under this speed a contact does not bounce
const FALL_DEPTH = 5.0          ## how far under the lowest tile a ball is lost, before the end of the tiles (DEEP)
const CRUMBLE = 0.6             ## how long a crumbling tile holds once it is touched
const SPRING = 7.4              ## the speed a spring gives
const REACH = 0.5               ## how near the middle of the goal the ball has to be
const THUD = 1.2                ## a hit weaker than this is not told
const TIME_MAX = 5999           ## the clock stops here: 99 minutes and 59 seconds

class Run extends CourseRun
    func init(number)
        super.init(LEVELS[number], PADS, {gravity: GRAVITY, bounceOver: SOFT}, layTile, {radius: RADIUS, bounce: BOUNCE, drag: ROLLING})
        self.number = number
        self.time = 0.0         ## it waits for the first tilt, which `clock` does not
        self.started = false
        self.tiltX = 0.0
        self.tiltZ = 0.0
        self.falls = 0
        self.falling = false
        self.spawn = self.course.start
        self.cracked = []       ## the crumbling tiles that were touched, as the physics knows them
        self.respawn()
    end

    ## Back to the last checkpoint, with the tiles that had fallen.
    func respawn()
        var c = self.spawn
        putBall(self.ball, c.x + 0.5, c.h + RADIUS, c.z + 0.5)
        self.falling = false
        for tile in self.cracked do
            if tile.cell.gone then
                layTile(self.world, self.course, tile.cell)
            end
            tile.cell.gone = false
            tile.cell.since = nil
        end
        self.cracked = []
    end

    ## Plays `dt` seconds with the tilt (ax, az), each from -1 to 1. The clock starts with the first tilt.
    func update(dt, ax, az)
        if self.over then
            return
        end
        if ax <> 0 or az <> 0 then
            self.started = true
        end
        self.tiltX = ax
        self.tiltZ = az
        self.play(dt)
    end

    func step()
        self.clock += DT
        if self.started then
            self.time = math.min(self.time + DT, TIME_MAX)
        end
        placeMovers(self.course, self.clock)
        var ball = self.ball
        var push = PUSH * (if ball.grounded then 1 else AIR_PUSH) * DT
        ball.vx += self.tiltX * push
        ball.vz += self.tiltZ * push
        self.stepWorld()
        if ball.hit > THUD then
            self.tell("thud", ball.hit)
        end
        self.crumble()
        if ball.on <> nil and ball.on.cell <> nil then
            self.touch(ball.on)
        end
        var under = self.course.low - ball.y
        if under > 0.5 and not self.falling then
            self.falling = true
            self.tell("fall")
        end
        if under > FALL_DEPTH then
            self.falls += 1
            self.respawn()
            self.tell("respawn")
        end
    end

    ## What the tile under the ball does.
    func touch(tile)
        var ball = self.ball
        var cell = tile.cell
        if cell.kind == "spring" then
            ball.vy = SPRING
            ball.grounded = false
            self.tell("spring")
        elseif cell.kind == "crumble" and cell.since == nil then
            cell.since = self.clock
            self.cracked.push(tile)
            self.tell("crack")
        elseif cell.kind == "check" and cell <> self.spawn then
            self.spawn = cell
            self.tell("check")
        elseif cell.kind == "goal" and math.hypot(ball.x - cell.x - 0.5, ball.z - cell.z - 0.5) < REACH then
            self.over = true
            self.tell("goal")
        end
    end

    func crumble()
        for tile in self.cracked do
            if not tile.cell.gone and self.clock - tile.cell.since > CRUMBLE then
                tile.cell.gone = true
                tile.remove()
            end
        end
    end
end

## A time in tenths of a second, cut and not rounded: what the clock shows, and so what the stars are given for.
func tenthsOf(time)
    return math.floor(time * 10)
end

## The stars of a time: one for the finish, two and three for the times of the level.
func starsFor(level, time)
    time = tenthsOf(time) / 10
    if time <= level.gold then
        return 3
    end
    return if time <= level.silver then 2 else 1
end

func timeText(time)
    var tenths = tenthsOf(time)
    if tenths < 600 then
        return "{tenths // 10}.{tenths % 10}"
    end
    return "{tenths // 600}:{tenths // 10 % 60:02d}.{tenths % 10}"
end
