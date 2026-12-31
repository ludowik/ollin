## The ball: a sphere that rolls on the columns of a course (course.ol) and on what moves over it. Everything that it touches is met the same way, by the point of it that is the nearest to the
## middle of the ball: the floor pushes it up, a wall aside, and the edge of a tile lets it roll over. No drawing here.

import "course.ol"

const RADIUS = 0.28
const GRAVITY = 14.0
const PUSH = 8.0                ## the acceleration of the full tilt
const AIR_PUSH = 0.45           ## the part of it that is left in the air
const ROLLING = 0.55            ## the part of the speed lost in a second of rolling
const BOUNCE = 0.35
const SOFT = 1.8                ## under this speed a contact does not bounce
const SPRING = 7.4              ## the speed a spring gives
const FLOOR = 0.6               ## a surface whose normal is higher than this carries the ball

class Ball
    func init(x, y, z)
        self.put(x, y, z)
    end

    func put(x, y, z)
        self.x = x
        self.y = y
        self.z = z
        self.vx = 0.0
        self.vy = 0.0
        self.vz = 0.0
        self.grounded = false
        self.on = nil           ## the cell under the ball, when it is on one
        self.carry = nil        ## the mover that it is on
        self.driftX = 0.0       ## the speed that the mover gave it, which it keeps in the air
        self.driftZ = 0.0
        self.hit = 0.0          ## how hard the last step hit something
    end

    func speed()
        return math.hypot(self.vx, self.vz)
    end

    ## One step of time, short enough for the ball never to go through a wall. `ax` and `az` are the tilt, from -1 to 1 each.
    func step(course, dt, ax, az)
        var push = PUSH * (if self.grounded then 1 else AIR_PUSH) * dt
        self.vx += ax * push
        self.vz += az * push
        self.vy -= GRAVITY * dt
        if self.grounded then
            var keep = 1 - ROLLING * dt
            self.vx *= keep
            self.vz *= keep
        end
        self.x += (self.vx + self.driftX) * dt
        self.y += self.vy * dt
        self.z += (self.vz + self.driftZ) * dt
        self.grounded = false
        self.on = nil
        self.hit = 0.0
        var under = cellUnder(course, self.x, self.z)
        ## The cell under the ball first: raised onto it, the ball no longer touches the sides of the tiles around.
        if under then
            self.meetCell(under)
        end
        var row = math.floor(self.z) + 1
        var col = math.floor(self.x) + 1
        for r = row - 1, row + 1 do
            for c = col - 1, col + 1 do
                var cell = cellAt(course, r, c)
                if cell and cell <> under then
                    self.meetCell(cell)
                end
            end
        end
        if self.grounded then
            self.carry = nil
        end
        for mover in course.movers do
            self.meetMover(mover)
        end
        if self.grounded then
            self.driftX = if self.carry <> nil then self.carry.vx else 0.0
            self.driftZ = if self.carry <> nil then self.carry.vz else 0.0
        end
    end

    ## A tile is solid all the way down, so that a ball that fell never comes back under the course.
    func meetCell(cell)
        if cell.gone then
            return
        end
        var qx = math.clamp(self.x, cell.x, cell.x + 1)
        var qz = math.clamp(self.z, cell.z, cell.z + 1)
        var top = topAt(cell, qx, qz)
        if self.y - top >= RADIUS then
            return
        end
        if qx == self.x and qz == self.z then
            var up = 1 / math.sqrt(1 + cell.sx * cell.sx + cell.sz * cell.sz)
            var depth = RADIUS - (self.y - top) * up
            if depth > 0 and self.push(-cell.sx * up, up, -cell.sz * up, depth, 0, 0, 0) then
                self.on = cell
            end
            return
        end
        if self.meet(qx, math.min(self.y, top), qz, 0, 0, 0) then
            self.on = cell
        end
    end

    func meetMover(m)
        if self.y > m.y + RADIUS or self.y < m.y - m.thick - RADIUS then
            return
        end
        var qx = math.clamp(self.x, m.x - m.w / 2, m.x + m.w / 2)
        var qz = math.clamp(self.z, m.z - m.d / 2, m.z + m.d / 2)
        var qy = math.clamp(self.y, m.y - m.thick, m.y)
        var held = false
        if qx == self.x and qz == self.z and qy == self.y then
            held = self.push(0, 1, 0, RADIUS + m.y - self.y, m.vx, m.vy, m.vz)
        else
            held = self.meet(qx, qy, qz, m.vx, m.vy, m.vz)
        end
        if held then
            self.carry = m
        end
    end

    ## Meets the point (qx, qy, qz) of something that moves at (sx, sy, sz). Whether it carries the ball.
    func meet(qx, qy, qz, sx, sy, sz)
        var dx = self.x - qx
        var dy = self.y - qy
        var dz = self.z - qz
        var d = math.sqrt(dx * dx + dy * dy + dz * dz)
        if d >= RADIUS or d == 0 then
            return false
        end
        return self.push(dx / d, dy / d, dz / d, RADIUS - d, sx, sy, sz)
    end

    ## Out along the normal by `depth`, the speed towards the surface being lost or sent back. Whether the surface carries the ball.
    func push(nx, ny, nz, depth, sx, sy, sz)
        self.x += nx * depth
        self.y += ny * depth
        self.z += nz * depth
        var carries = ny > FLOOR
        ## The speed of a ball on a mover is told from the mover, which takes it along.
        if carries then
            sx = 0
            sz = 0
        end
        var into = (self.vx - sx) * nx + (self.vy - sy) * ny + (self.vz - sz) * nz
        if into < 0 then
            var back = -into * (if -into > SOFT then 1 + BOUNCE else 1)
            self.vx += nx * back
            self.vy += ny * back
            self.vz += nz * back
            self.hit = math.max(self.hit, -into)
        end
        if carries then
            self.grounded = true
        end
        return carries
    end
end
