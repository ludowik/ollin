## What a patience game shows around its cards: the felt, the bar with the deal, the moves and the clock, the end of a game, and the screens of options, which menu.ol makes.
## Imported by cardgame.ol.

import "cardsave.ol"
import "area.ol"
import "cardtexts.ol"
import "menu.ol"
import "gamekit.ol"
import "draw.ol"

const FELT = Color(0.05, 0.32, 0.2)
const BUTTON = Color(0.03, 0.22, 0.14)
const INK = Color(1, 1, 1)
const INK_OFF = Color(0.36, 0.48, 0.43)
const GOLD = Color(1, 0.85, 0.25)
const TABLE_LOOK = {place: Color(1, 1, 1, 0.45), target: GOLD}
const MENU_BUTTON = [0.03, 0.22, 0.14, 1]
const MENU_PRIMARY = [1, 0.85, 0.25, 1]
const PAD_KEYS = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "OK"]

global dealTyped = nil          ## the number being typed on the screen that chooses a deal; until then it shows the one in progress

func showScreen(name)
    session.screen = name
    dealTyped = nil
end

## ── The table ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func drawCardGame()
    gfx.clear(FELT)
    gfx.segments(24)
    if session.screen <> "game" then
        screens[session.screen].draw()
        return
    end
    session.view.draw(TABLE_LOOK)
    drawBar()
    if wonShown() then
        drawWon()
    end
end

func progressText()
    return "{tr("moves")(moveCount())}   {clockText(session.time)}"
end

func drawBar()
    var lay = session.view.layout
    var bar = lay.bar
    var width = lay.buttons.undo.x - bar.x - 10
    var text = session.stuck and tr("stuck") or progressText()
    var name = tr("deal")(session.number)
    label(name, bar.x + 4, bar.y + bar.h * 0.3, fitSize(name, 17, width), INK, "left")
    label(text, bar.x + 4, bar.y + bar.h * 0.72, fitSize(text, 15, width), session.stuck and GOLD or INK, "left")
    drawArrow(lay.buttons.undo, #table().history.past > 0 and not session.won, false)
    drawArrow(lay.buttons.redo, #table().history.future > 0 and not session.won, true)
    var r = lay.buttons.menu
    buttonGround(r, MENU_BUTTON)
    drawGear(rectOf(r.x + r.w * 0.17, r.y + r.h * 0.17, r.w * 0.66, r.h * 0.66))
end

func buttonGround(r, fill)
    gfx.noStroke()
    fillC(fill)
    gfx.rect(r.x, r.y, r.w, r.h, r.h * 0.2)
end

## The arrow that turns back on itself, for undo; the other way round for redo.
func drawArrow(r, enabled, forward)
    buttonGround(r, MENU_BUTTON)
    var s = r.h * 0.22
    var side = forward and 1 or -1
    var from = forward and 70 or -160
    var ink = enabled and INK or INK_OFF
    gfx.push()
    gfx.translate(r.x + r.w / 2, r.y + r.h * 0.54)
    gfx.noFill()
    gfx.stroke(ink)
    gfx.strokeSize(r.h * 0.07)
    gfx.arc(0, 0, 2 * s, 2 * s, math.rad(from), math.rad(from + 270))
    gfx.noStroke()
    gfx.fill(ink)
    gfx.polygon([side * s * 1.7, 0, side * s * 0.3, 0, side * s, -s * 1.1])
    gfx.pop()
end

## ── The end of a game ────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The panel waits for the last card to be in its place; until then the game is won, and nothing on the panel can be pressed.
func wonShown()
    return session.won and #session.view.glides == 0
end

## Where the panel is, and `u`, the size of what it holds: 1, or less in an area that is not high enough.
func wonLayout()
    var top = safeTop()
    var room = session.view.layout.bar.y - top
    var u = math.min(1, room / 220)
    var w = math.min(320, W - 40)
    var panel = rectOf(CX - w / 2, top + (room - 210 * u) / 2, w, 210 * u)
    return {panel: panel, u: u, button: rectOf(panel.x + 20, panel.y + 140 * u, w - 40, 52 * u)}
end

func drawWon()
    var lay = wonLayout()
    var p = lay.panel
    var u = lay.u
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.82))
    gfx.rect(p.x, p.y, p.w, p.h, 16)
    label(tr("won"), CX, p.y + 45 * u, 34 * u, GOLD, "center")
    label(tr("deal")(session.number), CX, p.y + 84 * u, 17 * u, INK, "center")
    label(progressText(), CX, p.y + 110 * u, 17 * u, INK, "center")
    drawMenuButton(tr("newGame"), lay.button, MENU_PRIMARY, 20 * u)
end

## ── The options ──────────────────────────────────────────────────────────────────────────────────────────────────────────────────

func drawMenuButton(text, r, fill, size)
    buttonGround(r, fill)
    label(text, r.x + r.w / 2, r.y + r.h / 2, fitSize(text, size, r.w * 0.9), fill[1] > 0.5 and Color(0.08, 0.1, 0.08) or INK, "center")
end

func useCardMenu(soundKey)
    useMenu({ink: [1, 1, 1, 1], muted: [0.8, 0.88, 0.84, 1], button: MENU_BUTTON, primary: MENU_PRIMARY, accent: [1, 1, 1, 1], paper: BUTTON, margin: 0.04, textMargin: 0.06,
        width: 0.7, height: 0.11, soundKey: soundKey, drawButton: drawMenuButton, showScreen: showScreen})
end

func optionEntries()
    return [
        {label: tr("newGame"), toggle: func() newGame() end, primary: true},
        {label: tr("chooseDeal"), goes: "deals"},
        {label: tr("statistics"), goes: "statistics"},
        {label: tr("menuHelp"), goes: "help"},
        {label: tr("menuLanguage"), goes: "language"},
        {label: soundSwitch.on and tr("menuSoundOn") or tr("menuSoundOff"), toggle: switchSound},
        {label: tr("menuBack"), goes: "game"}
    ]
end

## ── The statistics ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

func statisticLines()
    var s = book.entries[1]
    var played = gamesPlayed(book, 1)
    return [
        [tr("played"), "{played}"],
        [tr("wins"), played > 0 and "{s.wins} ({math.round(100 * s.wins / played)} %)" or "0"],
        [tr("streak"), "{s.streak}"],
        [tr("bestStreak"), "{s.bestStreak}"],
        [tr("fewest"), s.fewest > 0 and "{s.fewest}" or tr("none")],
        [tr("fastest"), s.fastest > 0 and clockText(s.fastest) or tr("none")]
    ]
end

func drawStatistics()
    drawScreenTitle(tr("statistics"))
    var w = math.min(W - 40, 420)
    var step = math.min(52, (H - SIZE * 0.25) / 6)
    var y = H / 2 - 2.5 * step
    for line in statisticLines() do
        label(line[1], CX - w / 2, y, step * 0.4, INK, "left")
        label(line[2], CX + w / 2, y, step * 0.4, GOLD, "right")
        y += step
    end
    drawTapBack()
end

## ── The choice of a deal ─────────────────────────────────────────────────────────────────────────────────────────────────────────

## Where the number and the keys that type it are: {numberY, hintY, size, keys, back}.
func padLayout()
    var top = safeTop() + SIZE * 0.12
    var unit = math.min((H - top) / 6.6, SIZE * 0.17)         ## the number, four rows of keys and the way back
    var w = unit * 4.2
    var lay = {numberY: top + unit * 0.35, hintY: top + unit * 0.85, size: unit * 0.6, keys: []}
    for row = 0, 3 do
        lay.keys = lay.keys.concat(rowOf(CX - w / 2, top + unit * (1.15 + row), w, unit * 0.9, 3, unit * 0.1))
    end
    lay.back = rectOf(CX - w / 2, top + unit * 5.4, w, unit * 0.8)
    return lay
end

func dealChosen()
    return dealTyped == nil and session.number or dealTyped
end

func typeDeal(key)
    if key == "OK" then
        newDeal(math.max(1, dealChosen()))
    elseif key == "C" then
        dealTyped = nil
    else
        var typed = (dealTyped or 0) * 10 + key.number()
        if typed <= session.game.deals then
            dealTyped = typed
        end
    end
end

func drawDeals()
    var lay = padLayout()
    drawScreenTitle(tr("chooseDeal"))
    label("{dealChosen()}", CX, lay.numberY, lay.size, GOLD, "center")
    label(tr("dealHint")(session.game.deals), CX, lay.hintY, lay.size * 0.36, INK, "center")
    for i, r in lay.keys do
        drawMenuButton(PAD_KEYS[i] == "OK" and tr("play") or PAD_KEYS[i], r, PAD_KEYS[i] == "OK" and MENU_PRIMARY or MENU_BUTTON, r.h * 0.45)
    end
    drawMenuButton(tr("back"), lay.back, MENU_BUTTON, lay.back.h * 0.45)
end

func pressDeals(x, y)
    var lay = padLayout()
    var i = rectIndexAt(lay.keys, x, y)
    if i <> nil then
        typeDeal(PAD_KEYS[i])
    elseif inRect(x, y, lay.back) then
        showScreen("options")
    end
end

## ── The screens by name ──────────────────────────────────────────────────────────────────────────────────────────────────────────

func helpParagraphs()
    return tr("help")
end

global screens = {
    options: menuScreen("options", optionEntries),
    language: menuScreen("menuLanguage", languageEntries),
    help: helpScreen(helpParagraphs),
    statistics: {draw: drawStatistics, press: backToOptions},
    deals: {draw: drawDeals, press: pressDeals}
}

## A key on a screen that replaces the table: the digits type a deal, escape goes back.
func keyOnScreen(key)
    if session.screen == "options" and (key == "escape" or key == "m") then
        showScreen("game")
    elseif key == "escape" then
        showScreen("options")
    elseif session.screen == "deals" then
        if key == "return" then
            typeDeal("OK")
        elseif key == "backspace" then
            typeDeal("C")
        elseif #key == 1 and key.number() <> nil then
            typeDeal(key)
        end
    end
end
