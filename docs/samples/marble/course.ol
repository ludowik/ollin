## A course, read from the map of a level (levels.ol): a grid of columns one unit wide, each with the plane of its top. A flat tile and a ramp are the same thing with
## another slope, so nothing below has to tell them apart. No drawing here.

const STEP = 0.4                ## what one digit of a map is worth in height
const WALL = 0.5                ## how far a wall stands above the highest tile beside it
const SLAB = 0.5                ## the thickness of what moves, and of a tile seen from under
const RISES = {"^": [-1, 0], "v": [1, 0], "<": [0, -1], ">": [0, 1]}     ## the way a ramp goes up, in rows and columns
const PADS = {S: "start", G: "goal", c: "check", j: "spring", x: "crumble"}
const SIDES = [[-1, 0], [1, 0], [0, -1], [0, 1]]
const AROUND = [[-1, -1], [-1, 0], [-1, 1], [0, -1], [0, 1], [1, -1], [1, 0], [1, 1]]

## The cell of a grid: false over the void, nil outside.
func cellAt(course, row, col)
    if row < 1 or row > course.rows or col < 1 or col > course.cols then
        return nil
    end
    return course.cells[row][col]
end

## The one under a point, which may have fallen away.
func cellUnder(course, x, z)
    return cellAt(course, math.floor(z) + 1, math.floor(x) + 1)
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

func readCells(map)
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
            elseif PADS[ch] <> nil then
                cell.kind = PADS[ch]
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
    cell.h = top + WALL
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
        x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: 0
    }
end

## Where a mover is at the time `t`, `dt` after the last one: its speed is what the ball on it is carried by.
func placeMover(m, t, dt)
    var k = (1 - math.cos(t / m.period * math.TAU)) / 2
    var x = math.lerp(m.from[1], m.to[1], k)
    var y = math.lerp(m.from[2], m.to[2], k)
    var z = math.lerp(m.from[3], m.to[3], k)
    m.vx = if dt > 0 then (x - m.x) / dt else 0
    m.vy = if dt > 0 then (y - m.y) / dt else 0
    m.vz = if dt > 0 then (z - m.z) / dt else 0
    m.x = x
    m.y = y
    m.z = z
end

## What is under a point no higher than `y`: the height of the top and its slopes, or nil over the void. A mover may be over a tile.
func groundUnder(course, x, y, z)
    var top, sx, sz = nil, 0, 0
    var cell = cellUnder(course, x, z)
    if cell and not cell.gone and topAt(cell, x, z) <= y then
        top = topAt(cell, x, z)
        sx = cell.sx
        sz = cell.sz
    end
    for m in course.movers do
        if math.abs(x - m.x) < m.w / 2 and math.abs(z - m.z) < m.d / 2 and m.y <= y and (top == nil or m.y > top) then
            top = m.y
            sx = 0
            sz = 0
        end
    end
    return top, sx, sz
end

func readCourse(level)
    var course = {rows: #level.map, cols: #level.map[1], cells: readCells(level.map), list: [], movers: []}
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
