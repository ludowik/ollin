## What the marble looks like: the course, the ball and the sky, then the screens over them. It only reads the state.

import "screens.ol"
import "../lib/draw.ol"

const LEAN_ANGLE = 11           ## degrees, for the full tilt
const BACK = [0, 6.6, 6.2]      ## from the ball to the camera
const AHEAD = 2.0               ## how far before the ball the camera looks
const FOV = 46
const FOV_ACROSS = 44           ## the least that is seen across, which an upright phone would not have
const FOV_MOST = 74
const RESET = 3.0               ## a jump of the ball longer than this in a frame is a new start: the camera goes there at once

const DISC = 0.05               ## how thick the disc of a spring is

global LOOKS = [
    {top: [0.30, 0.56, 0.84, 1], bottom: [0.80, 0.91, 0.98, 1], tiles: [Color(0.98, 0.90, 0.72), Color(0.86, 0.74, 0.54)], wall: Color(0.20, 0.46, 0.60), cloud: Color(0.90, 0.95, 1)},
    {top: [0.22, 0.16, 0.42, 1], bottom: [0.96, 0.62, 0.48, 1], tiles: [Color(0.98, 0.90, 0.82), Color(0.78, 0.66, 0.72)], wall: Color(0.52, 0.28, 0.50), cloud: Color(0.92, 0.62, 0.62)},
    {top: [0.02, 0.04, 0.13, 1], bottom: [0.16, 0.30, 0.50, 1], tiles: [Color(0.72, 0.80, 0.94), Color(0.54, 0.62, 0.80)], wall: Color(0.30, 0.34, 0.62), cloud: Color(0.22, 0.30, 0.50)}
]
global PIECES = {goal: Color(0.42, 0.78, 0.40), check: Color(0.42, 0.66, 0.92), spring: Color(0.98, 0.62, 0.22), crumble: Color(0.66, 0.47, 0.34), mover: Color(0.93, 0.80, 0.36), piston: Color(0.86, 0.30, 0.30)}
global GOLD = Color(1.0, 0.80, 0.22)
global RING_OFF = Color(0.20, 0.42, 0.78)
global RING_ON = Color(0.45, 1.0, 0.85)
global SHADOW = Color(0, 0, 0, 0.38)
global WHITE = Color(1, 1, 1)
global MUTED = Color(0.80, 0.84, 0.90)
global STAR_OFF = Color(0.36, 0.41, 0.50)
global PANEL = Color(0.05, 0.08, 0.14, 0.88)
global KEYS = {
    ink: Color(1, 1, 1), primary: Color(0.13, 0.42, 0.72), fill: Color(0.15, 0.21, 0.32), edge: Color(0.50, 0.60, 0.76),
    off: Color(0.10, 0.13, 0.19), textOff: Color(0.62, 0.67, 0.75), edgeOff: Color(0.25, 0.30, 0.40)
}

global cam = nil
global eye = {x: 0.0, y: 0.0, z: 0.0}   ## what the camera follows: the ball, a little late
global scene = {number: 0, chunk: nil}
global ballSkin = nil
global ballTurn = nil
global clouds = []

func buildScene()
    cam = gfx.camera(0, 10, 10, 0, 0, 0, FOV)
    gfx.ambient(0.44)
    gfx.light("dir", -0.35, -1, -0.45, Color(0.60, 0.59, 0.56))
    gfx.specular(0.12)
    ballTurn = gfx.quat()
    ballSkin = image.create(32, 16)
    var skin = []
    for y = 1, 16 do
        for x = 0, 31 do
            skin.push(if (x // 8 + (y - 1) // 8) % 2 == 0 then Color(0.90, 0.20, 0.22) else WHITE)
        end
    end
    image.setPixels(ballSkin, skin)
    var rng = Random(7)
    for i = 1, 26 do
        clouds.push({x: rng.rand(-24, 34), y: rng.rand(-18, -10), z: rng.rand(-22, 26), r: rng.rand(1.6, 3.6)})
    end
end

func lookOf(number)
    return LOOKS[(number - 1) % #LOOKS + 1]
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

## Not baked: a chunk keeps a cube where it is, without the turn it is drawn with.
func drawRamps(look)
    for cell in run.course.list do
        if cell.kind == "ramp" then
            gfx.push()
            gfx.translate(cell.x + 0.5, middleOf(cell), cell.z + 0.5)
            gfx.rotateZ(math.deg(math.atan(cell.sx)))
            gfx.rotateX(-math.deg(math.atan(cell.sz)))
            gfx.fill(tileColour(look, cell))
            gfx.cube(0, -SLAB / 2, 0, math.sqrt(1 + cell.sx * cell.sx), SLAB, math.sqrt(1 + cell.sz * cell.sz))
            gfx.pop()
        end
    end
end

func tileColour(look, cell)
    return if cell.kind == "wall" then look.wall else PIECES[cell.kind] or look.tiles[(cell.row + cell.col) % 2 + 1]
end

## What does not move is baked once for a level. Outside begin3d.
func bakeCourse()
    if scene.number == run.number then
        return
    end
    if scene.chunk <> nil then
        gfx.freeChunk(scene.chunk)
    end
    scene.number = run.number
    var look = lookOf(run.number)
    gfx.beginChunk()
    gfx.noStroke()
    for cell in run.course.list do
        if cell.kind <> "crumble" and cell.kind <> "ramp" then
            var bottom = bottomOf(run.course, cell)
            gfx.fill(tileColour(look, cell))
            gfx.cube(cell.x + 0.5, (cell.h + bottom) / 2, cell.z + 0.5, 1, cell.h - bottom, 1)
        end
    end
    scene.chunk = gfx.endChunk()
end

func rollBall(dt)
    var ball = run.ball
    var speed = ball.speed()
    if speed > 0.01 then
        ballTurn = gfx.quatAxis(ball.vz / speed, 0, -ball.vx / speed, math.deg(speed * dt / RADIUS)).mul(ballTurn).normalize()
    end
end

func updateScene(dt)
    var ball = run.ball
    if state == "play" then
        rollBall(dt)
    end
    var y = math.max(ball.y, run.course.low - 1)
    if math.abs(ball.x - eye.x) + math.abs(ball.z - eye.z) > RESET then
        eye.x = ball.x
        eye.y = y
        eye.z = ball.z
    end
    eye.x = math.approach(eye.x, ball.x, 9, dt)
    eye.y = math.approach(eye.y, y, 5, dt)
    eye.z = math.approach(eye.z, ball.z, 9, dt)
end

## The world leans under the ball: it is the camera that turns the other way, which is the same picture.
func aimPlay()
    var turn = gfx.quatAxis(1, 0, 0, lean.z * LEAN_ANGLE).mul(gfx.quatAxis(0, 0, 1, -lean.x * LEAN_ANGLE)).inverse()
    var from = turn.rotateVec(BACK[1], BACK[2], BACK[3])
    var to = turn.rotateVec(0, 0, -AHEAD)
    var up = turn.rotateVec(0, 1, 0)
    cam.setPos(eye.x + from[1], eye.y + from[2], eye.z + from[3])
    cam.lookAt(eye.x + to[1], eye.y + to[2], eye.z + to[3])
    cam.ux = up[1]
    cam.uy = up[2]
    cam.uz = up[3]
    cam.fovy = math.clamp(math.deg(2 * math.atan(math.tan(math.rad(FOV_ACROSS) / 2) * H / W)), FOV, FOV_MOST)
end

## Behind the title, the level goes round.
func aimTitle()
    var course = run.course
    var far = gfx.fitDistance(math.hypot(course.rows, course.cols) / 2, FOV)
    var angle = elapsedTime * 0.2
    cam.setPos(course.cols / 2 + math.sin(angle) * far * 0.8, far * 0.6, course.rows / 2 + math.cos(angle) * far * 0.8)
    cam.lookAt(course.cols / 2, 0, course.rows / 2)
    cam.ux = 0
    cam.uy = 1
    cam.uz = 0
    cam.fovy = FOV
end

func drawClouds(look)
    gfx.segments(14)
    gfx.fill(look.cloud)
    for i, c in clouds do
        gfx.push()
        gfx.translate(c.x + math.sin(elapsedTime * 0.05 + i) * 2, c.y + run.course.low, c.z)
        gfx.scale(1.5, 0.55, 1)
        gfx.sphere(0, 0, 0, c.r)
        gfx.sphere(c.r * 0.8, -0.2, 0.4, c.r * 0.7)
        gfx.sphere(-c.r * 0.8, -0.1, -0.3, c.r * 0.65)
        gfx.pop()
    end
end

## The tiles that crumble shake once they are touched, then fall.
func drawCrumbles()
    gfx.fill(PIECES.crumble)
    for cell in run.course.list do
        if cell.kind == "crumble" then
            var since = if cell.since <> nil then run.clock - cell.since else 0
            var fallen = math.max(since - CRUMBLE, 0)
            if fallen < 1.2 then
                var shake = if since > 0 and fallen == 0 then math.sin(since * 70) * 0.03 else 0
                gfx.cube(cell.x + 0.5 + shake, cell.h - SLAB / 2 - 8 * fallen * fallen, cell.z + 0.5, 0.94, SLAB, 0.94)
            end
        end
    end
end

func drawMovers()
    for m in run.course.movers do
        gfx.fill(if m.thick > SLAB then PIECES.piston else PIECES.mover)
        gfx.cube(m.x, m.y - m.thick / 2, m.z, m.w, m.thick, m.d)
    end
end

func drawRings()
    gfx.segments(28)
    for cell in run.course.list do
        var x = cell.x + 0.5
        var z = cell.z + 0.5
        if cell.kind == "goal" then
            gfx.push()
            gfx.translate(x, cell.h + 0.75, z)
            gfx.rotateY(elapsedTime * 80)
            gfx.fill(GOLD)
            gfx.torus(0, 0, 0, 0.55, 0.09)
            gfx.pop()
        elseif cell.kind == "check" then
            gfx.push()
            gfx.translate(x, cell.h + 0.03, z)
            gfx.rotateX(90)
            gfx.fill(if cell == run.spawn then RING_ON else RING_OFF)
            gfx.torus(0, 0, 0, 0.38, 0.05)
            gfx.pop()
        elseif cell.kind == "spring" then
            gfx.fill(WHITE)
            gfx.cylinder(x, cell.h, z, 0.3, DISC)
        end
    end
end

func drawBall()
    var ball = run.ball
    gfx.segments(32)
    gfx.push()
    gfx.translate(ball.x, ball.y, ball.z)
    gfx.rotateQuat(ballTurn)
    gfx.texture(ballSkin)
    gfx.fill(WHITE)
    gfx.sphere(0, 0, 0, RADIUS)
    gfx.noTexture()
    gfx.pop()
end

## The top of what is under the ball, tile or mover, and its slopes; nil over the void.
func groundUnder(ball)
    var cell = cellUnder(run.course, ball.x, ball.z)
    if cell and not cell.gone then
        return topAt(cell, ball.x, ball.z) + (if cell.kind == "spring" then DISC else 0), cell.sx, cell.sz
    end
    for m in run.course.movers do
        if math.abs(ball.x - m.x) < m.w / 2 and math.abs(ball.z - m.z) < m.d / 2 and ball.y > m.y then
            return m.y, 0, 0
        end
    end
    return nil, 0, 0
end

## Where the ball is over, which is what a jump is aimed with. Drawn last, being transparent.
func drawShadow()
    var ball = run.ball
    var top, sx, sz = groundUnder(ball)
    if top == nil or ball.y < top then
        return
    end
    gfx.push()
    gfx.translate(ball.x, top + 0.012, ball.z)
    gfx.rotateZ(math.deg(math.atan(sx)))
    gfx.rotateX(-math.deg(math.atan(sz)))
    gfx.fill(SHADOW)
    gfx.cylinder(0, 0, 0, RADIUS * 0.95, 0.004)
    gfx.pop()
end

func drawWorld()
    var look = lookOf(run.number)
    bakeCourse()
    gfx.clear(Color(look.bottom[1], look.bottom[2], look.bottom[3]))
    gfx.noStroke()
    drawGradient(look.top, look.bottom)
    if state == "title" then
        aimTitle()
    else
        aimPlay()
    end
    gfx.begin3d(cam)
    drawClouds(look)
    gfx.fill(WHITE)
    gfx.drawChunk(scene.chunk)
    drawRamps(look)
    drawCrumbles()
    drawMovers()
    drawRings()
    drawBall()
    drawShadow()
    gfx.end3d()
end

func drawPanel(r)
    gfx.noStroke()
    gfx.fill(PANEL)
    gfx.rect(r.x, r.y, r.w, r.h, 16)
end

func drawStar(x, y, r, lit)
    var points = []
    for i = 0, 9 do
        var far = if i % 2 == 0 then r else r * 0.45
        points.push(x + math.sin(i * math.PI / 5) * far)
        points.push(y - math.cos(i * math.PI / 5) * far)
    end
    gfx.noStroke()
    gfx.fill(if lit then GOLD else STAR_OFF)
    gfx.polygon(points)
end

func drawStars(x, y, r, gap, count)
    for i = 1, 3 do
        drawStar(x + (i - 2) * gap, y, r, i <= count)
    end
end

func drawLevelKey(r, number)
    var open = isOpen(number)
    drawKey(KEYS, r, "", open, number == progress.level)
    label(number, r.x + r.w / 2, r.y + 20, 20, if open then KEYS.ink else KEYS.textOff, "center")
    drawStars(r.x + r.w / 2, r.y + 41, 7, 17, starsOf(number))
end

## What is said of the level that is chosen, after what keeps the phone from being tilted.
func bestText()
    var number = progress.level
    var sensor = if progress.tilt then motion.state() else "on"
    if sensor == "unsupported" then
        return tr("noSensor")
    elseif sensor == "denied" then
        return tr("denied")
    elseif not isOpen(number) then
        return tr("locked")
    end
    var best = progress.best[number]
    return if best > 0 then tr("best")(timeText(best)) else tr("noBest")
end

func nameOfLevel(number)
    return tr("level")(number, LEVELS[number].name[i18n.lang])
end

func drawTitle()
    var lay = titleLay()
    var mid = field.w / 2
    var number = progress.level
    drawPanel(lay.panel)
    label(tr("title"), lay.panel.x + 12, lay.titleY, 28, WHITE, "left")
    label(tr("total")(allStars(), 3 * #LEVELS), lay.panel.x + lay.panel.w - 12, lay.titleY + 3, 15, MUTED, "right")
    for i, r in lay.levels do
        drawLevelKey(r, i)
    end
    label(nameOfLevel(number), mid, lay.nameY, 19, WHITE, "center")
    label(tr("goals")(LEVELS[number].gold, LEVELS[number].silver), mid, lay.goalsY, 14, MUTED, "center")
    label(bestText(), mid, lay.bestY, 14, MUTED, "center")
    drawKey(KEYS, lay.controls[1], tr("finger"), true, not progress.tilt)
    drawKey(KEYS, lay.controls[2], tr("phone"), true, progress.tilt)
    for i, r in lay.languages do
        drawKey(KEYS, r, i18n.languages[i].upper(), true, i18n.languages[i] == i18n.lang)
    end
    drawKey(KEYS, lay.help, tr("howTo"), true, false)
    drawKey(KEYS, lay.play, tr("play"), isOpen(number), true)
end

func drawHud()
    var r = pauseButton()
    gfx.noStroke()
    gfx.fill(PANEL)
    gfx.rect(r.x, r.y, 196, r.h, 12)       ## the clock is beside the button, clear of the way ahead
    gfx.fill(WHITE)
    gfx.rect(r.x + 14, r.y + 13, 5, 18)
    gfx.rect(r.x + 25, r.y + 13, 5, 18)
    gfx.font("mono")
    label(timeText(run.time), 74, 24, 22, WHITE, "left")
    gfx.font("sans")
    label(nameOfLevel(run.number), 74, 43, 12, MUTED, "left")
end

func drawPanelScreen()
    var lay = panelLay()
    var mid = field.w / 2
    drawPanel(lay.panel)
    if state == "pause" then
        label(tr("paused"), mid, lay.headY, 26, WHITE, "center")
    else
        label(if isRecord then tr("record") else tr("won"), mid, lay.headY, 26, if isRecord then GOLD else WHITE, "center")
        drawStars(mid, lay.starsY, 17, 44, starsFor(run.level, run.time))
        label(tr("time")(timeText(run.time)) + "    " + tr("best")(timeText(progress.best[run.number])), mid, lay.timeY, 14, MUTED, "center")
    end
    for i, action in panelActions() do
        drawKey(KEYS, lay.buttons[i], tr(action[1]), true, i == 1)
    end
end

func drawGame()
    drawWorld()
    if state == "play" and pad.active then
        pad.draw()
    end
    gfx.push()
    gfx.translate(field.x, field.y)
    gfx.scale(field.scale)
    if helpOpen then
        drawPanel(rectOf(-field.x, -field.y, W / field.scale + field.x, H / field.scale + field.y))
        var width = math.min(field.w - 40, 560)
        drawHelpPage(helpPageLayout((field.w - width) / 2, width, field.h), WHITE, MUTED)
    elseif state == "title" then
        drawTitle()
    else
        drawHud()
        if state <> "play" then
            drawPanelScreen()
        end
    end
    gfx.pop()
end
