## What backgammon looks like: a case of light ash wood opened on a field of cork, its points cut as rows of strokes that taper to the middle,
## the fold across it, the checkers, the trays, the dice, and what says whose move it is and how a game ended. It only reads the state.

import "state.ol"
import "layout.ol"
import "../lib/gamekit.ol"
import "../lib/helppage.ol"

const BG        = Color(0.11, 0.085, 0.075)
const ASH       = Color(0.87, 0.77, 0.6)
const ASH_EDGE  = Color(0.6, 0.48, 0.32)
const ASH_TOP   = Color(0.8, 0.69, 0.52)         ## the half that is shaded by the fold is a little darker wood
const ASH_EDGE_TOP = Color(0.52, 0.41, 0.27)
const SLOT      = Color(0.36, 0.25, 0.15)
const SLOT_LIT  = Color(0.55, 0.42, 0.27)
const GRAIN     = Color(0.7, 0.58, 0.4, 0.35)
const CORK      = Color(0.78, 0.6, 0.38)
const SPECK_A   = Color(0.58, 0.42, 0.24, 0.55)
const SPECK_B   = Color(0.9, 0.74, 0.5, 0.5)
const POINT_A   = Color(0.31, 0.2, 0.13)
const POINT_B   = Color(0.2, 0.23, 0.2)
const TRAY      = Color(0.27, 0.19, 0.12)
const WHITE_CH  = Color(0.96, 0.93, 0.85)
const WHITE_RING = Color(0.74, 0.68, 0.55)
const BLACK_CH  = Color(0.17, 0.15, 0.14)
const BLACK_RING = Color(0.45, 0.4, 0.36)
const TEXT      = Color(0.97, 0.94, 0.87)
const DIM       = Color(0.74, 0.67, 0.55)
const GOOD      = Color(0.56, 0.86, 0.46)
const CHAIN     = Color(0.95, 0.32, 0.28)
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

## The body, the ring and the ink (what is written on it) of a player's checkers and dice.
func checkerColours(p)
    if p == 1 then
        return WHITE_CH, WHITE_RING, BLACK_CH
    end
    return BLACK_CH, BLACK_RING, WHITE_CH
end

func drawChecker(x, y, r, p)
    var body, ring = checkerColours(p)
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.28))
    gfx.circle(x + 1.5, y + 2.5, r)
    gfx.fill(body)
    gfx.circle(x, y, r)
    gfx.noFill()
    gfx.stroke(ring)
    gfx.strokeSize(2)
    gfx.circle(x, y, r - 4.5)
    gfx.noStroke()
end

## One half of the case: its wood, with the grain, and the field of cork in it. `b` is the wood and `f` the cork.
func drawHalf(b, f, wood, edge)
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.35))
    gfx.rect(b.x + 3, b.y + 5, b.w, b.h, 14)
    gfx.fill(wood)
    gfx.rect(b.x, b.y, b.w, b.h, 14)
    gfx.stroke(GRAIN)
    gfx.strokeSize(1)
    for i = 1, 8 do
        var y = b.y + (i * 41) % b.h
        gfx.line(b.x + 6, y, b.x + b.w - 6, y + (i % 3) - 1)
    end
    gfx.noStroke()
    gfx.fill(edge)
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

## The case: two halves that are alike, each with its own wood, cork and shadow, with the slot of the fold between them.
func drawCase(lay)
    var b = lay.board
    var f = lay.field
    var h = lay.hinge
    var top = rectOf(b.x, b.y, b.w, h.y + HINGE_RIM - b.y)
    var bottom = rectOf(b.x, h.y + h.h - HINGE_RIM, b.w, b.y + b.h - (h.y + h.h - HINGE_RIM))
    drawHalf(top, rectOf(f.x, f.y, f.w, h.y - f.y), ASH_TOP, ASH_EDGE_TOP)
    drawHalf(bottom, rectOf(f.x, h.y + h.h, f.w, f.y + f.h - h.y - h.h), ASH, ASH_EDGE)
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
        gfx.rect(x + 0.9, r.y + (r.h - h) / 2, step - 1.8, h)
    end
end

## The fold: a deep dark slot between the halves, which the checkers on the bar sit in. The half above throws its shadow into it, and the
## edge of the half below catches the light.
func drawHinge(lay)
    var b = lay.board
    var h = lay.hinge
    var slotY = h.y + HINGE_RIM
    var slotH = h.h - 2 * HINGE_RIM
    var x = b.x + 4
    var w = b.w - 8
    gfx.noStroke()
    gfx.fill(SLOT)
    gfx.rect(x, slotY, w, slotH)
    for i = 0, 3 do
        gfx.fill(Color(0, 0, 0, 0.34 - i * 0.08))
        gfx.rect(x, slotY + i * 2, w, 2)
    end
    gfx.fill(SLOT_LIT)
    gfx.rect(x, slotY + slotH - 1, w, 1)
end

func drawStack(lay, a)
    var n = shownCount(a)
    if n <= 0 then
        return
    end
    var p = ownerAt(board, a)
    for k = 0, n - 1 do
        var x, y = checkerSlot(lay, a, k, n)
        drawChecker(x, y, lay.radius, p)
    end
    if n >= 6 then
        var x, y = checkerSlot(lay, a, n - 1, n)
        var body, ring, ink = checkerColours(p)
        label("{n}", x, y, 15, ink, "center")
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

## Marks where the chosen checker can go: a point (or the tray) in the colour given.
func drawTarget(lay, to, col, pulse)
    if to == OFF then
        var t = lay.trays[who]
        gfx.noFill()
        gfx.stroke(withAlpha(col, 0.5 + 0.5 * pulse))
        gfx.strokeSize(3)
        gfx.rect(t.x, t.y, t.w, t.h, 8)
        gfx.noStroke()
        return
    end
    var r = pointRect(lay, to)
    gfx.fill(withAlpha(col, 0.22 + 0.16 * pulse))
    gfx.rect(r.x, r.y, r.w, r.h, 4)
    var n = if ownerAt(board, to) == who then countAt(board, to) else 0     ## a blot that is hit is not there when the checker lands
    var x, y = checkerSlot(lay, to, n, n + 1)
    gfx.noFill()
    gfx.stroke(withAlpha(col, 0.7 + 0.3 * pulse))
    gfx.strokeSize(2.5)
    gfx.circle(x, y, lay.radius - 2)
    gfx.noStroke()
end

## What the human can do next: the checkers that can move are ringed, the one that is chosen is lit, where it can go with one die is marked
## in green, and where it can go with both of them one after the other in red.
func drawHints(lay)
    if not canMove() then
        return
    end
    var pulse = 0.5 + 0.5 * math.sin(elapsedTime * 6)
    gfx.noStroke()
    if selected <> nil then
        for to in destinations() do
            drawTarget(lay, to, GOOD, pulse)
        end
        for c in chainTargets() do
            drawTarget(lay, c.to, CHAIN, pulse)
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
                gfx.stroke(withAlpha(SELECT, 0.25 + 0.4 * pulse))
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
    var p = who
    var x0, y0
    if m.from == BAR then
        x0, y0 = barSlot(lay, p, board.bar[p], board.bar[p] + 1)
    else
        var n = countAt(board, m.from)
        x0, y0 = checkerSlot(lay, m.from, n, n + 1)
    end
    var x1, y1
    if m.to == OFF then
        var c = traySlot(lay, p, board.off[p] - 1)
        x1 = c.x + c.w / 2
        y1 = c.y + c.h / 2
    else
        var n = countAt(board, m.to)
        x1, y1 = checkerSlot(lay, m.to, n - 1, n)
    end
    var e = math.min(flight.t / FLIGHT_TIME, 1.0)
    e = e * e * (3 - 2 * e)
    var lift = math.sin(e * math.PI) * 10
    drawChecker(x0 + (x1 - x0) * e, y0 + (y1 - y0) * e - lift, lay.radius + lift * 0.1, p)
end

func drawDie(x, y, size, value, p, alpha)
    var body, ring, ink = checkerColours(p)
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

func drawDice(lay)
    var r = lay.dice
    var cx = r.x + r.w / 2
    var cy = r.y + r.h / 2
    if dice == nil then
        for i = 1, 2 do
            drawDie(cx - 96 + (i - 1) * 56, cy, 44, 0, who, 0.55)
        end
        if canRoll() then
            var pulse = 0.65 + 0.35 * math.sin(elapsedTime * 5)
            label(tr("tapToThrow"), cx + 84, cy, 16, withAlpha(TEXT, pulse), "center")
        end
        return
    end
    var shown = thrownDice()
    var count = #shown
    var size = if count == 4 then 46 else 54
    var gap = if count == 4 then 56 else 76
    var used = diceUsed()
    for i = 1, count do
        var x = cx + (i - (count + 1) / 2) * gap
        var y = cy
        var value = shown[i]
        if phase == "rolling" then
            value = 1 + math.floor(elapsedTime * 16 + i * 2.7) % 6
            x += math.sin(elapsedTime * 40 + i * 2) * 4
            y += math.cos(elapsedTime * 33 + i * 3) * 4
        end
        drawDie(x, y, size, value, who, if used[i] then 0.3 else 1.0)
    end
end

## What is said above the board: whose move it is, or how the game ended.
func statusText()
    if state == "over" then
        if mode <> "computer" then
            return tr("sideWins")(playerName(outcome.winner), outcome.value), TEXT
        elseif outcome.result == "win" then
            return tr("youWin")(outcome.value), GOOD
        end
        return tr("computerWins")(outcome.value), TEXT
    end
    if outcome <> nil or phase == "rolling" then
        return "", TEXT
    end
    if isWatched() then
        return tr(if phase == "pass" then "sideCannotMove" else "sideMove")(playerName(who)), DIM
    end
    var mine = isHuman(who)
    var two = mode == "two"
    if phase == "pass" then
        if not mine then
            return tr("computerCannotMove"), DIM
        end
        return if two then tr("sideCannotMove")(playerName(who)) else tr("youCannotMove"), DIM
    elseif phase == "roll" then
        if not mine then
            return tr("computerTurn"), DIM
        end
        return if two then tr("sideThrow")(playerName(who)) else tr("youThrow"), TEXT
    elseif mine then
        return if two then tr("sideMove")(playerName(who)) else tr("yourMove"), TEXT
    elseif isThinking() then
        return tr("thinking") + dots(), DIM
    end
    return tr("computerPlays"), DIM
end

func drawHeader(lay)
    var text, col = statusText()
    var y = lay.headerY
    label(text, VIEW_W / 2, y + 16, 23, col, "center")
    for p = 1, 2 do
        var x = if p == 1 then 96 else 232
        var active = state == "play" and outcome == nil and who == p
        drawChecker(x, y + 41, 7, p)
        if active then
            gfx.noFill()
            gfx.stroke(SELECT)
            gfx.strokeSize(2)
            gfx.circle(x, y + 41, 10.5)
            gfx.noStroke()
        end
        label("{playerName(p)} {pipCount(board, p)}", x + 15, y + 41, 14, if active then TEXT else DIM, "left")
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
    label(text, VIEW_W / 2, h.y + h.h / 2 - 8, 30, col, "center")
    label(tr("points")(outcome.value), VIEW_W / 2, h.y + h.h / 2 + 22, 15, DIM, "center")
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
    if offersNewGame() then
        drawButton(lay.left, tr("playAgain"), true, state == "over")
    else
        drawButton(lay.left, tr("undo"), canUndo(), false)
    end
    drawButton(lay.right, tr("menu"), true, false)
end

## The scores of what the title shows.
func drawScores(r)
    gfx.noStroke()
    gfx.fill(Color(0.17, 0.13, 0.1))
    gfx.rect(r.x, r.y, r.w, r.h, 12)
    var mid = r.x + r.w / 2
    if isWatched() then
        label(tr("watchNote"), mid, r.y + r.h / 2, 16, DIM, "center")
        return
    end
    var row = scoreRow()
    var s = book.entries[row]
    if mode == "two" then
        label(tr("modes").two, mid, r.y + 22, 16, DIM, "center")
        label(tr("sides")(s.wins, s.losses), mid, r.y + 56, 21, TEXT, "center")
        label(tr("games")(gamesPlayed(book, row)), mid, r.y + 90, 15, DIM, "center")
        return
    end
    label(tr("levelOf")(levelName()), mid, r.y + 22, 16, DIM, "center")
    label(tr("record")(s.wins, s.losses), mid, r.y + 56, 21, TEXT, "center")
    label(tr("extras")(s.gammons, s.backgammons, s.bestStreak), mid, r.y + 90, 13, DIM, "center")
end

func drawTitle()
    var lay = titleLay()
    for i = 1, 6 do
        drawChecker(VIEW_W / 2 + (i - 3.5) * 40, lay.titleY - 56, 17, 2 - i % 2)
    end
    label("Backgammon", VIEW_W / 2, lay.titleY, 40, TEXT, "center")
    label(tr("subtitle"), VIEW_W / 2, lay.subtitleY, 16, DIM, "center")
    for i, r in lay.modes do
        drawButton(r, tr("modes")[MODES[i]], true, MODES[i] == mode)
    end
    for i, r in lay.levels do
        drawButton(r, levelLabel(i), true, mode <> "two" and i == levelIdx)
    end
    if isWatched() then
        for i, r in lay.rivals do
            drawButton(r, levelLabel(i), true, i == rivalIdx)
        end
        for player, at in lay.marks do
            drawChecker(at.x, at.y, 15, player)
        end
    elseif not canChooseFirst() then
        drawButton(lay.first, tr("whiteFirst"), false, false)
    elseif humanFirst then
        drawButton(lay.first, tr("youFirst"), true, false)
    else
        drawButton(lay.first, tr("computerFirst"), true, false)
    end
    for i, r in lay.languages do
        drawButton(r, i18n.languages[i].upper(), true, i18n.languages[i] == i18n.lang)
    end
    drawButton(lay.help, tr("howTo"), true, false)
    drawScores(lay.scores)
    if lay.cont <> nil then
        drawButton(lay.cont, tr("continue")(resumable.turns + 1), true, true)
        drawButton(lay.start, tr("newGame"), true, false)
    else
        drawButton(lay.start, tr("play"), true, true)
    end
end

func drawScreen()
    gfx.clear(BG)
    gfx.segments(24)
    if helpOpen then
        drawHelpPage(helpArea(viewH), TEXT, DIM)
    elseif state == "title" then
        drawTitle()
    else
        drawPlay()
    end
end
