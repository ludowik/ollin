## What a patience game shows around its cards: the felt, the bar with the deal, the moves and the clock, the end of a game, and the screens of options, which menu.ol makes.
## Imported by cardgame.ol.

import "cardsave.ol"
import "area.ol"
import "carddraw.ol"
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

func drawCardGame()
    gfx.clear(FELT)
    gfx.segments(24)
    if session.screen <> "game" then
        screens[session.screen].draw()
        return
    end
    session.view.draw(TABLE_LOOK)
    drawBar()
    if endShown() then
        drawEnd()
    end
end

func progressText()
    return "{tr("moves")(moveCount())}   {clockText(session.time)}"
end

func drawBar()
    var lay = session.view.layout
    var bar = lay.bar
    var width = lay.buttons.undo.x - bar.x - 10
    var text = progressText()
    var name = tr("deal")(session.number)
    label(name, bar.x + 4, bar.y + bar.h * 0.3, fitSize(name, 17, width), INK, "left")
    label(text, bar.x + 4, bar.y + bar.h * 0.72, fitSize(text, 15, width), INK, "left")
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
    drawRoundArrow(r.x + r.w / 2, r.y + r.h * 0.54, r.h * 0.22, if enabled then INK else INK_OFF, forward)
end

## The panel of the end waits for the last card to be in its place; until then nothing on it can be pressed.
func endShown()
    return (session.won or session.stuck) and #session.view.glides == 0
end

## The buttons of the panel, top to bottom. A game with no move left can be tried again.
func endEntries()
    var entries = [{label: tr("newGame"), toggle: newGame, primary: true}]
    if session.stuck then
        entries.push({label: tr("again"), toggle: func() newDeal(session.number, session.variant) end})
    end
    return entries
end

## Where the panel is, and `u`, the size of what it holds: 1, or less in an area that is not high enough.
func endLayout()
    var entries = endEntries()
    var h = 146 + 64 * #entries
    var top = safeTop()
    var room = session.view.layout.bar.y - top
    var u = math.min(1, room / (h + 10))
    var w = math.min(320, W - 40)
    var panel = rectOf(CX - w / 2, top + (room - h * u) / 2, w, h * u)
    for i, entry in entries do
        entry.rect = rectOf(panel.x + 20, panel.y + (76 + 64 * i) * u, w - 40, 52 * u)
    end
    return {panel: panel, u: u, entries: entries}
end

func pressEnd(x, y)
    for entry in endLayout().entries do
        if inRect(x, y, entry.rect) then
            entry.toggle()
            return
        end
    end
end

func drawEnd()
    var lay = endLayout()
    var p = lay.panel
    var u = lay.u
    var title = if session.won then tr("won") else tr("lost")
    var second = if session.won then tr("deal")(session.number) else tr("stuck")
    gfx.noStroke()
    gfx.fill(Color(0, 0, 0, 0.82))
    gfx.rect(p.x, p.y, p.w, p.h, 16)
    label(title, CX, p.y + 45 * u, 34 * u, GOLD, "center")
    label(second, CX, p.y + 84 * u, fitSize(second, 17 * u, p.w - 24), INK, "center")
    label(progressText(), CX, p.y + 110 * u, 17 * u, INK, "center")
    for entry in lay.entries do
        drawMenuButton(entry.label, entry.rect, if entry.primary then MENU_PRIMARY else MENU_BUTTON, 20 * u)
    end
end

func drawMenuButton(text, r, fill, size)
    buttonGround(r, fill)
    label(text, r.x + r.w / 2, r.y + r.h / 2, fitSize(text, size, r.w * 0.9), if fill[1] > 0.5 then Color(0.08, 0.1, 0.08) else INK, "center")
end

func useCardMenu(soundKey)
    useMenu({ink: [1, 1, 1, 1], muted: [0.8, 0.88, 0.84, 1], button: MENU_BUTTON, primary: MENU_PRIMARY, accent: [1, 1, 1, 1], paper: BUTTON, margin: 0.04, textMargin: 0.06,
        width: 0.7, height: 0.11, soundKey: soundKey, drawButton: drawMenuButton, showScreen: showScreen})
end

## The choice of a variant, which waits for the next deal when a game is in progress.
func variantLabel()
    var text = tr("setting")(tr("variantName"), tr("variants")[session.chosen])
    return if session.chosen == session.variant then text else tr("nextDeal")(text)
end

func optionEntries()
    var entries = [
        {label: tr("newGame"), toggle: newGame, primary: true},
        {label: tr("chooseDeal"), goes: "deals"},
        {label: tr("statistics"), goes: "statistics"},
        {label: tr("menuHelp"), goes: "help"},
        {label: tr("menuLanguage"), goes: "language"},
        {label: if soundSwitch.on then tr("menuSoundOn") else tr("menuSoundOff"), toggle: switchSound},
        {label: tr("menuBack"), goes: "game"}
    ]
    if variantCount() > 1 then
        entries.insert(3, {label: variantLabel(), toggle: switchVariant})
    end
    return entries
end

func statisticLines()
    var s = book.entries[session.variant]
    var played = gamesPlayed(book, session.variant)
    var lines = [
        [tr("played"), "{played}"],
        [tr("wins"), if played > 0 then "{s.wins} ({math.round(100 * s.wins / played)} %)" else "0"],
        [tr("streak"), "{s.streak}"],
        [tr("bestStreak"), "{s.bestStreak}"],
        [tr("fewest"), if s.fewest > 0 then "{s.fewest}" else tr("none")],
        [tr("fastest"), if s.fastest > 0 then clockText(s.fastest) else tr("none")]
    ]
    if variantCount() > 1 then
        lines.insert(1, [tr("variantName"), tr("variants")[session.variant]])
    end
    return lines
end

func drawStatistics()
    drawScreenTitle(tr("statistics"))
    var w = math.min(W - 40, 420)
    var lines = statisticLines()
    var step = math.min(52, (H - SIZE * 0.25) / #lines)
    var y = H / 2 - (#lines - 1) / 2 * step
    for line in lines do
        label(line[1], CX - w / 2, y, step * 0.4, INK, "left")
        label(line[2], CX + w / 2, y, step * 0.4, GOLD, "right")
        y += step
    end
    drawTapBack()
end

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
    return if dealTyped == nil then session.number else dealTyped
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
        drawMenuButton(if PAD_KEYS[i] == "OK" then tr("play") else PAD_KEYS[i], r, if PAD_KEYS[i] == "OK" then MENU_PRIMARY else MENU_BUTTON, r.h * 0.45)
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
