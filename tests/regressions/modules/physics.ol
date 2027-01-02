## The physics module: what falls, rolls, bounces, is carried and rests.

func near(a, b, margin = 0.001)
    return math.abs(a - b) <= margin
end

func refused(f, said)
    try
        f()
    catch e
        return "{e}".find(said) <> nil
    end
    return false
end

## A world with a floor whose top is at 0, and a ball on it.
func worldWith(floor = nil, ball = nil)
    var world = physics.World()
    floor = floor or {}
    ball = ball or {}
    floor.y = -0.5
    floor.w = floor.w or 100
    floor.d = floor.d or 100
    world.addBox(floor)
    ball.y = ball.y or 0.5
    return world, world.addSphere(ball)
end

func play(world, seconds)
    for i = 1, math.round(seconds * 120) do
        world.step()
    end
end

## A fall, as it is worked out by hand, then the floor.
var sky = physics.World({gravity: 10})
var stone = sky.addSphere({y: 100, vx: 2})
play(sky, 1)
assert(near(stone.y, 95, 0.05) and near(stone.vy, -10) and near(stone.x, 2) and not stone.grounded and stone.on == nil, "a fall")
var world, ball = worldWith(nil, {y: 3})
play(world, 3)
assert(near(ball.y, 0.5) and ball.grounded and ball.resting and ball.vy == 0 and ball.radius == 0.5, "it lies on the floor")
assert(instanceOf(world, physics.World))

## The gravity goes where it is asked, and without any nothing falls.
var side = physics.World({gravity: [3, 0, 0]})
var aside = side.addSphere({})
var still = physics.World({gravity: 0})
var afloat = still.addSphere({vz: 1})
play(side, 1)
play(still, 1)
assert(near(aside.vx, 3) and aside.y == 0 and near(afloat.z, 1) and afloat.y == 0)

## A bounce gives back its part of the speed: `bounce` of the height is its square. The surface says it before the ball does.
func highest(floor, bounce)
    var w, b = worldWith(floor, {y: 4.5, bounce: bounce})
    while b.hit == 0 do
        w.step()
    end
    assert(near(b.hit, math.sqrt(2 * 9.81 * 4), 0.1), "how hard it hit")
    var top = 0
    for i = 1, 120 do
        w.step()
        top = math.max(top, b.y - 0.5)
    end
    return top
end
assert(near(highest({}, 0.5), 1, 0.05) and near(highest({bounce: 0.5}, 0), 1, 0.05) and highest({bounce: 0}, 0.5) < 0.001)
var hard = physics.World({bounceOver: 100})
hard.addBox({y: -0.5, w: 9, d: 9, bounce: 1})
var dull = hard.addSphere({y: 2})
play(hard, 2)
assert(dull.resting, "under the speed asked, nothing bounces")
for pace in [0.001, 0.04, 0.06, 0.1] do
    var w = physics.World({timeStep: pace})
    w.addBox({y: -0.5, w: 9, d: 9, bounce: 0.8})
    var b = w.addSphere({y: 2})
    for i = 1, 20 / pace do
        w.step()
    end
    assert(b.resting, "with steps of {pace}, it ends by lying still")
end

## A wall stops it, whatever its speed, and a step is a wall.
for speed in [1, 10, 100, 2000] do
    var w, b = worldWith(nil, {vx: speed})
    w.addBox({x: 20, y: 1, h: 2, d: 100, w: 0.1})
    var hits = []
    for i = 1, 21 / speed * 120 + 1 do
        w.step()
        hits = hits.concat(b.contacts().filter(func(c) return c.nx < -0.99 end))
    end
    assert(near(b.x, 19.45) and near(b.vx, 0), "the wall holds at {speed}: {b.x}")
    assert(#hits == 1 and near(hits[1].x, 19.95) and near(hits[1].y, 0.5) and hits[1].other.x == 20 and near(hits[1].speed, speed) and b.hit <= speed)
end

## The joints of a floor are not felt: a row of boxes is one box, on the flat, on a slope and along a wall of several parts.
const SPEED = 3.71             ## it must come to a joint from everywhere: not by a whole number of steps
func rollOver(add, slope)
    var w = physics.World()
    for i = 0, 29 do
        add(w, i)
    end
    var b = w.addSphere({x: 0.3, y: 0.28 * math.sqrt(1 + slope * slope) + slope * 0.3, radius: 0.28, vx: SPEED, vy: SPEED * slope})
    var off = 0
    for i = 1, 600 do
        w.step()
        if b.x < 29 and b.x > 0 then
            off = math.max(off, math.abs(b.y - slope * b.x - 0.28 * math.sqrt(1 + slope * slope)))
        end
    end
    return off, b
end
var off, rolled = rollOver(func(w, i) w.addBox({x: i + 0.5, y: -0.5, d: 3}) end, 0)
assert(off < 0.000001 and near(rolled.vx, SPEED, 0.000001) and near(rolled.x, 0.3 + 5 * SPEED, 0.0001), "tiles side by side: {off}, {rolled.vx}")
off, rolled = rollOver(func(w, i) w.addBox({x: i + 0.5, y: -1.5 + (i + 0.5) * 0.2, h: 3, d: 3, slopeX: 0.2}) end, 0.2)
assert(off < 0.001, "a slope of several tiles: {off}")
off, rolled = rollOver(func(w, i)
    w.addBox({x: i + 0.5, y: -0.5, d: 3})
    w.addBox({x: i + 0.5, y: 0.5, z: 0.78})
end, 0)
assert(off < 0.000001 and near(rolled.vx, SPEED, 0.000001), "along a wall")
var tiles = physics.World()
for i = 0, 29 do
    tiles.addBox({x: i + 0.5, y: -0.5, d: 3})
end
var back = tiles.addSphere({x: 29, y: 0.28, radius: 0.28, vx: -SPEED})
play(tiles, 5)
assert(near(back.vx, -SPEED, 0.000001) and near(back.x, 29 - 5 * SPEED, 0.0001), "the other way: {back.vx}")

## Two speeds lost: a part of it each second, or as much each second until it stops.
var w1, b1 = worldWith({drag: 0.5}, {vx: 10})
var w2, b2 = worldWith({friction: 0.1}, {vx: 2})
play(w1, 1)
play(w2, 1)
assert(near(b1.vx, 10 * 0.6065, 0.01) and near(b2.vx, 2 - 0.981, 0.001), "{b1.vx} {b2.vx}")
play(w2, 3)
assert(b2.resting and b2.vx == 0 and near(b2.x, 4 / (2 * 0.981), 0.02), "it goes as far as the friction lets it: {b2.x}")

## The foot of a slope, and its crest, are met as those of a box that is turned: no jump, and never in the air.
func climb(slope, turned, way)
    var w = physics.World()
    w.addBox({x: -10, y: -0.5, w: 20, d: 4})
    var k = math.sqrt(1 + slope * slope)
    if turned then
        w.addBox({x: 5 / k + 0.5 * slope / k, y: 5 * slope / k - 0.5 / k, w: 10, d: 4, rz: math.deg(math.atan2(slope, 1))})
    else
        w.addBox({x: 5, y: 5 * slope - 5, w: 10, h: 10, d: 4, slopeX: slope})
    end
    var b = if way > 0 then w.addSphere({x: -1, y: 0.28, radius: 0.28, vx: 2}) else w.addSphere({x: 1, y: slope + 0.28 * k, radius: 0.28})
    var places = []
    w.step()
    for i = 1, 150 do
        w.step()
        assert(b.grounded, "slope {slope}, turned {turned}, way {way}: in the air at {b.x}")
        places.push(b.x)
        places.push(b.y)
    end
    return places
end
for slope in [0.2, 0.4, 1] do
    for way in [1, -1] do
        var upright, leant = climb(slope, false, way), climb(slope, true, way)
        for i = 1, #upright do
            assert(near(upright[i], leant[i], 0.000001), "slope {slope}, way {way}, {i}: {upright[i]} {leant[i]}")
        end
    end
end
## Beyond an edge that slants, the way out is straight from that edge: from under it along z, and from above its end.
func outOf(options, x, y, z)
    var w = physics.World({gravity: 0})
    w.addBox(options)
    var b = w.addSphere({x: x, y: y, z: z})
    w.step()
    return b.contacts()[1]
end
var edge = outOf({w: 10, h: 10, slopeX: 1}, 0, 5.3, 0.7)
assert(near(edge.z, 0.5) and near(edge.x, 0.15) and near(edge.y, 5.15) and near(edge.nx, -edge.ny), "{edge.x} {edge.y} {edge.z}")
edge = outOf({d: 10, h: 10, slopeZ: 1}, 0.7, 5.3, 0)
assert(near(edge.x, 0.5) and near(edge.z, 0.15) and near(edge.y, 5.15) and near(edge.nz, -edge.ny), "{edge.x} {edge.y} {edge.z}")
var crest = outOf({w: 10, h: 10, slopeX: 1}, 4.9, 10.3, 0)
assert(near(crest.x, 5) and near(crest.y, 10) and crest.nx < 0 and crest.ny > 0.9, "{crest.x} {crest.y}")

## Slanting both ways, no point of the top is nearer than the one that is told.
math.seed(3)
func slanted(x, z)
    return 10 + 1.5 * math.clamp(x, -2, 2) + 1.5 * math.clamp(z, -2, 2)
end
var tried = 0
for i = 1, 400 do
    var x, z = math.rand(-2.4, 2.4), math.rand(-2.4, 2.4)
    var y = slanted(x, z) + math.rand(0.1, 0.9)
    var told = outOf({w: 4, h: 20, d: 4, slopeX: 1.5, slopeZ: 1.5}, x, y, z)
    if told <> nil then
        tried += 1
        var far = math.hypot(math.hypot(x - told.x, y - told.y), z - told.z)
        for along = -2, 2, 0.05 do
            for t in [[along, 2], [along, -2], [2, along], [-2, along], [along, along]] do
                assert(far <= math.hypot(math.hypot(x - t[1], y - slanted(t[1], t[2])), z - t[2]) + 0.000001, "{x} {z}: {far}")
            end
        end
    end
end
assert(tried > 60)

## The friction holds on a slope up to its own steepness.
func slide(slope, friction)
    var w = physics.World()
    w.addBox({w: 50, h: 30, d: 3, slopeX: slope, friction: friction})
    var b = w.addSphere({y: 15 + 0.5 * math.sqrt(1 + slope * slope)})
    play(w, 1.5)
    return b
end
assert(slide(0.2, 0.25).resting and near(slide(0.2, 0.25).x, 0, 0.01), "held")
var sliding = slide(0.2, 0.1)
assert(not sliding.resting and sliding.vx < -1, "let go")
var steep = slide(1, 0.5)
assert(near(math.hypot(steep.vx, steep.vy), 9.81 * 1.5 * (1 - 0.5) / math.sqrt(2), 0.05), "a steep slope is pressed less")
var across = physics.World()
across.addBox({w: 3, h: 30, d: 50, slopeZ: 0.2})
var rolling = across.addSphere({y: 15 + 0.5 * math.sqrt(1.04)})
play(across, 1)
assert(near(rolling.z, -9.81 * 0.2 / 1.04 / 2, 0.01) and rolling.x == 0 and near(rolling.y - 0.2 * rolling.z, 15 + 0.5 * math.sqrt(1.04)))
## A box turned by hand is the same slope: along x for a turn about z.
var ramp = physics.World()
ramp.addBox({w: 50, d: 3, rz: 30})
var down = ramp.addSphere({y: 1 / math.cos(math.rad(30))})
play(ramp, 1)
assert(near(math.hypot(down.vx, down.vy), 9.81 * 0.5, 0.01) and down.vx < 0 and near(down.y, math.tan(math.rad(30)) * down.x + 1 / math.cos(math.rad(30)), 0.001))
## About x, then y: a slab stood on its side, and turned to face x.
var turned = physics.World({gravity: 0})
turned.addBox({w: 6, h: 0.2, d: 6, rx: 90, ry: 90})
var thrown = turned.addSphere({x: 3, y: 2, z: 2, vx: -5})
play(turned, 1)
assert(near(thrown.x, 0.6) and near(thrown.y, 2), "{thrown.x}")
## Turned about the three: a small ball goes by a corner, or meets it. `place` is where a point of the box is.
func place(x, y, z)
    var a, b, c = math.rad(30), math.rad(40), math.rad(50)
    y, z = y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a)
    x, z = x * math.cos(b) + z * math.sin(b), z * math.cos(b) - x * math.sin(b)
    x, y = x * math.cos(c) - y * math.sin(c), x * math.sin(c) + y * math.cos(c)
    return x, y, z
end
for corner in [[1, 1], [1, -1], [-1, 1], [-1, -1]] do
    for far in [1.9, 2.1] do
        var w = physics.World({gravity: 0})
        w.addBox({w: 4, h: 0.5, d: 4, rx: 30, ry: 40, rz: 50})
        var x, y, z = place(corner[1] * far, 1, corner[2] * far)
        var tx, ty, tz = place(corner[1] * far, 0, corner[2] * far)
        var b = w.addSphere({radius: 0.05, x: x, y: y, z: z, vx: tx - x, vy: ty - y, vz: tz - z})
        play(w, 2)
        assert(near(b.vx * b.vx + b.vy * b.vy + b.vz * b.vz, if far < 2 then 0 else 1), "corner {corner[1]}, {corner[2]} at {far}")
    end
end
## Put inside a box, it goes out by the shortest way.
var full = physics.World({gravity: 0})
full.addBox({w: 4, h: 6, d: 8})
var stuck = [full.addSphere({x: 1.5}), full.addSphere({x: -1.5}), full.addSphere({y: 2.9, x: 1}), full.addSphere({y: -2.9, x: 1}), full.addSphere({z: 3.9, x: -1}), full.addSphere({z: -3.9, x: -1})]
full.step()
assert(stuck[1].x == 2.5 and stuck[2].x == -2.5 and stuck[3].y == 3.5 and stuck[4].y == -3.5 and stuck[5].z == 4.5 and stuck[6].z == -4.5)

## What a program moves takes along what it carries, sideways and up, and pushes what it meets.
var w3 = physics.World()
var ferry = w3.addBox({y: -0.5, w: 4, d: 4, kind: "moved"})
var rider = w3.addSphere({y: 0.5})
var n = 0
w3.update(0.25, func()
    n += 1
    ferry.x += 0.01
    ferry.y += 0.005
end)
assert(n == 30 and near(rider.x, 0.3, 0.02) and near(rider.y, 0.65, 0.001) and rider.on == ferry and near(rider.vx, 1.2) and near(ferry.vx, 1.2) and near(ferry.vy, 0.6), "{rider.x}, {rider.y}")
play(w3, 1)
assert(ferry.vx == 0 and near(rider.vx, 0) and rider.resting and rider.grounded, "it stops with it, and then rests on it")
ferry.x += 0.02
w3.step()
assert(not rider.resting, "and goes on when it does")
## In the air it keeps the speed it was given.
ferry.x += 0.02
rider.vy = 5
w3.step()
var given = rider.vx
ferry.x += 1
play(w3, 0.2)
assert(near(given, 2.4, 0.01) and rider.vx == given and rider.on == nil)
## Stopped by hand in the air, nothing is left of what carried it.
rider.x = 50
rider.y = 1
rider.vx = 0
rider.vy = 0
w3.addBox({x: 50, y: -0.5, w: 9, d: 9})
play(w3, 1)
assert(near(rider.x, 50, 0.000001), "{rider.x}")
## Nor is anything after a wall met in the air, or an axis stopped by hand: on the ground again, it does not go backwards.
func leap(during)
    var w = physics.World()
    var boat = w.addBox({y: -0.5, w: 4, d: 4, kind: "moved"})
    w.addBox({x: 22, y: -0.5, w: 38, d: 9})
    var b = w.addSphere({y: 0.5})
    for i = 1, 60 do
        boat.x += 0.02
        w.step()
    end
    b.vy = 8
    w.step()
    during(w, b)
    play(w, 2.5)
    assert(b.grounded)
    return b
end
var leapt = leap(func(w, b) w.addBox({x: 6, y: 5, h: 10, d: 9}) end)
assert(leapt.x == 5 and leapt.vx == 0, "{leapt.x} {leapt.vx}")
leapt = leap(func(w, b) b.vx = 0 end)
assert(leapt.vx == 0, "{leapt.vx}")
## Held by a wall while its floor goes on, it is hit by it once, a jump on the spot included.
var w15 = physics.World({timeStep: 1 / 128})     ## and a speed of 2: the numbers are exact
var belt = w15.addBox({y: -0.5, w: 40, d: 4, kind: "moved"})
var spot = w15.addSphere({y: 0.5})
var wall = w15.addBox({x: 2, y: 5, h: 10, d: 4})
var knocks = 0
for i = 1, 360 do
    if i == 200 then
        assert(spot.vx == 0 and spot.x == 1)
        spot.vy = 3
    end
    belt.x += 1 / 64
    w15.step()
    for c in spot.contacts() do
        if c.other == wall and c.speed > 1 then
            knocks += 1
        end
    end
end
assert(spot.x == 1 and spot.grounded and knocks == 1, "{spot.x} {knocks}")
## Asked at once for several steps, it goes evenly. Of two that hold it, the highest carries it; and the slowest move is one.
var quay = physics.World()
var raft = quay.addBox({x: 2, y: -0.5, w: 4, d: 4, kind: "moved"})
quay.addBox({x: -2, y: -0.5, w: 4, d: 4})
var between = quay.addSphere({y: 0.5})
quay.step()
assert(between.on <> raft)
raft.y += 0.01
quay.step()
assert(between.on == raft)
raft.y -= 0.01
between.x = 2
play(quay, 1)
raft.x += 3
quay.update(0.25)
assert(near(raft.vx, 12) and near(between.vx, 12) and near(between.x, 5, 0.15), "{between.vx}")
quay.step()
between.vx = 0
var from = between.x
for i = 1, 240 do
    raft.x += 0.0001
    quay.step()
    assert(not between.resting)
end
assert(near(between.x - from, 0.024, 0.0002), "{between.x - from}")
var w4, b4 = worldWith()
var piston = w4.addBox({x: -2, y: 0.5, kind: "moved"})
for i = 1, 120 do
    piston.x += 0.03
    w4.step()
end
assert(near(piston.x, 1.6) and b4.x >= 2.599 and b4.vx >= 3.599, "pushed: {b4.x}")
## An arm that turns hits as fast as it goes where it hits.
var w5 = physics.World({gravity: 0})
var arm = w5.addBox({w: 10, h: 0.2, d: 0.2, kind: "moved"})
var far = w5.addSphere({x: 4, z: -1})
while far.hit == 0 do
    arm.ry += 1
    w5.step()
end
assert(near(far.hit, math.rad(120) * 4, 0.4), "{far.hit}")

## A turntable keeps what it carries at the same distance, and an angle that goes from 359 to 0 did not go round.
var w16 = physics.World()
var table = w16.addBox({y: -0.5, w: 9, d: 9, kind: "moved"})
var horse = w16.addSphere({x: 2, y: 0.5})
for i = 1, 1800 do
    table.ry = (table.ry + 0.5) % 360
    if i % 7 == 0 then
        table.ry = (table.ry + 1) % 360
        w16.update(1 / 40)
    else
        w16.step()
    end
    assert(near(math.hypot(horse.vx, horse.vz), math.rad(60) * 2, 0.05), "{i}: {horse.vx} {horse.vz}")
end
assert(near(math.hypot(horse.x, horse.z), 2, 0.05), "{horse.x} {horse.z}")
## A sphere that is moved has no angle: a field of that name is the program's.
var w17 = physics.World()
var stone2 = w17.addSphere({kind: "moved", y: -0.5})
var atop = w17.addSphere({y: 0.5})
stone2.rx = 10
stone2.y += 0.01
w17.step()
assert(atop.on == stone2 and near(stone2.vy, 1.2))
stone2.remove()
w17.step()
assert(atop.on == nil)

## Two spheres share the speed by their masses, and give back what they bounce.
func meetWith(mass, bounce)
    var w = physics.World({gravity: 0})
    var a = w.addSphere({vx: 2, bounce: bounce})
    var b = w.addSphere({x: 2, mass: mass})
    play(w, 2)
    assert(#a.contacts() == 0 and near(a.vx + b.vx * mass, 2), "nothing is lost")
    return a.vx, b.vx
end
var va, vb = meetWith(1, 1)
assert(near(va, 0) and near(vb, 2), "the one stops, the other goes")
va, vb = meetWith(1, 0)
assert(near(va, 1) and near(vb, 1))
va, vb = meetWith(3, 1)
assert(near(va, -1) and near(vb, 1))
var w6, lower = worldWith()
var upper = w6.addSphere({y: 1.5})
w6.step()
assert(upper.grounded and upper.on == nil and lower.contacts().map(func(c) return c.other end).has(upper), "one on the other")

## A zone tells what is in it and lets it through. A sphere can be fixed too.
var w7, b7 = worldWith(nil, {vx: 2})
var gate = w7.addBox({x: 2, y: 0.5, w: 0.1, zone: true})
var post = w7.addSphere({x: 5, y: 0.5, kind: "fixed"})
gate.name = "gate"
var seen = []
for i = 1, 240 do
    w7.step()
    for c in b7.contacts() do
        if c.other.name <> nil then
            seen.push(b7.x)
        end
    end
end
assert(near(seen[1], 1.45, 0.02) and near(seen.last(), 2.55, 0.02) and near(b7.x, 4, 0.001), "{seen}")

## What rests wakes when it is pushed by hand, met, or when what held it goes; what it touches is still told.
var w8 = physics.World()
var trap = w8.addBox({y: -0.5, w: 20, d: 3})
var asleep = w8.addSphere({y: 0.5})
play(w8, 1)
assert(asleep.resting and asleep.contacts()[1].other == trap and trap.vx == 0)
asleep.vx = 1
w8.step()
assert(not asleep.resting and asleep.x > 0)
asleep.vx = 0
play(w8, 1)
var bowl = w8.addSphere({x: -4, y: 0.5, vx: 3})
play(w8, 0.9)
assert(asleep.resting, "what comes does not wake it before it is there")
play(w8, 0.5)
assert(asleep.vx > 1 and asleep.x > 0.2 and not asleep.resting, "met")
asleep.vx = 0
asleep.x = 0
bowl.remove()
play(w8, 1)
assert(asleep.resting)
trap.remove()
assert(#asleep.contacts() == 0)
play(w8, 0.5)
assert(not asleep.resting and asleep.y < 0 and #asleep.contacts() == 0, "the floor is gone")
assert(refused(func() trap.remove() end, "not in a world any more"))
var again = w8.addBox({y: -5.5, w: 3, d: 3})
play(w8, 2)
assert(near(asleep.y, -4.5) and asleep.on == again)

## What holds it may go faster than it falls, or all at once.
for down in [0.001, 0.02, 50] do
    var w = physics.World()
    var lift = w.addBox({y: -0.5, w: 4, d: 4, kind: "moved"})
    var b = w.addSphere({y: 0.5})
    play(w, 1)
    assert(b.resting)
    lift.y -= down
    w.step()
    assert(not b.resting, "left by a lift that goes down by {down}")
    play(w, 1)
    assert(if down < 1 then near(b.y - lift.y, 1) and b.on == lift else b.y < -4 and b.on == nil)
end
## Between two slopes, each one sends back what the other one did: it rests all the same, and says no speed.
var vee = physics.World()
vee.addBox({x: -5, y: 0, w: 10, h: 10, d: 3, slopeX: -0.5})
vee.addBox({x: 5, y: 0, w: 10, h: 10, d: 3, slopeX: 0.5})
var marble = vee.addSphere({y: 3, radius: 0.28})
play(vee, 20)
assert(marble.resting and marble.vx == 0 and marble.vy == 0, "{marble.vx} {marble.vy}")
## A ball that leans on another one falls when it goes, and only then.
func leaning(kind)
    var w = physics.World()
    w.addBox({w: 50, h: 30, d: 3, slopeX: 0.2})
    var top = 15 + 0.5 * math.sqrt(1.04)
    var post = w.addSphere({x: -3, y: top - 0.6, kind: kind, friction: 1})
    var b = w.addSphere({x: -1, y: top - 0.2})
    play(w, 8)
    assert(b.resting and b.x > -2.3)
    var held = b.x
    play(w, 1)
    assert(b.resting and b.x == held)
    post.x = -20
    post.y = top - 4
    play(w, 1)
    return b.x - held
end
assert(leaning("free") < -0.5 and leaning("moved") < -0.5)
## One that rests holds what comes on it slowly, and is not pushed into the floor.
for first in [2, 6] do
    var w = physics.World()
    w.addBox({y: -0.5, w: 20, d: 20})
    var one, two = w.addSphere({y: first, radius: 2}), w.addSphere({y: 8 - first, radius: 2})
    play(w, 4)
    assert(near(one.y, first, 0.01) and near(two.y, 8 - first, 0.01), "{one.y} {two.y}")
end
var w18, low = worldWith()
w18.addSphere({y: 1.5})
play(w18, 2)
for i = 1, 200 do
    w18.step()
    assert(low.resting, "what weighs on it does not wake it")
end
## Put elsewhere, it no longer touches what it did, nor the zone that went away.
var w12, moved = worldWith()
var pad = w12.addBox({y: 0.5, kind: "moved", zone: true})
play(w12, 1)
assert(moved.resting and #moved.contacts() == 2)
pad.x = 50
w12.step()
assert(moved.contacts().map(func(c) return c.other end).has(pad) == false and #moved.contacts() == 1)
play(w12, 1)
## A zone that comes and goes is told, and lets it rest.
pad.x = 0.6
w12.step()
assert(moved.resting and #moved.contacts() == 2 and moved.contacts()[2].speed > 1000)
w12.step()
assert(moved.resting and #moved.contacts() == 2 and moved.contacts()[2].speed == 0)
pad.x = 50
w12.step()
assert(moved.resting and #moved.contacts() == 1)
moved.y = 50
w12.step()
assert(#moved.contacts() == 0)

## What it no longer touched when it fell asleep is not kept.
for early = 0, 29 do
    var w, b = worldWith()
    var gone = w.addBox({y: 0.5, kind: "moved", zone: true})
    for i = 1, 30 + early do
        w.step()
    end
    gone.x = 3
    w.update(0.25)
    w.update(0.25)
    assert(b.resting and #b.contacts() == 1, "{early}")
end
## Nor does a ball that rolled away meanwhile wake it.
for early = 0, 29 do
    var w, b = worldWith()
    var passer = w.addSphere({x: 2, y: 0.5})
    for i = 1, 30 + early do
        w.step()
    end
    passer.x = b.x + 0.9992
    passer.vx = 0.06
    w.update(0.25)
    var slept = b.resting
    w.update(0.25)
    assert(b.resting or not slept, "{early}")
end

## Over several steps, the hardest hit is the one that is told.
var w10, b10 = worldWith(nil, {vx: 30, y: 0.52})
w10.addBox({x: 2, y: 1, h: 2, d: 9})
w10.update(0.25)
assert(near(b10.hit, 30) and b10.contacts().map(func(c) return c.speed end).len() == 2, "{b10.hit}")

## Nor is it told again by an update that is too short for a step.
var w13, b13 = worldWith({bounce: 0}, {y: 1})
var heard = 0
for i = 1, 200 do
    w13.update(1 / 240, func() end)
    if b13.hit > 1 then
        heard += 1
    end
end
assert(heard == 1, "{heard}")

## The time that does not make a step waits for the next one: the same time in other pieces is the same run.
func runIn(pieces)
    var w, b = worldWith({bounce: 0.8}, {y: 3, vx: 1})
    for i = 1, pieces do
        w.update(2 / pieces)
    end
    return b
end
var fine, coarse = runIn(480), runIn(20)
assert(fine.x == coarse.x and fine.y == coarse.y and fine.hit == 0, "{fine.x} {coarse.x}")
var w9 = physics.World({timeStep: 0.1})
var steps = 0
w9.update(0.05, func() steps += 1 end)
assert(steps == 0)
w9.update(0.05, func() steps += 1 end)
assert(steps == 1)
w9.update(1000, func() steps += 1 end)
assert(steps == 3, "a program that was held up does not catch up: {steps}")
w9.update(0)
## Another world made in the middle of a step is none of its business.
w9.update(0.1, func()
    for i = 1, 20 do
        physics.World()
    end
end)

## Many worlds dropped leave room, and the one that is kept stays.
var kept, keptBall = worldWith()
for i = 1, 1000 do
    physics.World().addSphere()
end
kept.step()
assert(keptBall.grounded)
var orphan = physics.World().addSphere()
physics.World()
assert(refused(func() orphan.remove() end, "not in a world any more"))

## The same as looking at every box, whatever the number of them.
math.seed(7)
var many = physics.World({gravity: 0})
var boxes = []
for i = 1, 300 do
    boxes.push(many.addBox({x: math.rand(-20, 20), y: math.rand(-20, 20), z: math.rand(-20, 20), w: math.rand(0.2, 5), h: math.rand(0.2, 5), zone: true}))
end
var probe = many.addSphere({radius: 0.7})
for i = 1, 200 do
    probe.x = math.rand(-20, 20)
    probe.y = math.rand(-20, 20)
    probe.z = math.rand(-20, 20)
    many.step()
    var touched = boxes.filter(func(b)
        var dx = probe.x - math.clamp(probe.x, b.x - b.w / 2, b.x + b.w / 2)
        var dy = probe.y - math.clamp(probe.y, b.y - b.h / 2, b.y + b.h / 2)
        var dz = probe.z - math.clamp(probe.z, b.z - b.d / 2, b.z + b.d / 2)
        return dx * dx + dy * dy + dz * dz < 0.49
    end)
    assert(#probe.contacts() == #touched, "{#probe.contacts()} found of {#touched}")
end

## A place that is not a number is that of one ball: the others still meet.
var w14 = physics.World({gravity: 0})
var left, lost, right = w14.addSphere({x: 0, vx: 1}), w14.addSphere({x: 50}), w14.addSphere({x: 3})
lost.x = math.sqrt(-1)
play(w14, 3)
assert(near(left.vx, 0.5) and near(right.vx, 0.5), "{left.vx} {right.vx}")

## What is refused.
var w = physics.World()
assert(refused(func() physics.World({gravity: [math.INF, 0, 0]}) end, "gravity must be a number (downwards) or an array of three"))
assert(refused(func() physics.World({timeStep: 0.00001}) end, "timeStep must be at least 0.0001"))
assert(refused(func() w.addSphere({kind: "fixed", vx: 1}) end, "vx, vy, vz are for a free body"))
assert(refused(func() w.addSphere({kind: "moved", vz: 1}) end, "vx, vy, vz are for a free body"))
assert(refused(func() physics.World({gravite: 1}) end, "unknown option 'gravite' (expected gravity, bounceOver, timeStep)"))
assert(refused(func() physics.World(3) end, "World: expected a map of options, got int"))
assert(refused(func() physics.World({gravity: "down"}) end, "gravity must be a number"))
assert(refused(func() physics.World({gravity: [1, 2]}) end, "gravity must be a number (downwards) or an array of three"))
assert(refused(func() physics.World({timeStep: 0}) end, "timeStep must be more than 0"))
assert(refused(func() physics.World({timeStep: 1}) end, "timeStep must be at most 0.1"))
assert(refused(func() w.addSphere({radius: 0}) end, "World.addSphere: radius must be more than 0"))
assert(refused(func() w.addSphere({x: "a"}) end, "x must be a number"))
assert(refused(func() w.addSphere({x: math.sqrt(-1)}) end, "x must be a number"))
assert(refused(func() w.addSphere({bounce: 2}) end, "bounce must be from 0 to 1"))
assert(refused(func() w.addSphere({drag: -1}) end, "drag must be 0 or more"))
assert(refused(func() w.addSphere({zone: true}) end, "zone is for a body that is fixed or moved"))
assert(refused(func() w.addSphere({kind: "loose"}) end, "kind must be "))
assert(refused(func() w.addBox({kind: "free"}) end, "for a box: it is"))
assert(refused(func() w.addBox({slopeX: 3}) end, "h must be enough for the slope"))
assert(refused(func() w.update(-1) end, "the time must be 0 or more"))
assert(refused(func() w.update(1, 3) end, "expected a function, got int"))
assert(refused(func() w.addBox().contacts() end, "only a free body has contacts"))
var broken = w.addSphere()
broken.vx = nil
assert(refused(func() w.step() end, "World.step: the vx of a body must be a number, got nil"))
var loose = w.step
assert(refused(func() loose() end, "expected a World"))
broken.vx = math.sqrt(-1)
w.step()
broken.vx = math.INF
w.step()

print("physics ok")
