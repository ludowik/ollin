## What two games share of their settings: the sound switch, the screens that replace the game with a title and a column of
## buttons, and the gear that opens them. A game calls useMenu(look) once, in setup(), with:
##   ink, muted, button, primary, accent, paper    the colours: text, quiet text, a button, the main button, the gear, the background
##   margin, textMargin, width, height      fractions of SIZE: the margin of a screen, of a text, the width and height of a button
##   soundKey                               where the sound choice is kept between two runs
##   drawButton(label, rect, fill, size)    and showScreen(name), which are the game's own
## An entry of a menu is {label, primary, done} and one of: goes (a screen), lang (a language), toggle (a function).

import "draw.ol"
import "area.ol"
import "i18n.ol"

global menuLook = nil
global soundSwitch = {on: true}
global menuRects = {w: -1, h: -1, byCount: {}}
global helpCache = {w: -1, h: -1, lang: "", size: 0, lines: []}

func useMenu(look)
    menuLook = look
    soundSwitch.key = look.soundKey
    setSound(data.get(soundSwitch.key, true))
end

## Turns the whole sound on or off through the master volume, which also silences what is already playing.
func setSound(on)
    soundSwitch.on = on
    audio.volume(on and 1 or 0)
end

## Flips the sound and keeps the choice. Says whether it is on now.
func switchSound()
    setSound(not soundSwitch.on)
    return keepSwitch(soundSwitch)
end

## Keeps a switch {on, key} for the next run, and says whether it is on now.
func keepSwitch(sw)
    data.set(sw.key, sw.on)
    return sw.on
end

## The rectangle of the i-th of n entries of a menu, centred in the area. A menu of n entries is laid out once for an area.
func optionRect(i, n)
    if areaChanged(menuRects) then
        menuRects.byCount = {}
    end
    var rects = menuRects.byCount[n]
    if rects == nil then
        var look = menuLook
        var w = math.min(W - 2 * SIZE * look.margin, SIZE * look.width)
        var room = H - safeTop()        ## the title goes down by as much
        var h = math.min(SIZE * look.height, (room * 0.84) / (n * 1.35))
        var gap = h * 0.35
        var top = safeTop() + (room - (n * h + (n - 1) * gap)) / 2
        rects = []
        for k = 1, n do
            rects.push(rectOf(CX - w / 2, top + (k - 1) * (h + gap), w, h))
        end
        menuRects.byCount[n] = rects
    end
    return rects[i]
end

## The title of a screen that replaces the game: the background is already painted.
func drawScreenTitle(title)
    drawText(title.upper(), CX, SIZE * 0.06 + safeTop(), SIZE * 0.05, "center", "center", menuLook.ink)
end

## The line at the foot of a screen that a press anywhere leaves for the options (backToOptions).
func drawTapBack()
    drawText(tr("tapBack"), CX, H - SIZE * 0.04, SIZE * 0.027, "center", "center", menuLook.muted)
end

func backToOptions(x, y)
    menuLook.showScreen("options")
end

func drawEntries(entries)
    for i, entry in entries do
        var r = optionRect(i, len(entries))
        var fill = menuLook.button
        if entry.primary then
            fill = menuLook.primary
        end
        menuLook.drawButton(entry.label, r, fill, r.h * 0.4)
        if entry.done then
            gfx.stroke(1, 1, 1, 1)
            gfx.strokeSize(math.max(3, r.h * 0.1))
            var cx = r.x + r.w - r.h * 0.6
            var cy = r.y + r.h / 2
            gfx.line(cx - r.h * 0.18, cy, cx - r.h * 0.04, cy + r.h * 0.14)
            gfx.line(cx - r.h * 0.04, cy + r.h * 0.14, cx + r.h * 0.2, cy - r.h * 0.16)
            gfx.noStroke()
        end
    end
end

## A press on a menu: the entry under it, if any. An entry that leads nowhere, picks no language and toggles nothing is
## handed to `other`, when the game has one.
func pressEntries(entries, x, y, other = nil)
    for i, entry in entries do
        if inRect(x, y, optionRect(i, len(entries))) then
            if entry.lang <> nil then
                chooseLanguage(entry.lang)
            elseif entry.toggle <> nil then
                entry.toggle()
            elseif entry.goes <> nil then
                menuLook.showScreen(entry.goes)
            elseif other <> nil then
                other(entry)
            end
            return
        end
    end
end

## A screen made of a menu: its title, and the entries that make its buttons (a function, since their labels follow the
## language and the settings).
func menuScreen(titleKey, entries, other = nil)
    return {
        draw: func()
            drawScreenTitle(tr(titleKey))
            drawEntries(entries())
        end,
        press: func(x, y)
            pressEntries(entries(), x, y, other)
        end
    }
end

func languageEntries()
    var entries = []
    for code in i18n.languages do
        entries.push({label: nameOfLanguage(code), lang: code, primary: code == i18n.lang})
    end
    entries.push({label: tr("back"), goes: "options"})
    return entries
end

## The button that opens the settings: a thick toothed wheel with a hole through to the paper.
func drawGear(r)
    var s = r.w
    fillC(menuLook.accent)
    gfx.push()
    gfx.translate(r.x + s / 2, r.y + s / 2)
    gfx.rectMode("center")
    for k = 1, 8 do
        gfx.rect(0, -s * 0.34, s * 0.20, s * 0.20, s * 0.04)
        gfx.rotate(45)
    end
    gfx.pop()
    gfx.circle(r.x + s / 2, r.y + s / 2, s * 0.30)
    gfx.fill(menuLook.paper)
    gfx.circle(r.x + s / 2, r.y + s / 2, s * 0.13)
end

## The paragraphs of the help, cut into lines at the largest size that fits under the title: kept while the area and the
## language stay what they were.
func helpLayout(paragraphs)
    var cache = helpCache
    if not areaChanged(cache) and cache.lang == i18n.lang then
        return cache
    end
    cache.lang = i18n.lang
    var width = W - 2 * SIZE * menuLook.textMargin
    var height = H - SIZE * 0.2 - safeTop()
    var fit = fitParagraphs(paragraphs(), SIZE * 0.04, width, height, 8, 0.92)
    cache.size = fit.size
    cache.lines = fit.lines
    return cache
end

## The screen of the help: `paragraphs` is a function, since they follow the language and the rules; a press goes back to
## the options.
func helpScreen(paragraphs)
    return {
        draw: func()
            var help = helpLayout(paragraphs)
            drawScreenTitle(tr("menuHelp"))
            var y = SIZE * 0.14 + safeTop()
            for line in help.lines do
                if line <> "" then
                    drawText(line, SIZE * menuLook.textMargin, y, help.size, "left", "top", menuLook.ink)
                end
                y += help.size * LINE_SPACING
            end
            drawTapBack()
        end,
        press: backToOptions
    }
end
