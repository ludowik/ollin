## What backgammon looks like: a case of light ash wood opened on a field of cork, its points cut as rows of strokes that taper to the middle,
## the hinge across it, the checkers, the trays, the dice, and what says whose move it is and how a game ended. It only reads the state.

import "state.ol"
import "../lib/gamekit.ol"

const BG        = Color(0.11, 0.085, 0.075)
const ASH       = Color(0.87, 0.77, 0.6)
const ASH_EDGE  = Color(0.6, 0.48, 0.32)
const GRAIN     = Color(0.7, 0.58, 0.4, 0.35)
const CORK      = Color(0.78, 0.6, 0.38)
const SPECK_A   = Color(0.58, 0.42, 0.24, 0.55)
const SPECK_B   = Color(0.9, 0.74, 0.5, 0.5)
const POINT_A   = Color(0.31, 0.2, 0.13)
const POINT_B   = Color(0.2, 0.23, 0.2)
const HINGE     = Color(0.42, 0.3, 0.18)
const HINGE_LO  = Color(0.3, 0.21, 0.12)
const PIN       = Color(0.8, 0.7, 0.45)
const TRAY      = Color(0.27, 0.19, 0.12)
const WHITE_CH  = Color(0.96, 0.93, 0.85)
const WHITE_RING = Color(0.74, 0.68, 0.55)
const BLACK_CH  = Color(0.17, 0.15, 0.14)
const BLACK_RING = Color(0.45, 0.4, 0.36)
const TEXT      = Color(0.97, 0.94, 0.87)
const DIM       = Color(0.74, 0.67, 0.55)
const GOOD      = Color(0.56, 0.86, 0.46)
const SELECT    = Color(1.0, 0.84, 0.3)
const KEYS = {
    ink: TEXT, primary: Color(0.55, 0.35, 0.16), fill: Color(0.24, 0.18, 0.14), edge: Color(0.74, 0.62, 0.42),
    off: Color(0.15, 0.12, 0.1), textOff: Color(0.5, 0.45, 0.38), edgeOff: Color(0.3, 0.25, 0.2)
}

## The dashes in the grain of the cork: where (as a share of the field), how big, and which tone, drawn the same every time.
func makeSpecks()
    var r = Random(7)
    var list = []
    for i = 1, 150 do
        list.push({x: r.rand(), y: r.rand(), w: 1.5 + r.rand() * 3, h: 1 + r.rand() * 1.5, tone: r.rand() < 0.5})
    end
    return list
end

const SPECKS = makeSpecks()

## Where the pips of a die are, in units of a quarter of its side from the middle.
const PIPS = [
    [[0, 0]],
    [[-1, -1], [1, 1]],
    [[-1, -1], [0, 0], [1, 1]],
    [[-1, -1], [1, -1], [-1, 1], [1, 1]],
    [[-1, -1], [1, -1], [0, 0], [-1, 1], [1, 1]],
    [[-1, -1], [1, -1], [-1, 0], [1, 0], [-1, 1], [1, 1]]
]

func drawButton(r, text, enabled, primary)
    drawKey(KEYS, r, text, enabled, primary)
end

func withAlpha(c, alpha)
    return Color(c.r, c.g, c.b, c.a * alpha)
end

func checkerColours(p)
    if p == 1 then
        return WHITE_CH, WHITE_RING
    end
    return BLACK_CH, BLACK_RING
end

func drawChecker(x, y, r, p, alpha = 1.0)
    var body, ring = checkerColours(p)
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.28 * alpha))
    gfx.circle(x + 1.5, y + 2.5, r)
    gfx.fill(withAlpha(body, alpha))
    gfx.circle(x, y, r)
    gfx.noFill()
    gfx.stroke(withAlpha(ring, alpha))
    gfx.strokeSize(2)
    gfx.circle(x, y, r - 4.5)
    gfx.noStroke()
end

## The wood, the cork and the strokes of the grain.
func drawCase(lay)
    var b = lay.board
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.35))
    gfx.rect(b.x + 3, b.y + 5, b.w, b.h, 14)
    gfx.fill(ASH)
    gfx.rect(b.x, b.y, b.w, b.h, 14)
    gfx.stroke(GRAIN)
    gfx.strokeSize(1)
    for i = 1, 16 do
        var y = b.y + (i * 41) % b.h
        gfx.line(b.x + 6, y, b.x + b.w - 6, y + (i % 3) - 1)
    end
    gfx.noStroke()
    var f = lay.field
    gfx.fill(ASH_EDGE)
    gfx.rect(f.x - 3, f.y - 3, f.w + 6, f.h + 6, 8)
    gfx.fill(CORK)
    gfx.rect(f.x, f.y, f.w, f.h, 6)
    for s in SPECKS do
        if s.tone then
            gfx.fill(SPECK_A)
        else
            gfx.fill(SPECK_B)
        end
        gfx.rect(f.x + s.x * (f.w - s.w), f.y + s.y * (f.h - s.h), s.w, s.h)
    end
end

## A point: a row of strokes that grows shorter towards the middle, in one of two dark tones.
func drawPoint(lay, a)
    var r = pointRect(lay, a)
    if a % 2 == 0 then
        gfx.fill(POINT_A)
    else
        gfx.fill(POINT_B)
    end
    var strokes = 18
    var step = r.w / strokes
    for i = 0, strokes - 1 do
        var h = (r.h - 5) * (1 - 0.93 * i / strokes)
        var x = r.x + i * step
        if a >= 13 then
            x = r.x + r.w - (i + 1) * step
        end
        gfx.rect(x + 0.9, r.y + (r.h - h) / 2, step - 1.8, h, 1.5)
    end
end

func drawHinge(lay)
    var h = lay.hinge
    gfx.noStroke()
    gfx.fill(HINGE_LO)
    gfx.rect(h.x - 3, h.y + 3, h.w + 6, h.h - 2, 3)
    gfx.fill(HINGE)
    gfx.rect(h.x - 3, h.y, h.w + 6, h.h - 3, 3)
    gfx.fill(PIN)
    for i = 0, 3 do
        gfx.circle(h.x + h.w * (0.12 + i * 0.253), h.y + h.h - 5, 2)
    end
end

## How many checkers a point shows: the one that is flying to it is not there yet.
func shownCount(a)
    var n = math.abs(board.pts[a])
    if flight <> nil and flight.move.to == a then
        n -= 1
    end
    return n
end

func shownOff(p)
    var n = board.off[p]
    if flight <> nil and flight.move.to == OFF and flight.who == p then
        n -= 1
    end
    return n
end

func drawStack(lay, a)
    var n = shownCount(a)
    if n <= 0 then
        return
    end
    var p = board.pts[a] > 0 and 1 or 2
    for k = 0, n - 1 do
        var x, y = checkerSlot(lay, a, k, n)
        drawChecker(x, y, lay.radius, p)
    end
    if n >= 6 then
        var x, y = checkerSlot(lay, a, n - 1, n)
        label("{n}", x, y, 15, p == 1 and BLACK_CH or WHITE_CH, "center")
    end
end

func drawBarCheckers(lay)
    for p = 1, 2 do
        var n = board.bar[p]
        for k = 0, n - 1 do
            var x, y = barSlot(lay, p, k, n)
            drawChecker(x, y, lay.radius, p)
        end
    end
end

func drawTray(lay, p)
    var t = lay.trays[p]
    gfx.noStroke()
    gfx.fill(TRAY)
    gfx.rect(t.x, t.y, t.w, t.h, 8)
    var body, ring = checkerColours(p)
    for k = 0, shownOff(p) - 1 do
        var c = traySlot(lay, p, k)
        gfx.fill(ring)
        gfx.rect(c.x - 1, c.y - 1, c.w + 2, c.h + 2, 2)
        gfx.fill(body)
        gfx.rect(c.x, c.y, c.w, c.h, 2)
    end
end

## What the human can do next: the checkers that can move are ringed, the one that is chosen is lit, and where it can go is marked.
func drawHints(lay)
    if not humansTurn() or phase <> "move" then
        return
    end
    var pulse = 0.5 + 0.5 * math.sin(elapsedTime * 6)
    gfx.noStroke()
    if selected <> nil then
        for to in destinations() do
            if to == OFF then
                var t = lay.trays[who]
                gfx.noFill()
                gfx.stroke(Color(GOOD.r, GOOD.g, GOOD.b, 0.5 + 0.5 * pulse))
                gfx.strokeSize(3)
                gfx.rect(t.x, t.y, t.w, t.h, 8)
                gfx.noStroke()
            else
                var r = pointRect(lay, to)
                gfx.fill(Color(GOOD.r, GOOD.g, GOOD.b, 0.22 + 0.16 * pulse))
                gfx.rect(r.x, r.y, r.w, r.h, 4)
                var n = math.abs(board.pts[to])
                if to == BAR or board.pts[to] * SIGN[who] < 0 then
                    n = 0
                end
                var x, y = checkerSlot(lay, to, n, n + 1)
                gfx.noFill()
                gfx.stroke(Color(GOOD.r, GOOD.g, GOOD.b, 0.7 + 0.3 * pulse))
                gfx.strokeSize(2.5)
                gfx.circle(x, y, lay.radius - 2)
                gfx.noStroke()
            end
        end
    end
    var shown = {}
    for m in legal do
        if shown[m.from] == nil then
            shown[m.from] = true
            var x, y
            if m.from == BAR then
                x, y = barSlot(lay, who, board.bar[who] - 1, board.bar[who])
            else
                var n = shownCount(m.from)
                x, y = checkerSlot(lay, m.from, n - 1, n)
            end
            gfx.noFill()
            if m.from == selected then
                gfx.stroke(SELECT)
                gfx.strokeSize(4)
            else
                gfx.stroke(Color(SELECT.r, SELECT.g, SELECT.b, 0.25 + 0.4 * pulse))
                gfx.strokeSize(2.5)
            end
            gfx.circle(x, y, lay.radius + 2)
            gfx.noStroke()
        end
    end
end

## The checker that is in the air, from where it was to where it lands.
func drawFlight(lay)
    if flight == nil then
        return
    end
    var m = flight.move
    var p = flight.who
    var x0, y0
    if m.from == BAR then
        x0, y0 = barSlot(lay, p, board.bar[p], board.bar[p] + 1)
    else
        var n = math.abs(board.pts[m.from])
        x0, y0 = checkerSlot(lay, m.from, n, n + 1)
    end
    var x1, y1
    if m.to == OFF then
        var c = traySlot(lay, p, board.off[p] - 1)
        x1 = c.x + c.w / 2
        y1 = c.y + c.h / 2
    else
        var n = math.abs(board.pts[m.to])
        x1, y1 = checkerSlot(lay, m.to, n - 1, n)
    end
    var e = math.min(flight.t / flight.dur, 1.0)
    e = e * e * (3 - 2 * e)
    var lift = math.sin(e * math.PI) * 10
    drawChecker(x0 + (x1 - x0) * e, y0 + (y1 - y0) * e - lift, lay.radius + lift * 0.1, p)
end

func drawDie(x, y, size, value, p, alpha)
    var body, ring = checkerColours(p)
    var ink = p == 1 and BLACK_CH or WHITE_CH
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.3 * alpha))
    gfx.rect(x - size / 2 + 2, y - size / 2 + 3, size, size, size * 0.2)
    gfx.fill(withAlpha(body, alpha))
    gfx.rect(x - size / 2, y - size / 2, size, size, size * 0.2)
    gfx.noFill()
    gfx.stroke(withAlpha(ring, alpha))
    gfx.strokeSize(2)
    gfx.rect(x - size / 2 + 3, y - size / 2 + 3, size - 6, size - 6, size * 0.16)
    gfx.noStroke()
    if value > 0 then
        gfx.fill(withAlpha(ink, alpha))
        for pip in PIPS[value] do
            gfx.circle(x + pip[1] * size * 0.26, y + pip[2] * size * 0.26, size * 0.085)
        end
    end
end

## Which of the dice have been played, from the ones that are left.
func usedDice(count)
    var used = []
    for i = 1, count do
        if phase == "pass" then
            used.push(true)
        elseif count == 4 then
            used.push(i > #left)
        else
            used.push(not left.has(dice[i]))
        end
    end
    return used
end

func drawDice(lay)
    var r = lay.dice
    var cx = r.x + r.w / 2
    var cy = r.y + r.h / 2
    if dice == nil then
        for i = 1, 2 do
            drawDie(cx - 96 + (i - 1) * 56, cy, 44, 0, who, 0.3)
        end
        if canRoll() then
            var pulse = 0.65 + 0.35 * math.sin(elapsedTime * 5)
            label("Tap to throw", cx + 84, cy, 16, Color(TEXT.r, TEXT.g, TEXT.b, pulse), "center")
        end
        return
    end
    var count = dice[1] == dice[2] and 4 or 2
    var size = count == 4 and 46 or 54
    var gap = count == 4 and 56 or 76
    var used = usedDice(count)
    for i = 1, count do
        var x = cx + (i - (count + 1) / 2) * gap
        var y = cy
        var value = dice[count == 4 and 1 or i]
        if phase == "rolling" then
            value = 1 + math.floor(elapsedTime * 16 + i * 2.7) % 6
            x += math.sin(elapsedTime * 40 + i * 2) * 4
            y += math.cos(elapsedTime * 33 + i * 3) * 4
        end
        drawDie(x, y, size, value, who, used[i] and 0.3 or 1.0)
    end
end

## What is said above the board: whose move it is, or how the game ended.
func statusText()
    if state == "over" then
        var how = ""
        if outcome.value == 2 then
            how = " a gammon"
        elseif outcome.value == 3 then
            how = " a backgammon"
        end
        if mode == "two" then
            return "{playerName(outcome.winner)} wins{how}!", TEXT
        elseif outcome.result == "win" then
            return "You win{how}!", GOOD
        end
        return "The computer wins{how}", TEXT
    end
    if outcome <> nil or phase == "rolling" then
        return "", TEXT
    end
    var mine = mode == "two" or isHuman(who)
    var name = mode == "two" and playerName(who) or "You"
    if phase == "pass" then
        if mine then
            return "{name} cannot move", DIM
        end
        return "The computer cannot move", DIM
    elseif phase == "roll" then
        if mine then
            return mode == "two" and "{playerName(who)}: throw the dice" or "Your turn: throw the dice", TEXT
        end
        return "The computer's turn", DIM
    elseif mine then
        return mode == "two" and "{playerName(who)} to move" or "Your move", TEXT
    elseif plan == nil then
        return "Thinking" + dots(), DIM
    end
    return "The computer plays", DIM
end

func drawHeader(lay)
    var text, col = statusText()
    var y = lay.headerY
    label(text, VIEW_W / 2, y + 22, 23, col, "center")
    for p = 1, 2 do
        var x = p == 1 and 96 or 232
        var active = state == "play" and outcome == nil and who == p
        drawChecker(x, y + 48, 7, p, 1.0)
        if active then
            gfx.noFill()
            gfx.stroke(SELECT)
            gfx.strokeSize(2)
            gfx.circle(x, y + 48, 10.5)
            gfx.noStroke()
        end
        label("{playerName(p)} {pipCount(board, p)}", x + 15, y + 48, 14, active and TEXT or DIM, "left")
    end
end

## A banner across the board when a game has ended.
func drawResult(lay)
    if state <> "over" then
        return
    end
    var text, col = statusText()
    var h = lay.hinge
    gfx.noStroke()
    gfx.fill(Color(0.08, 0.06, 0.05, 0.84))
    gfx.rect(lay.field.x + 20, h.y - 26, lay.field.w - 40, h.h + 52, 14)
    label(text, VIEW_W / 2, h.y + h.h / 2 - 8, 30, col == GOOD and GOOD or TEXT, "center")
    label("{outcome.value} point{outcome.value == 1 and "" or "s"}", VIEW_W / 2, h.y + h.h / 2 + 22, 15, DIM, "center")
end

func drawPlay()
    var lay = playLay()
    drawHeader(lay)
    drawCase(lay)
    for a = 1, POINTS do
        drawPoint(lay, a)
    end
    drawHinge(lay)
    for a = 1, POINTS do
        drawStack(lay, a)
    end
    drawBarCheckers(lay)
    drawTray(lay, 1)
    drawTray(lay, 2)
    drawHints(lay)
    drawFlight(lay)
    drawResult(lay)
    drawDice(lay)
    if state == "over" then
        drawButton(lay.left, "Play again", true, true)
    else
        drawButton(lay.left, "Undo", canUndo(), false)
    end
    drawButton(lay.right, "Menu", true, false)
end

## The scores of what the title shows.
func drawScores(r)
    gfx.noStroke()
    gfx.fill(Color(0.17, 0.13, 0.1))
    gfx.rect(r.x, r.y, r.w, r.h, 12)
    var mid = r.x + r.w / 2
    var row = scoreRow()
    var s = book.entries[row]
    if mode == "two" then
        label("Two players", mid, r.y + 22, 16, DIM, "center")
        label("White {s.wins}    Black {s.losses}", mid, r.y + 56, 21, TEXT, "center")
        label("{s.wins + s.losses} games", mid, r.y + 90, 15, DIM, "center")
        return
    end
    label("{levelName()} level", mid, r.y + 22, 16, DIM, "center")
    label("Won {s.wins}    Lost {s.losses}", mid, r.y + 56, 21, TEXT, "center")
    label("Gammons {s.gammons}    Backgammons {s.backgammons}    Best run {s.bestStreak}", mid, r.y + 90, 13, DIM, "center")
end

func drawTitle()
    var lay = titleLay()
    for i = 1, 6 do
        drawChecker(VIEW_W / 2 + (i - 3.5) * 40, lay.titleY - 56, 17, 2 - i % 2, 1.0)
    end
    label("Backgammon", VIEW_W / 2, lay.titleY, 40, TEXT, "center")
    label("Bring your checkers home first", VIEW_W / 2, lay.subtitleY, 16, DIM, "center")
    drawButton(lay.modes[1], "The computer", true, mode == "computer")
    drawButton(lay.modes[2], "Two players", true, mode == "two")
    for i, r in lay.levels do
        drawButton(r, LEVELS[i].name, mode == "computer", mode == "computer" and i == levelIdx)
    end
    if mode == "two" then
        drawButton(lay.first, "White plays first", false, false)
    elseif humanFirst then
        drawButton(lay.first, "You play first", true, false)
    else
        drawButton(lay.first, "The computer plays first", true, false)
    end
    drawScores(lay.scores)
    if lay.cont <> nil then
        drawButton(lay.cont, "Continue (turn {resumable.turns + 1})", true, true)
        drawButton(lay.start, "New game", true, false)
    else
        drawButton(lay.start, "Play", true, true)
    end
end

func drawScreen()
    gfx.clear(BG)
    gfx.segments(24)
    if state == "title" then
        drawTitle()
    else
        drawPlay()
    end
end
