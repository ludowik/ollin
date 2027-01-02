## What the screens of levelgame.ol look like, over the picture of the game: the title, what is told during the play, and the panel of a pause or of a finish. It only reads the state.
## Imported with "../lib/levelscreens.ol".

import "levelgame.ol"
import "draw.ol"

global GOLD = Color(1.0, 0.80, 0.22)
global WHITE = Color(1, 1, 1)
global MUTED = Color(0.80, 0.84, 0.90)
global STAR_OFF = Color(0.36, 0.41, 0.50)
global PANEL = Color(0.05, 0.08, 0.14, 0.88)
global KEYS = {
    ink: Color(1, 1, 1), primary: Color(0.13, 0.42, 0.72), fill: Color(0.15, 0.21, 0.32), edge: Color(0.50, 0.60, 0.76),
    off: Color(0.10, 0.13, 0.19), textOff: Color(0.62, 0.67, 0.75), edgeOff: Color(0.25, 0.30, 0.40)
}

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

func drawTitle()
    var lay = titleLayout()
    var mid = field.w / 2
    var number = progress.level
    var level = levelGame.levels[number]
    drawPanel(lay.panel)
    label(tr("title"), lay.panel.x + 12, lay.titleY, 28, WHITE, "left")
    label(tr("total")(allStars(), 3 * #levelGame.levels), lay.panel.x + lay.panel.w - 12, lay.titleY + 3, 15, MUTED, "right")
    for i, r in lay.levels do
        drawLevelKey(r, i)
    end
    label(nameOfLevel(number), mid, lay.nameY, 19, WHITE, "center")
    label(tr("goals")(level.gold, level.silver), mid, lay.goalsY, 14, MUTED, "center")
    label(bestText(), mid, lay.bestY, 14, MUTED, "center")
    for i, name in levelGame.controls do
        drawKey(KEYS, lay.controls[i], tr(name), true, i == levelGame.controlOn())
    end
    drawLanguageKeys(KEYS, lay.languages)
    drawKey(KEYS, lay.help, tr("howTo"), true, false)
    drawKey(KEYS, lay.play, tr("play"), isOpen(number), true)
end

func drawHud()
    var r = pauseButton()
    drawPanel(rectOf(r.x, r.y, 196, r.h))      ## beside the button, clear of the way ahead
    gfx.fill(WHITE)
    gfx.rect(r.x + 14, r.y + 13, 5, 18)
    gfx.rect(r.x + 25, r.y + 13, 5, 18)
    gfx.font("mono")
    label(levelGame.playText(), 74, 24, 22, WHITE, "left")
    gfx.font("sans")
    label(nameOfLevel(run.number), 74, 43, 12, MUTED, "left")
end

func drawPanelScreen()
    var lay = panelLayout()
    var mid = field.w / 2
    drawPanel(lay.panel)
    if state == "pause" then
        label(tr("paused"), mid, lay.headY, 26, WHITE, "center")
    else
        label(if isRecord then tr("record") else levelGame.headline(), mid, lay.headY, 26, if isRecord then GOLD else WHITE, "center")
        drawStars(mid, lay.starsY, 17, 44, levelGame.stars(run.level, lastResult))
        label(tr("result")(levelGame.resultText(lastResult)) + "    " + bestOf(run.number), mid, lay.resultY, 14, MUTED, "center")
    end
    for i, action in panelActions() do
        drawKey(KEYS, lay.buttons[i], tr(action[1]), true, i == 1)
    end
end

func drawLevelScreens()
    if helpOpen then
        drawPanel(rectOf(0, 0, W, H))
    end
    gfx.push()
    gfx.translate(field.x, field.y)
    gfx.scale(field.scale)
    if helpOpen then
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
