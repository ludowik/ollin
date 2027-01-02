## What the program of an emulator (the Spectrum, the Oric, the ZX81, the Vectrex, the ColecoVision, the Game Boy, the Amstrad CPC) has in common with the others: the list of what can be started and the choice in it, the screen of
## an error, the way back to the menu, the key and the touch that act on them (the mouse and the fingers, `followScreenPointers`, and the keys the host held as the machine
## began, hostkeys.ol), a short message over the picture, and one image of the machine run under the speed meter. What a machine adds is its picture, its keys, and what starting an entry does.
##
## The machine's files give three names, which are the same for all of them: `runSession(budget)` runs one image, `CPU_HZ` is its clock and `totalCycles`
## counts it; and the three functions that quicksave.ol asks for. The program gives `onActivate`, the function that starts an entry of the menu, and `afterRun` if it has something to do in the time of an
## image (the sound). Imported with a path relative to the importing file, "../lib/emushell.ol".

import "chipout.ol"
import "choices.ol"
import "draw.ol"
import "gamekit.ol"
import "hostkeys.ol"
import "quicksave.ol"
import "speedmeter.ol"
import "touchscreen.ol"
import "touchkeys.ol"

const NOTICE_SECONDS = 3
const LEFT_SECONDS = 30          ## how often the machine is kept while it runs: a phone may end the application without a word
const HELP_SECONDS = 8
const FAST_RATE = 4             ## fast forward: the machine runs at most this many times as fast as the real one
const HELP_LINE = 20            ## as high as the ground of a line of 13, so that the lines touch

global problem = nil            ## what went wrong, shown until the player goes back to the menu: a file that is missing, an error of the machine
global missing = nil            ## the problem of a file that the machine cannot do without: no program starts, and the player is told again
global entries = []             ## the lines of the menu
global choice = 1               ## the line the menu stands on
global inMenu = true
global changedAt = -1           ## when the screen last changed between menu and machine (elapsedTime), so that a tap is not taken twice
global notice = ""              ## a short message over the picture, for NOTICE_SECONDS
global noticeUntil = 0
global onActivate = nil         ## function(i): what choosing the entry `i` of the menu does
global afterRun = nil           ## function(): called after the machine has run an image, in the time the speed meter counts
global audioOut = nil           ## the stream the sound goes to, nil for a machine that is silent
global onRestored = nil         ## function(): called once a snapshot was put back, for what the program holds around the machine
global question = nil           ## what the player is asked (`ask`), nil for nothing
global gameSaved = nil          ## function() -> bool: the program that was started has a save of its own, which it was powered on with
global snapshotOutdated = nil   ## function() -> bool: and it made that save after the snapshot

## ── Files ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## Reads the file `name` and hands its bytes to `loader`. Returns whether it did: a file that is not there is not an error (false), one that the loader refuses
## is (`problem`, and false).
func tryLoad(name, loader)
    if not file.exists(name) then
        return false
    end
    try
        loader(file.read(name))
    catch e
        problem = e
        return false
    end
    return true
end

## The same for a file that the machine cannot do without: a missing one is a problem.
func requireFile(name, loader)
    if tryLoad(name, loader) then
        return
    end
    if problem == nil then
        problem = "{name} not found"
    end
    missing = problem
end

global romBytes = nil           ## the ROM of the machine, which it is given again at each power-on

## The same for that ROM, kept in `romBytes` once `loader` has taken it.
func requireRom(name, loader)
    requireFile(name, func(bytes)
        loader(bytes)
        romBytes = bytes
    end)
end

## ── The state ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## Back to the menu, whatever the machine was doing: an error does not keep the player from choosing again. The program goes on from here when it is chosen again.
func backToMenu()
    keepPlace()
    toMenu()
end

func toMenu()
    problem = nil
    fastFingers = {}
    inMenu = true
    listAgain()
    choiceRevealed = 0          ## its line may have moved out of view
    downButton = nil
    changedAt = elapsedTime
end

## The menu is up and nothing is wrong.
func choosing()
    return inMenu and problem == nil
end

## The machine is running: a program has been started, nothing is wrong and no question is up.
func playing()
    return not inMenu and problem == nil and question == nil
end

func showNotice(text)
    notice = text
    noticeUntil = elapsedTime + NOTICE_SECONDS
end

## ── Questions ───────────────────────────────────────────────────────────────────────────────

## A question takes the place of the picture and the machine waits: {title, labels, chosen (the line that stands out), hint (or nil), onAnswer: function(i), onLeave: function(), what
## escape does (nil: it only goes on)}.
func ask(q)
    question = q
    downButton = nil
    changedAt = elapsedTime
end

## The question goes away and `act` follows. The keys that are down, the one that answered among them, are not the machine's yet.
func endQuestion(act)
    question = nil
    downButton = nil
    changedAt = elapsedTime
    act?()
    holdOff()
end

func answerQuestion(i)
    var q = question
    endQuestion(func() q.onAnswer(i) end)
end

## A key while a question is up: all are taken. No letter answers, since it would then be typed in the machine as well.
func questionKey(key)
    var moved = moveChoice(key, question.chosen, #question.labels)
    if moved <> nil then
        question.chosen = moved
    elseif key == "return" then
        pressLine(question.chosen)
        pressLift()
    elseif key == "escape" then
        endQuestion(question.onLeave)
    end
end

## ── Snapshots ────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## What the notices call the two actions: the keys, unless the program is played with its buttons, which say what they are called.
func saveWord()
    return if touchSeen then "SAVE" else "F8"
end

func loadWord()
    return if touchSeen then "LOAD" else "F9"
end

## Keeps the machine as it is, with a word on the screen.
func takeSnapshot()
    quickSave()
    showNotice("snapshot kept - " + loadWord() + " goes back to it")
end

global keptAt = 0               ## when the place of the program was last kept, or the program started (elapsedTime)

## Keeps where the running program is, without a word, so that it goes on from there the next time: as it is left for the menu, as the application goes out of sight, and every
## LEFT_SECONDS.
func keepPlace()
    if playing() then
        leftSave()
        keptAt = elapsedTime
    end
end

## Puts the kept snapshot back; returns whether there was one.
func restoreSnapshot()
    if not quickLoad() then
        return false
    end
    paused = false
    onRestored?()
    return true
end

## The same, and says it, or that there is none.
func goBackToSnapshot()
    if restoreSnapshot() then
        showNotice("back to the snapshot")
    else
        showNotice("no snapshot yet - " + saveWord() + " takes one")
    end
end

## Goes on from the last snapshot, where the program was left or the player's.
func goOn()
    if not hasLeft() then
        goBackToSnapshot()
        return
    end
    sessionRestore(quickLeft)
    onRestored?()
    showNotice("where you left off")
end

## The entry `i` of the menu is chosen: the program starts it, and a program that was started goes on from where it was left, or from the player's snapshot if that is later
## (none, and it begins at power-on). When the game has a save of its own as well, the player says which to go on from, the later one standing out.
func startEntry(i)
    if isSetting(entries[i]) then
        changeSetting(entries[i], 1)
        return
    end
    onActivate(i)
    if not playing() then
        return
    end
    if latestState() == nil then
        return
    end
    if gameSaved <> nil and gameSaved() then
        askWhichSave()
    else
        goOn()
    end
end

## A line of the menu that is a setting starts nothing: it goes to its next value, or to the one before for `step` -1.
func changeSetting(entry, step)
    entry[1] = entry[4](step)
    changedAt = elapsedTime         ## one tap must not change it twice
end

func askWhichSave()
    var older = snapshotOutdated()
    ask({title: "GO ON FROM?", labels: [if hasLeft() then "Where you left off" else "The snapshot", "The game's own save"], chosen: if older then 2 else 1, hint: if older then "the game has saved since" else nil,
        onAnswer: func(i)
            if i == 1 then
                goOn()
            else
                showNotice("from the game's save" + (if hasQuick() then " - " + loadWord() + " for the snapshot" else ""))
            end
        end, onLeave: toMenu})     ## the machine has just been powered on: that is not a place to keep
end

## The entry that is running is asked to start over: what was not saved is lost, so the player says so first. It goes through power-on again, and not through `startEntry`, which
## would go back to the snapshot. The player's snapshot stays.
func askRestart()
    keepPlace()             ## the application may be left while the question is up
    ask({title: "START OVER?", labels: ["No, go on", "Yes, start over"], chosen: 1, hint: "what was not saved is lost", onAnswer: func(i)
        if i == 2 then
            onActivate(choice)
            if playing() then
                leftForget()
                showNotice("started over")
            end
        end
    end})
end

global fastFingers = {}         ## the fingers that hold FAST
global fastKeys = ["f6"]        ## and the keys of the host that do the same

func pauseToggle()
    paused = not paused
end

## A button of the screen that every emulator has (SHELL_BUTTONS), under the finger `id`; whether `name` was one of them.
func shellButton(name, id)
    if name == nil or not SHELL_BUTTONS.has(name) then
        return false
    end
    if name == "FAST" then
        fastFingers[id] = true
        return true
    end
    if not firstThisFrame(name) then
        return true
    end
    if name == "MENU" then
        backToMenu()
    elseif name == "RESET" then
        askRestart()
    elseif name == "SAVE" then
        takeSnapshot()
    elseif name == "PAUSE" then
        pauseToggle()
    else
        goBackToSnapshot()
    end
    return true
end

## F7 stops the machine or lets it go on, F8 keeps a snapshot, F9 goes back to it and F10 starts the program over; whether `key` was one of them.
func machineKey(key)
    if key == "f8" then
        takeSnapshot()
        return true
    elseif key == "f9" then
        goBackToSnapshot()
        return true
    elseif key == "f10" then
        askRestart()
        return true
    elseif key == "f7" then
        pauseToggle()
        return true
    end
    return false
end

## A key that every emulator takes (none while a button that was pressed is about to act): the ones of the question, of the menu and of an error (`menuKey`), then the ones of `machineKey`. Whether `key` was one of them.
func shellKey(key, backKeys)
    if pressDone() then
        return true
    end
    if question <> nil then
        questionKey(key)
        return true
    end
    return menuKey(key, backKeys) or machineKey(key)
end

## ── Inputs ───────────────────────────────────────────────────────────────────────────────────────────────────────────────────

## A button of the menu or of a question is seen going down and coming up again before it acts: pressed for at least PRESS_SECONDS, however short the tap, then as it
## was for LIFT_SECONDS.
const PRESS_SECONDS = 0.1
const LIFT_SECONDS = 0.08
global downButton = nil            ## the button that is down or about to act: {line, at (when it went down), lifted (when it is seen up, nil while it is held)}

func pressLine(i)
    downButton = {line: i, at: elapsedTime, lifted: nil}
end

func pressLift()
    downButton.lifted = math.max(elapsedTime, downButton.at + PRESS_SECONDS)
end

## Whether a button has been let go and has not acted yet.
func pressDone()
    return downButton <> nil and downButton.lifted <> nil
end

## The line that is seen down, nil for none.
func pressedLine()
    if downButton == nil or (downButton.lifted <> nil and elapsedTime >= downButton.lifted) then
        return nil
    end
    return downButton.line
end

## Once a frame: the button that was let go acts, once it has been seen up.
func pressTick()
    if not pressDone() or elapsedTime < downButton.lifted + LIFT_SECONDS then
        return
    end
    var i = downButton.line
    downButton = nil
    if question <> nil then
        answerQuestion(i)
    elseif choosing() then
        choice = i
        startEntry(i)
    end
end

## A tap or a click on an error, which leaves it for the menu. Returns whether it was for it (or to be ignored): false means the machine is running and the tap is the
## program's. A touch on a single finger comes as a touch and as a click both, in the same frame: the second would act on the screen the first has just
## brought up, so it is ignored.
func problemTap()
    if elapsedTime == changedAt then
        return true
    end
    if problem <> nil then
        backToMenu()
        return true
    end
    return false
end

## Scrolls the menu by `dy` pixels (a positive one goes down the list); a list that does not scroll does not move.
func menuScroll(dy)
    choiceScrollBy(dy, choiceGroups(entries))
end

## A key on the menu, on an error, or the key that leaves the machine for the menu (one of `backKeys`). Returns whether it was taken: a key for the machine is not.
## Return and escape leave an error; up and down move in the menu, return or space start the line, left and right change a setting, delete forgets.
func menuKey(key, backKeys)
    if problem <> nil then
        if key == "return" or key == "escape" or backKeys.has(key) then
            backToMenu()
        end
        return true
    end
    if inMenu then
        var moved = moveChoice(key, choice, #entries)
        if moved <> nil then
            choice = moved
        elseif key == "return" or key == "space" then
            pressLine(choice)
            pressLift()
        elseif isSetting(entries[choice]) and (key == "left" or key == "right") then
            changeSetting(entries[choice], if key == "right" then 1 else -1)
        elseif (key == "delete" or key == "backspace") and #menuForgets > 0 then
            forgetChosen()
        end
        return true
    end
    if backKeys.has(key) then
        backToMenu()
        return true
    end
    return false
end

## A press on the menu or on a question puts a button down, which acts when it is let go; one that moves is a scroll instead, and the button comes up without acting. A wheel
## scrolls too. A program has them called by `followScreenPointers`.
const DRAG_MIN = 8              ## a press that moves by less than this many pixels is a tap
const WHEEL_STEP = 60
global menuDrag = nil           ## a finger or the mouse down on the menu: {id, y (where it went down), scroll (how far the list had gone), moved}

## The button at a point of the menu or of the question, nil for none.
func lineAt(x, y)
    if question <> nil then
        return choiceAt(x, y, #question.labels, nil)
    end
    return choiceAt(x, y, #entries, choiceGroups(entries))
end

## Whether the menu or the question has the press.
func menuPressDown(id, x, y)
    if not choosing() and question == nil then
        return false
    end
    if elapsedTime <> changedAt and not pressDone() then
        menuDrag = {id: id, y: y, scroll: choiceScroll, moved: false}
        var i = lineAt(x, y)
        if i <> nil then
            pressLine(i)
        end
    end
    return true
end

func menuDragTo(id, y)
    if menuDrag <> nil and menuDrag.id == id then
        var dy = y - menuDrag.y
        if math.abs(dy) > DRAG_MIN then
            menuDrag.moved = true
            downButton = nil
        end
        if menuDrag.moved and choosing() then
            choiceScroll = menuDrag.scroll
            menuScroll(-dy)
        end
    end
end

func menuLift(id)
    if menuDrag <> nil and menuDrag.id == id then
        menuDrag = nil
        if downButton <> nil then
            pressLift()
        end
    end
end

func menuWheel(dy)
    if inMenu then
        menuScroll(-dy * WHEEL_STEP)
    end
end

## On the menu a letter or a digit goes to the first title that begins with it; whether there was one.
func typeAhead(text)
    var wanted = text.lower()
    for i = 1, #entries do
        if entries[i][1].lower().startsWith(wanted) then
            choice = i
            return true
        end
    end
    return false
end

## What the libraries of what a program keeps (tapemenu.ol, diskmenu.ol) add to the menu, each a function(entry): what the foot of the menu says about the line (nil for nothing), and what the
## delete key forgets of it.
global menuHints = []
global menuForgets = []

global listEntries = nil        ## function(): the lines of the menu, as programs.ol has them

## The menu has the lines that `list` gives. Called by `setup()`.
func openMenu(list)
    listEntries = list
    entries = byLastSnapshot(list())
end

## The lines are taken again: a program was saved or forgotten, or the one that was left comes first now.
func listAgain()
    if listEntries <> nil then
        replaceEntries(byLastSnapshot(listEntries()))
    end
end

## Within each group, the programs that have a snapshot, the latest first, then the others by name (the user's choice). A line without a file (the BASIC, a program saved from it, a setting)
## keeps its place.
func byLastSnapshot(list)
    var dates = quickDates()
    var run = 0
    var before = ["", ""]
    var lines = list.map(func(entry)
        if entry[2] == "" or before[2] == "" or entry[3] <> before[3] then
            run += 1
        end
        before = entry
        return {entry: entry, run: run, date: lastSnapshot(dates, entryKey(entry)), title: entry[1].lower()}
    end)
    lines.sort(func(a, b)
        if a.run <> b.run then
            return a.run < b.run
        elseif a.date <> b.date then
            return a.date > b.date
        end
        return a.title < b.title
    end)
    return lines.map(func(line) return line.entry end)
end

## The list of the menu changes: the menu stays on its line, which is kept at the end when the new list has it no more (`askRestart` starts that line).
func replaceEntries(list)
    var running = entries[choice]
    entries = list
    if not chooseEntry(running) then
        entries.push(running)
        choice = #entries
    end
end

## The menu stands on the line of `entry`; whether there is one.
func chooseEntry(entry)
    for i, line in entries do
        if line[1] == entry[1] and line[2] == entry[2] then
            choice = i
            return true
        end
    end
    return false
end

## What the program of the chosen line has kept is forgotten: the line goes away, or takes its place among those that have kept nothing.
func forgetChosen()
    var entry = entries[choice]
    for forget in menuForgets do
        forget(entry)
    end
    entries = byLastSnapshot(listEntries())
    if not chooseEntry(entry) then
        choice = math.min(choice, #entries)
    end
end

## Starts a program, whose snapshots are kept under `name`: `begin` powers the machine on, and the menu gives way to it unless that fails (`problem`).
func startGuarded(name, begin)
    try
        if missing <> nil then
            throw missing
        end
        begin()
        paused = false
        quickOpen(name)
        keptAt = elapsedTime
        holdOff()
        inMenu = false
    catch e
        problem = e
    end
    changedAt = elapsedTime
end

## The mouse and the fingers. A program gives `press(id, x, y)`, `release(id)` and `move(id, x, y)`, and calls this once at its end: the menu
## takes its share of each gesture first (the press that starts a scroll, the drag, the lift that is a tap, the wheel), and so do a question and an error; the rest goes to the program, and a touch is noted in
## `touchSeen`. The callbacks are installed by a function and not declared here, since `mouse` is nil where there is no screen and a test must be able to import this file. A
## finger on a single point also comes as the mouse, in the same frame: the program's gestures must not mind getting both.
func followScreenPointers(press, release, move)
    var down = func(id, x, y)
        if not menuPressDown(id, x, y) and not problemTap() then
            press(id, x, y)
        end
    end
    mouse.pressed = func(x, y)
        down("mouse", x, y)
    end
    mouse.moved = func(x, y)
        move("mouse", x, y)
        menuDragTo("mouse", y)
    end
    mouse.released = func(x, y)
        fastFingers["mouse"] = nil
        release("mouse")
        menuLift("mouse")
    end
    mouse.scrolled = func(x, y, dx, dy)
        menuWheel(dy)
    end
    touch.pressed = func(id, x, y)
        touchSeen = true
        down(id, x, y)
    end
    touch.moved = func(id, x, y)
        move(id, x, y)
        menuDragTo(id, y)
    end
    touch.released = func(id, x, y)
        fastFingers[id] = nil
        release(id)
        menuLift(id)
    end
end

## What the host's keyboard types goes to `type(text)`, the machine's, while it runs. Called once in the same way.
func followTyping(type)
    keyboard.typed = func(text)
        if playing() then
            type(text)
        end
    end
end

## ── The machine ──────────────────────────────────────────────────────────────────────────────────────────────────────────────

## The cycles to run in this image of the host: the time that went by, but no more than `most`, so that a slower machine plays in slow motion instead of freezing. A machine
## made to go `rate` times as fast has `rate` times as many of both.
func frameBudget(most, rate = 1)
    return math.min(math.floor(CPU_HZ * deltaTime * rate), most * rate)
end

## One image of the machine, under the speed meter. An error stops it and is shown.
func runMachine(budget)
    speedBegin(totalCycles)
    try
        runSession(budget)
        if afterRun <> nil then
            afterRun()
        end
    catch e
        problem = e
        return
    end
    speedEnd(totalCycles, CPU_HZ)
    if elapsedTime - keptAt >= LEFT_SECONDS then
        keepPlace()
    end
end

## The keys that a game controller holds (gamepad.keys): on the menu, a question or an error, the ones that act there; while the machine runs, only the ones of the shell, since the
## machine is given the buttons themselves.
const CONTROLLER_MENU = {up: "up", down: "down", left: "left", right: "right", a: "return", b: "escape", start: "return"}
const CONTROLLER_PLAY = {l1: "tab", r1: "f6"}

const REPEAT_AFTER = 0.4        ## a key that is held goes down a long menu: after this time, then at each REPEAT_EVERY
const REPEAT_EVERY = 0.06
global repeatKey = nil
global repeatAt = 0

func repeatTick()
    var held = nil
    if choosing() and not pressDone() then
        for key in ["up", "down"] do
            if hostKeyDown(key) then
                held = key
            end
        end
    end
    if held <> repeatKey then
        repeatKey = held
        repeatAt = elapsedTime + REPEAT_AFTER
    elseif held <> nil and elapsedTime >= repeatAt then
        repeatAt = elapsedTime + REPEAT_EVERY
        choice = moveChoice(held, choice, #entries)
    end
end

## One image of the host, the machine being given at most `most` cycles, or more while it runs fast. `readInputs`, if there is one, is called before the machine runs. Whether it ran.
func updateMachine(most, readInputs = nil)
    pressTick()
    repeatTick()
    gamepad.keys = if playing() then CONTROLLER_PLAY else CONTROLLER_MENU
    var runs = playing() and not paused
    fast = runs and (#fastFingers > 0 or #fastKeys.filter(hostKeyHeld) > 0)
    chipMuted = fast
    if runs then
        readInputs?()
        runMachine(frameBudget(most, if fast then FAST_RATE else 1))
    end
    if fast or not runs then
        speedReset()
    end
    return runs
end

## The sound of the machine goes out at `rate`: `feed(stream)` is called after each image.
func startSound(rate, feed)
    audioOut = sound.stream(rate)
    audioOut.start()
    afterRun = func() feed(audioOut) end
end

## ── The screen ───────────────────────────────────────────────────────────────────────────────────────────────────────────────

global machineTitle = ""        ## the name of the machine, over the menu
global menuBackdrop = nil       ## the photo behind it, nil for none

## The window of the machine `title`, whose photo menu.jpg lies beside the program: on black, behind the menu (the user's choice).
func setupCanvas(title)
    machineTitle = title
    gfx.canvas(480, 640, title)
    menuBackdrop = image.load("menu.jpg")
    image.filter(menuBackdrop, "linear")
    gfx.antialias(false)        ## the pixels of the machines and the letters stay sharp
    gfx.fitArea()
    window.hidden = keepPlace
end

## A picture of `picW` by `picH` as large as the area allows, in the middle: x, y, width, height and the scale. With
## the controls of a touch screen out, it is where they leave it: `pad`, the `pic` of a `thumbLayout`.
func fitPicture(picW, picH, pad = nil)
    if pad <> nil then
        return pad.x, pad.y, pad.w, pad.h, pad.s
    end
    return fitClearOf(picW, picH, pictureRoom())
end

const BACKDROP_LEVEL = 0.4      ## how much of the photo's light is left: the lettering must read over the brightest part of the console

## The photo, whole and in the middle of the area.
func drawBackdrop()
    if menuBackdrop == nil then
        return
    end
    var scale = math.min(W / menuBackdrop.width, H / menuBackdrop.height)
    var w = menuBackdrop.width * scale
    var h = menuBackdrop.height * scale
    image.draw(menuBackdrop, (W - w) / 2, (H - h) / 2, w, h, Color(BACKDROP_LEVEL))
end

## The menu: the title over the buttons, and a hint at the foot when there is something to say about the chosen line.
func drawMenu()
    drawBackdrop()
    var hint = nil
    for hintOf in menuHints do
        hint = hint or hintOf(entries[choice])
    end
    drawChoices(machineTitle, choiceLabels(entries), choice, hint, choiceGroups(entries), pressedLine())
end

const SURROUND = Color(26 / 255, 29 / 255, 46 / 255)    ## around the picture of every machine: the colour of the bar of the page (--surface), which goes on above it on a phone

## What is drawn in place of the machine when there is something to say or to choose: the problem, the menu, or the question. Returns whether it was.
## It is on black; the machine that is drawn next, when nothing was, is on SURROUND.
func drawFront()
    gfx.clear(if playing() then SURROUND else palette.BLACK)
    if problem <> nil then
        drawProblem()
    elseif inMenu then
        drawMenu()
    elseif question <> nil then
        drawChoices(question.title, question.labels, question.chosen, question.hint, nil, pressedLine())
    end
    return not playing()
end

func drawProblem()
    label(machineTitle, CX, 90, 32, palette.WHITE, "center")
    label("{problem}", CX, 230, 14, palette.RED, "center")
    label("press return or touch the screen for the menu", CX, 280, 14, palette.GRAY, "center")
end

## The width that the buttons of a touch screen may have on the right of a picture of the width `w` at `x`.
func besidePicture(x, w)
    return if touchSeen then W - x - w else 0
end

## What every machine shows over its picture: the speed when the machine does not keep up, at the top right (left of the `taken` pixels
## that buttons may have there, `besidePicture`), that it is stopped, and the message of `showNotice`, from `y`.
func drawOverPicture(y, taken = 0)
    drawSpeed(W - 4 - taken)
    if paused then
        labelOnGround("PAUSED", CX, y + 60, 22, Color(1), "center")
    end
    if elapsedTime < noticeUntil then
        labelOnGround(notice, CX, y + 14, 15, Color(1, 0.8, 0.2), "center")
    end
end

## What is around the picture of a machine that is played with a controller (at `x`, `y`, `w` wide): the speed, then the controls of a touch screen (`drawTouch`) or the help.
func drawAround(x, y, w, drawTouch, help)
    drawOverPicture(y, besidePicture(x, w))
    if touchSeen then
        drawTouch()
    else
        drawHelp(help)
    end
end

## The keys of the machine, at the foot of the area while the program is new: on as many lines as the width needs, each thing to
## know (they are separated by "; ") staying whole.
func drawHelp(text)
    if elapsedTime >= HELP_SECONDS then
        return
    end
    var lines = wrapText(text, 13, W - 24, "; ")
    for i, line in lines do
        labelOnGround(line, CX, H - 16 - (#lines - i) * HELP_LINE, 13, Color(1, 0.7), "center")
    end
end
