## The screens of a game made of levels that open one after the other (marble, minigolf), with no drawing: the title with its levels, the play, the pause and the end of a level, what a touch,
## a click and a key do on each, and what is kept between two runs. The rectangles that decide what was hit are the ones the drawing uses (levelscreens.ol). Imported with "../lib/levelgame.ol".
##
## A game describes itself once, with `useLevels`, at the end of its own screens: a map with the fields of `levelGame` below. It calls `updateLevels(dt)` every frame and `finishLevel(result)`
## when a level is done, and its words are those of leveltexts.ol with its own added.

import "area.ol"
import "gamekit.ol"
import "helppage.ol"
import "keep.ol"
import "languagekeys.ol"
import "pointer.ol"

const FIELD = 400               ## the shorter side of the area in the units the screens are laid out in
const TITLE_W = 380
const PER_ROW = 5
const WON_WAIT = 0.6            ## the finger that was playing does not press a button of the panel that comes up under it

func starsFor(level, result)
    if result <= level.gold then
        return 3
    end
    return if result <= level.silver then 2 else 1
end

global levelGame = {
    levels: [],                 ## each with its `name` by language, and `gold` and `silver`: the results of three and two stars, the smaller the better
    key: "",                    ## where the progress is kept
    most: 0,                    ## the largest result
    fresh: {},                  ## what the game keeps with the progress, and whether a map read back has it right
    valid: func(t) return true end,
    newRun: func(number) end,   ## func(number): what is played, a CourseRun (course.ol) that knows its `number`
    stars: starsFor,            ## of a result, from one to three
    resultText: func(value) return "{value}" end,
    playText: func() return "" end,             ## what the play shows beside the pause button
    playNote: func() return nameOfLevel(run.number) end,        ## and under it, smaller
    notice: func() return nil end,              ## what the title has to say before the best result
    headline: func() return if isRecord then tr("record") else tr("won") end,       ## of a finish
    onPlay: func() end,         ## a run begins or goes on
    waits: func() return false end,             ## whether a run that is played stands still meanwhile
    press: func(x, y) end,      ## the one finger that plays, in pixels of the area: it goes down, slides, lifts
    move: func(x, y) end,
    lift: func(x, y) end,
    letGo: func() end,          ## nobody plays with a finger any more; called every frame too, since a lift may have been missed (releaseLostPointer)
    playKey: func(key) end,
    controls: [],               ## the keys of the texts of a choice on the title, or none
    controlOn: func() return 1 end,
    chooseControl: func(i) end
}
global progress = nil
global state = "title"          ## title, play, pause or won
global run = nil                ## what is played, or on the title the level that is shown behind
global field = {scale: 1, x: 0, y: 0, w: FIELD, h: FIELD}
global lastResult = 0             ## of the level that was just finished
global isRecord = false
global wonFor = 0.0
global sndClick = nil

func useLevels(described)
    for name, value in described do
        assert(levelGame.has(name), "useLevels: no field is called {name}")
        levelGame[name] = value
    end
end

const PROGRESS_VERSION = 1

func freshProgress()
    var t = levelGame.fresh.copy()
    t.v = PROGRESS_VERSION
    t.best = [0].repeat(#levelGame.levels)      ## 0: not finished yet
    t.level = 1
    return t
end

func progressValid(t)
    var count = #levelGame.levels
    return typeof(t) == "map" and t.v == PROGRESS_VERSION and isWhole(t.level, 1, count)
        and isArrayOf(t.best, count, count, func(best) return isNumber(best, 0, levelGame.most) end) and levelGame.valid(t)
end

func loadProgress()
    progress = trusted(data.get(levelGame.key), progressValid) or freshProgress()
end

func saveProgress()
    data.set(levelGame.key, progress)
end

## A level opens once the one before it has been finished.
func isOpen(number)
    return number == 1 or progress.best[number - 1] > 0
end

func starsOf(number)
    var best = progress.best[number]
    return if best > 0 then levelGame.stars(levelGame.levels[number], best) else 0
end

func allStars()
    var sum = 0
    for i = 1, #levelGame.levels do
        sum += starsOf(i)
    end
    return sum
end

func nameOfLevel(number)
    return "{number}. {levelGame.levels[number].name[i18n.lang]}"
end

func bestOf(number)
    var best = progress.best[number]
    return if best > 0 then tr("best")(levelGame.resultText(best)) else tr("noBest")
end

## What the title says of the level that is chosen.
func bestText()
    return levelGame.notice() or (if isOpen(progress.level) then bestOf(progress.level) else tr("locked"))
end

## Keeps the result of a level that was finished. Whether it beats the one before.
func countResult(number, value)
    var best = progress.best[number]
    var better = best == 0 or value < best
    if better then
        progress.best[number] = value
    end
    saveProgress()
    return better
end

## What the program does in setup(), once the canvas is made.
func setupLevels()
    gfx.fitArea()
    loadProgress()
    restoreLanguage()
    fitField(W, H)
    followPointers()
    sndClick = clickSound()
    run = levelGame.newRun(progress.level)
end

## The field the screens are laid out in, for an area of w by h pixels, clear of what the device cuts off.
func fitField(w, h)
    var availW = w - safeLeft() - safeRight()
    var availH = h - safeTop() - safeBottom()
    var s = math.max(math.min(availW, availH) / FIELD, 0.01)
    field = {scale: s, x: safeLeft(), y: safeTop(), w: availW / s, h: availH / s}
end

func titleLayout()
    var rows = math.ceil(#levelGame.levels / PER_ROW)
    var under = 44 + rows * 62 + 12             ## the lines that tell of the level, under the rows
    var choices = #levelGame.controls
    var foot = under + 58 + (if choices > 0 then 48 else 0)
    var high = foot + 92
    var x = (field.w - TITLE_W) / 2
    var y = (field.h - high) / 2
    var halves = rowOf(x, y + foot, TITLE_W, 40, 2, 8)
    var lay = {
        panel: rectOf(x - 8, y - 6, TITLE_W + 16, high + 12), titleY: y + 20, levels: [], nameY: y + under, goalsY: y + under + 22, bestY: y + under + 42,
        controls: if choices > 0 then rowOf(x, y + under + 58, TITLE_W, 40, choices, 8) else [],
        languages: rowOf(x, y + foot, halves[1].w, 40, #i18n.languages, 8), help: halves[2], play: rectOf(x, y + foot + 48, TITLE_W, 44)
    }
    for i = 0, rows - 1 do
        lay.levels = lay.levels.concat(rowOf(x, y + 44 + i * 62, TITLE_W, 54, PER_ROW, 8))
    end
    lay.levels = firstOf(lay.levels, #levelGame.levels)
    return lay
end

## The panel of a pause or of a finish: its buttons under its lines.
func panelLayout()
    var n = #panelActions()
    var pw = 280
    var top = if state == "won" then 128 else 60
    var ph = top + n * 54 + 8
    var x = (field.w - pw) / 2
    var y = (field.h - ph) / 2
    var lay = {panel: rectOf(x, y, pw, ph), headY: y + 30, starsY: y + 66, resultY: y + 104, buttons: []}
    for i = 1, n do
        lay.buttons.push(rectOf(x + 16, y + top + (i - 1) * 54, pw - 32, 46))
    end
    return lay
end

func pauseButton()
    return rectOf(10, 10, 44, 44)
end

## The buttons of the panel, from the top: [the key of its text, what it does].
func panelActions()
    var first = if state == "pause" then [["resume", resumeRun]] elseif run.number < #levelGame.levels then [["next", nextRun]] else []
    return first.concat([["again", startRun], ["levels", goTitle]])
end

func isMoving()
    return state == "play" and not levelGame.waits()
end

func chooseLevel(number)
    progress.level = number
    run = levelGame.newRun(number)
    saveProgress()
    playSound(sndClick)
end

func goTitle()
    state = "title"
    run = levelGame.newRun(progress.level)
    playSound(sndClick)
end

func startRun()
    if not isOpen(progress.level) then
        return
    end
    dropPointer()
    run = levelGame.newRun(progress.level)
    resumeRun()
end

func resumeRun()
    state = "play"
    levelGame.onPlay()
    playSound(sndClick)
end

func nextRun()
    progress.level = run.number + 1
    saveProgress()
    startRun()
end

func dropPointer()
    levelGame.letGo()
    pointerId = nil
end

func pauseRun()
    state = "pause"
    dropPointer()
end

func pressPause()
    pauseRun()
    playSound(sndClick)
end

func finishLevel(value)
    state = "won"
    lastResult = value
    isRecord = countResult(run.number, value)
    dropPointer()
end

func updateLevels(dt)
    wonFor = if state == "won" then wonFor + dt else 0.0
    if pointerId == nil then
        levelGame.letGo()
    end
end

func pressTitle(x, y)
    var lay = titleLayout()
    pressRows([
        [lay.levels, chooseLevel], [lay.controls, levelGame.chooseControl], [lay.languages, func(i) pickLanguage(i18n.languages[i], sndClick) end],
        [[lay.help], func(i) openHelp(sndClick) end], [[lay.play], func(i) startRun() end]
    ], x, y)
end

## A pointer goes down at a point of the area, in pixels.
func pointerDown(id, x, y)
    var fx = (x - field.x) / field.scale
    var fy = (y - field.y) / field.scale
    if helpOpen then
        closeHelp(sndClick)
    elseif state == "title" then
        pressTitle(fx, fy)
    elseif state == "play" then
        if inRect(fx, fy, pauseButton()) then
            pressPause()
        elseif pointerId == nil then
            pointerId = id
            levelGame.press(x, y)
        end
    elseif state == "pause" or wonFor > WON_WAIT then
        var i = rectIndexAt(panelLayout().buttons, fx, fy)
        if i <> nil then
            panelActions()[i][2]()
        end
    end
end

func pointerMove(id, x, y)
    if pointerId == id then
        levelGame.move(x, y)
    end
end

func pointerUp(id, x, y)
    if pointerId == id then
        levelGame.lift(x, y)
        dropPointer()
    end
end

func keyTitle(key)
    var moves = {left: -1, right: 1, up: -PER_ROW, down: PER_ROW}
    if moves.has(key) then
        var to = progress.level + moves[key]
        if to >= 1 and to <= #levelGame.levels then
            chooseLevel(to)
        end
    elseif key == "t" and #levelGame.controls > 0 then
        levelGame.chooseControl(levelGame.controlOn() % #levelGame.controls + 1)
    elseif key == "l" then
        pickLanguage(nextLanguage(), sndClick)
    elseif key == "h" then
        openHelp(sndClick)
    elseif key == "space" or key == "return" or key == "p" then
        startRun()
    end
end

gamepad.keys.start = "p"        ## the pause, which also goes on from there

func keyPressed(key)
    if helpOpen then
        closeHelp(sndClick)
    elseif state == "title" then
        keyTitle(key)
    elseif key == "r" then
        startRun()
    elseif state == "play" then
        if key == "p" or key == "escape" then
            pressPause()
        else
            levelGame.playKey(key)
        end
    elseif key == "escape" or key == "m" then
        goTitle()
    elseif key == "space" or key == "return" or key == "p" then
        panelActions()[1][2]()
    end
end
