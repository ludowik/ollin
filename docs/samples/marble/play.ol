## A run over a course: the clock, the falls and the checkpoints, what the tiles do, and the stars. No drawing here: `events` tells what happened to whoever shows it or plays it.

import "ball.ol"
import "levels.ol"

const FALL_DEPTH = 5.0          ## how far under the lowest tile a ball is lost, before the end of the tiles (DEEP)
const CRUMBLE = 0.6             ## how long a crumbling tile holds once it is touched
const SPRING = 7.4              ## the speed a spring gives
const REACH = 0.5               ## how near the middle of the goal the ball has to be
const THUD = 1.2                ## a hit weaker than this is not told
const TIME_MAX = 5999           ## the clock stops here: 99 minutes and 59 seconds

class Run
    func init(number)
        self.number = number
        self.level = LEVELS[number]
        self.course = readCourse(self.level)
        self.time = 0.0
        self.clock = 0.0        ## the time of what moves, which does not wait for the ball
        self.left = 0.0         ## the time not yet played, less than a step
        self.started = false
        self.over = false
        self.falls = 0
        self.falling = false
        self.events = []
        self.spawn = self.course.start
        self.world = worldOf(self.course)
        self.ball = addBall(self.world)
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

    func tell(name, strength = 1)
        self.events.push({name: name, strength: strength})
    end

    ## Plays `dt` seconds with the tilt (ax, az), each from -1 to 1. The clock starts with the first tilt.
    func update(dt, ax, az)
        if self.over then
            return
        end
        if ax <> 0 or az <> 0 then
            self.started = true
        end
        self.left += dt
        while self.left >= DT and not self.over do
            self.left -= DT
            self.step(ax, az)
        end
    end

    func step(ax, az)
        self.clock += DT
        if self.started then
            self.time = math.min(self.time + DT, TIME_MAX)
        end
        placeMovers(self.course, self.clock)
        var ball = self.ball
        stepBall(self.world, ball, ax, az)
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
