## A course made of tiles and the ball that rolls on it (marble, minigolf). The map of a level is read as it is seen from above: a grid of columns one unit wide, each with the plane of its
## top. A flat tile and a ramp are the same thing with another slope, so nothing below has to tell them apart. Then the same course as the physics of the engine sees it: a tile is a box that
## goes all the way down, what moves over the course is a box that is moved, and the ball is the only thing that is free. No drawing here (coursedraw.ol). Imported with "../lib/course.ol".
##
## In a map a digit is a tile and its height (STEP), a space the void, # a wall, ^ v < > a ramp that goes up that way, from the tile at its foot to the one at its head. The game says what
## its letters are, `pads`, a map from a letter to a kind of tile; a course has one "start" and one "goal".

const STEP = 0.4                ## what one digit of a map is worth in height
const WALL = 0.5                ## how far a wall stands above the highest tile beside it, when the game does not say
const SLAB = 0.5                ## the thickness of what moves, and of a tile seen from under
const RISES = {"^": [-1, 0], "v": [1, 0], "<": [0, -1], ">": [0, 1]}     ## the way a ramp goes up, in rows and columns
const DT = 1 / 120              ## a run is the same on every device: its steps do not follow the pictures
const DEEP = 6.0                ## how far under the lowest tile they all go: a ball that fell never comes back under the course
const SIDES = [[-1, 0], [1, 0], [0, -1], [0, 1]]
const AROUND = [[-1, -1], [-1, 0], [-1, 1], [0, -1], [0, 1], [1, -1], [1, 0], [1, 1]]

## The cell of a grid: false over the void, nil outside.
func cellAt(course, row, col)
    if row < 1 or row > course.rows or col < 1 or col > course.cols then
        return nil
    end
    return course.cells[row][col]
end

## The height of the top of a cell over a point of its square.
func topAt(cell, x, z)
    return cell.h + cell.sx * (x - cell.x) + cell.sz * (z - cell.z)
end

func middleOf(cell)
    return topAt(cell, cell.x + 0.5, cell.z + 0.5)
end

func highestOf(cell)
    return middleOf(cell) + (math.abs(cell.sx) + math.abs(cell.sz)) / 2
end

func readCells(map, pads)
    var cells = []
    for r, line in map do
        var row = []
        for c = 1, #map[1] do
            var ch = line.substr(c, 1)
            var cell = {ch: ch, kind: "floor", row: r, col: c, x: c - 1, z: r - 1, h: nil, sx: 0, sz: 0}
            if RISES[ch] <> nil then
                cell.kind = "ramp"
            elseif ch == "#" then
                cell.kind = "wall"
            elseif pads.has(ch) then
                cell.kind = pads[ch]
            elseif ch <> " " then
                cell.h = ch.number() * STEP
            end
            row.push(if ch == " " then false else cell)
        end
        cells.push(row)
    end
    return cells
end

## A tile written as a letter is as high as the tiles that it touches.
func levelPads(course)
    var waiting = course.list.filter(func(c) return c.h <> nil end)
    while #waiting > 0 do
        var from = waiting.pop()
        for d in SIDES do
            var to = cellAt(course, from.row + d[1], from.col + d[2])
            if to and to.h == nil and to.kind <> "ramp" and to.kind <> "wall" then
                to.h = from.h
                waiting.push(to)
            end
        end
    end
    for c in course.list do
        assert(c.h <> nil or c.kind == "ramp" or c.kind == "wall", "a letter with no height beside it: row {c.row}, column {c.col}")
    end
end

## A run of ramps goes evenly from the tile at its foot to the one at its head.
func slopeRamp(course, cell)
    var up = RISES[cell.ch]
    var along = func(n) return cellAt(course, cell.row + up[1] * n, cell.col + up[2] * n) end
    var foot = -1
    while along(foot).ch == cell.ch do
        foot -= 1
    end
    var head = 1
    while along(head).ch == cell.ch do
        head += 1
    end
    var slope = (along(head).h - along(foot).h) / (head - foot - 1)
    cell.sx = slope * up[2]
    cell.sz = slope * up[1]
    cell.h = along(foot).h - slope * (foot + 0.5) - (cell.sx + cell.sz) / 2
end

func raiseWall(course, cell)
    var top = nil
    for d in AROUND do
        var near = cellAt(course, cell.row + d[1], cell.col + d[2])
        if near and near.kind <> "wall" then
            top = math.max(top or 0, highestOf(near))
        end
    end
    assert(top <> nil, "a wall with no tile beside it: row {cell.row}, column {cell.col}")
    cell.h = top + course.wall
end

func onlyOf(course, kind)
    var found = course.list.filter(func(c) return c.kind == kind end)
    assert(#found == 1, "a course has one {kind}")
    return found[1]
end

## What moves goes from `from` to `to` (the middle of its top: x, height in digits, z) and back in `period` seconds; `size` is [width, depth], and `tall` how far it is over its top, for one
## that pushes.
func readMover(m)
    var tall = m.tall or 0
    return {
        kind: if tall > 0 then "piston" else "mover", w: m.size[1], d: m.size[2], thick: SLAB + tall, period: m.period,
        from: [m.from[1], m.from[2] * STEP + tall, m.from[3]], to: [m.to[1], m.to[2] * STEP + tall, m.to[3]],
        x: 0, y: 0, z: 0
    }
end

func placeMover(m, t)
    var k = (1 - math.cos(t / m.period * math.TAU)) / 2
    m.x = math.lerp(m.from[1], m.to[1], k)
    m.y = math.lerp(m.from[2], m.to[2], k)
    m.z = math.lerp(m.from[3], m.to[3], k)
end

func readCourse(level, pads, wall = nil)
    var course = {wall: wall or WALL, rows: #level.map, cols: #level.map[1], cells: readCells(level.map, pads), list: [], movers: []}
    for row in course.cells do
        course.list = course.list.concat(row.filter(func(c) return c end))
    end
    levelPads(course)
    for cell in course.list do
        if cell.kind == "ramp" then
            slopeRamp(course, cell)
        end
    end
    for cell in course.list do
        if cell.kind == "wall" then
            raiseWall(course, cell)
        end
    end
    course.low = course.list.reduce(func(low, c) return math.min(low, middleOf(c)) end, 1000)
    course.start = onlyOf(course, "start")
    course.goal = onlyOf(course, "goal")
    for m in level.movers or [] do
        course.movers.push(readMover(m))
    end
    return course
end

## The height of the middle of a box that goes from `top` down to under the whole course, and its own height.
func column(course, top)
    var low = course.low - DEEP
    return (top + low) / 2, top - low
end

## `surface` holds the options of physics.World.addBox that say how the ball rolls on the tile.
func layTile(world, course, cell, surface = nil)
    var y, h = column(course, middleOf(cell))
    var box = {x: cell.x + 0.5, y: y, z: cell.z + 0.5, h: h, slopeX: cell.sx, slopeZ: cell.sz}
    for name, value in surface or {} do
        box[name] = value
    end
    var tile = world.addBox(box)
    tile.cell = cell
end

## `settings` are those of physics.World; `lay`, called as layTile is, puts a tile in the world.
func worldOf(course, settings, lay)
    settings.timeStep = DT
    var world = physics.World(settings)
    for cell in course.list do
        lay(world, course, cell)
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

func rollSpeed(ball)
    return math.hypot(ball.rollX, ball.rollZ)
end

## What a run over a course is for any game: a class of the game extends it, with a method `step` that plays DT seconds: it calls this one first, then `stepWorld`. `events` tells what happened to whoever shows
## it or plays it.
class CourseRun
    func init(level, pads, settings, lay, ball, wall = nil)
        self.level = level
        self.course = readCourse(level, pads, wall)
        self.clock = 0.0        ## the time of what moves
        self.left = 0.0         ## the time not yet played, less than a step
        self.over = false
        self.events = []
        self.world = worldOf(self.course, settings, lay)
        self.ball = self.world.addSphere(ball)
        putBall(self.ball, 0, 0, 0)
    end

    func tell(name, strength = 1)
        self.events.push({name: name, strength: strength})
    end

    func play(dt)
        self.left += dt
        while self.left >= DT and not self.over do
            self.left -= DT
            self.step()
        end
    end

    func step()
        self.clock += DT
        placeMovers(self.course, self.clock)
    end

    ## Tells the hits that are harder than `over`.
    func tellHit(over)
        if self.ball.hit > over then
            self.tell("thud", self.ball.hit)
        end
    end

    func stepWorld()
        var ball = self.ball
        self.world.step()
        if ball.on <> nil then
            ball.rollX = ball.vx - ball.on.vx
            ball.rollZ = ball.vz - ball.on.vz
        end
    end
end
