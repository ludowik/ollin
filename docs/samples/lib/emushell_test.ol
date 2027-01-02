## What the emulators' programs share (docs/samples/lib/emushell.ol): the menu and the error, the keys and the taps that act on them, and an image run under
## the speed meter. The machine is a stub (emushell_testlib.ol) with the three names the file asks for, and it comes first, as a machine's files do.

import "emushell_testlib.ol"
import "emushell.ol"
import "emu_testlib.ol"

W = 480
H = 640
CX = 240

global started = []
func start(i)
    started.push(i)
    inMenu = false
end
onActivate = start

## Lets the button that was let go be seen up, and act.
func settle()
    elapsedTime += 1
    pressTick()
end
func keyOf(key, backKeys)
    var taken = shellKey(key, backKeys)
    settle()
    return taken
end
func tapAt(x, y)
    menuPressDown("tap", x, y)
    menuLift("tap")
    settle()
end
entries = [["A", "", ""], ["B", "", ""], ["C", "", ""]]

## ── The state ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
check("the menu is up at first", choosing(), true)
check("and nothing is running", playing(), false)
choice = 2
inMenu = false
check("a started program is running", playing(), true)
problem = "oops"
check("an error stops it", playing(), false)
check("and is not the menu", choosing(), false)
changedAt = -5
backToMenu()
check("back to the menu leaves the error", problem, nil)
check("and shows the menu", choosing(), true)
check("and notes when", changedAt, elapsedTime)

## ── Keys ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
choice = 1
check("down moves the choice", menuKey("down", ["tab"]), true)
check("to the next line", choice, 2)
menuKey("up", ["tab"])
menuKey("up", ["tab"])
check("up stops at the first", choice, 1)
keyOf("return", ["tab"])
check("return starts the line", started.join(","), "1")
check("and the machine runs", playing(), true)
check("a key for the machine is not taken", menuKey("a", ["tab"]), false)
check("the key for the menu is", menuKey("tab", ["tab"]), true)
check("and goes back", choosing(), true)
menuKey("down", ["tab"])
keyOf("space", ["tab"])
check("space starts it too", started.join(","), "1,2")
backToMenu()
check("a menu key does nothing in the menu but move", menuKey("tab", ["tab"]), true)
check("and does not start anything", #started, 2)
problem = "oops"
check("on an error every key is taken", menuKey("a", ["m"]), true)
check("and does not leave it", problem, "oops")
menuKey("m", ["m"])
check("the key of the menu leaves it", problem, nil)
problem = "oops"
menuKey("escape", ["m"])
check("so does escape", problem, nil)
problem = "oops"
menuKey("return", ["m"])
check("so does return", problem, nil)

## ── Taps ─────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
backToMenu()
elapsedTime += 1
choice = 1
started = []
var x, y, w, h = choiceRect(2, choiceGroups(entries))
check("nothing is pressed at first", pressedLine(), nil)
menuPressDown("a", x + 5, y + 5)
check("a button that is touched is seen down", pressedLine(), 2)
elapsedTime += 5
pressTick()
check("as long as it is held, and it starts nothing", [pressedLine(), #started].join(","), "2,0")
menuLift("a")
check("let go, it is seen up", pressedLine(), nil)
check("and is about to act: another press or a key does nothing", [menuPressDown("b", x + 5, y + 80), shellKey("down", ["tab"]), downButton.line, choice].join(","), "true,true,2,1")
elapsedTime += LIFT_SECONDS / 2
pressTick()
check("not at once", #started, 0)
settle()
check("then it starts its line, which is the choice", [started.join(","), choice].join(" "), "2 2")
check("and only once", (func()
    settle()
    return #started
end)(), 1)
backToMenu()
elapsedTime += 1
menuPressDown("a", x + 5, y + 5)
menuLift("a")
check("a tap however short is seen down", pressedLine(), 2)
settle()
check("before it starts its line", started.join(","), "2,2")
backToMenu()
elapsedTime += 1
menuPressDown("a", x + 5, y + 5)
menuDragTo("a", y + 5 + DRAG_MIN + 1)
check("a press that becomes a scroll lets the button up", pressedLine(), nil)
menuLift("a")
settle()
check("and starts nothing", #started, 2)
menuPressDown("a", x + 5, y + 5)
backToMenu()
check("a screen that changes lets it up too", pressedLine(), nil)
menuLift("a")
settle()
check("without acting", #started, 2)
tapAt(1, 1)
check("a tap beside the buttons starts nothing", #started, 2)
inMenu = false
check("a tap in the machine is not for the shell", problemTap(), false)
changedAt = elapsedTime
check("but in the frame of a change it is ignored (taken)", problemTap(), true)
elapsedTime += 1
problem = "oops"
check("a tap on an error is taken", problemTap(), true)
check("and goes back to the menu", choosing(), true)

## ── The gestures of the menu ─────────────────────────────────────────────────────────────────────────────────────────────────
backToMenu()
started = []
changedAt = -5
check("the menu has a press on it", menuPressDown("a", 10, 100), true)
menuDragTo("a", 100 + DRAG_MIN)
menuLift("a")
check("a press that did not move is a tap on the line (nothing at that place here)", menuDrag, nil)
inMenu = false
check("a press while a program runs is not the menu's", menuPressDown("a", 10, 100), false)
inMenu = true
problem = "oops"
check("nor is one on an error", menuPressDown("a", 10, 100), false)
problem = nil
changedAt = elapsedTime
menuPressDown("a", 10, 100)
check("a press right after the screen changed is only taken", menuDrag, nil)
changedAt = -5
menuPressDown("a", 10, 100)
menuDragTo("b", 400)
check("another finger does not move it", menuDrag.moved, false)
menuDragTo("a", 100 + DRAG_MIN + 1)
check("a move past the tap distance is a scroll", menuDrag.moved, true)
menuLift("a")
check("the lift ends it", menuDrag, nil)
entries = [["Alpha", "", ""], ["Beta", "", ""], ["Bravo", "", ""]]
check("a typed letter finds the first title that begins with it", typeAhead("B"), true)
check("which is chosen", choice, 2)
check("a letter that no title begins with finds none", typeAhead("z"), false)
check("and leaves the choice", choice, 2)
var fx, fy, fw, fh, fs = fitPicture(100, 50)
check("a picture is as wide as the area, less two pixels on each side", fw, W - 4)
check("with its height in proportion", fh, (W - 4) / 2)
check("at the scale", fs, (W - 4) / 100)
check("and at the top", fy, 2)
H = 100
var gx, gy, gw, gh, gs = fitPicture(100, 50)
H = 640
check("a picture is as high as the room, when that is smaller", gh, 96)
check("and then in the middle of the width", gx, (W - gw) / 2)
var px, py, pw, ph, ps = fitPicture(100, 50, {x: 1, y: 2, w: 200, h: 100, s: 2})
check("with the controls of a touch screen, it is where they leave it", [px, py, pw, ph, ps].join(","), "1,2,200,100,2")
started = []
inMenu = true
startGuarded("x", func()
    started.push("on")
end)
check("a program that starts leaves the menu", inMenu, false)
check("and was powered on", started.join(","), "on")
check("its snapshots are the ones of its name", quickName, "x")
inMenu = true
startGuarded("x", func()
    throw "no power"
end)
check("one that fails stays on the menu", inMenu, true)
check("with the reason", problem, "no power")
problem = nil
inMenu = true

## ── The mouse and the fingers ───────────────────────────────────────────────────────────────────────────────────────────────
mouse = {}
touch = {}
global pressed = []
global moved = []
global released = []
func onPress(id, x, y)
    pressed.push("{id}@{x},{y}")
end
func onRelease(id)
    released.push("{id}")
end
func onMove(id, x, y)
    moved.push("{id}@{x},{y}")
end
followScreenPointers(onPress, onRelease, onMove)
check("the callbacks are installed", mouse.pressed <> nil and touch.pressed <> nil and mouse.scrolled <> nil, true)

backToMenu()
changedAt = -5
touchSeen = false
choice = 1
touch.pressed(0, 10, 20)
check("a touch is noted, and 0 is a finger", touchSeen, true)
check("on the menu the press is the menu's, not the program's", #pressed, 0)
check("it may be the start of a scroll", menuDrag.id, 0)
touch.released(0, 10, 20)
check("the program is told of the lift", released.join(","), "0")
check("and the lift ends the scroll", menuDrag, nil)

started = []
inMenu = false
touch.pressed("t", 30, 40)
mouse.pressed(30, 40)
check("a press while a program runs is the program's", pressed.join(" "), "t@30,40 mouse@30,40")
touch.moved("t", 31, 41)
mouse.moved(32, 42)
check("a move is the program's too", moved.join(" "), "t@31,41 mouse@32,42")
mouse.released(32, 42)
check("the mouse's lift is told with its name", released.join(","), "0,mouse")

var answered = 0
ask({title: "?", labels: ["A", "B"], chosen: 1, onAnswer: func(i) answered = i end})
changedAt = -5
x, y, w, h = choiceRect(2, nil)
touch.pressed("t", x + 5, y + 5)
mouse.pressed(x + 5, y + 5)
touch.released("t", x + 5, y + 5)
mouse.released(x + 5, y + 5)
settle()
check("a question takes the press, and neither the finger nor the click that comes with it is the program's", "{answered},{#pressed}", "2,2")
changedAt = -5

backToMenu()
changedAt = -5
entries = [["A", "", ""], ["B", "", ""], ["C", "", ""]]
mouse.scrolled(0, 0, 0, 1)
check("the wheel on a list that fits does not move it", choiceScroll, 0)

## ── The keys the host holds as a machine starts ──────────────────────────────────────────────────────────────────────────────
global down = {space: true, z: false}
keyboard = fakeKeyboard(func() return down end)
holdOff()
check("a key that was down at the start is not the machine's", hostKeyHeld("space"), false)
check("one that was not is, once it goes down", (func()
    down.z = true
    return hostKeyHeld("z")
end)(), true)
down.space = false
check("a key let go stops being held over", hostKeyHeld("space"), false)
down.space = true
check("and is the machine's when it goes down again", hostKeyHeld("space"), true)
holdOff()
down.space = false
hostKeyHeld("z")
down.space = true
check("a key is seen let go when another is asked for", hostKeyHeld("space"), true)
var wasIn = inMenu
startGuarded("held", func() down.up = true end)
check("a program that starts leaves out every key that is down", [hostKeyHeld("space"), hostKeyHeld("up")].join(","), "false,false")
inMenu = wasIn
keyboard = nil

## ── Files ────────────────────────────────────────────────────────────────────────────────────────────────────────────────────
global got = nil
func keep(bytes)
    got = bytes
end
check("a file that is not there is not loaded", tryLoad("emushell_absent.bin", keep), false)
check("and is not an error", problem, nil)
requireFile("emushell_absent.bin", keep)
check("a required one is", problem, "emushell_absent.bin not found")
problem = nil
startGuarded("x", func() assert(false, "nothing starts without it") end)
check("and the player is told again when a program is started", problem, "emushell_absent.bin not found")
problem = nil
missing = nil
check("a file that is there is loaded", tryLoad("emushell_test.ol", keep), true)
check("with its bytes", #got > 100, true)
func refuse(bytes)
    throw "no good"
end
check("a loader that refuses makes it false", tryLoad("emushell_test.ol", refuse), false)
check("and the problem", problem, "no good")
problem = nil
requireRom("emushell_test.ol", refuse)
check("a ROM that its loader refuses is not kept", romBytes, nil)
check("and no program starts", missing, "no good")
problem = nil
missing = nil
requireRom("emushell_test.ol", keep)
check("a ROM is given to its loader and kept", #romBytes, #got)

## ── One image ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
check("the budget is the time that went by", frameBudget(100000) <= 1000, true)
check("and at most what is allowed", frameBudget(0), 0)
deltaTime = 0.001
check("a faster rate multiplies the time that went by", frameBudget(100000, 4), 4 * frameBudget(100000))
deltaTime = 1
check("and the most allowed, times the rate too", frameBudget(10, 4), 40)
deltaTime = 0
global after = 0
afterRun = func() after += 1 end
runMachine(40)
check("an image runs the machine", ran.join(","), "40")
check("and then what the program asked", after, 1)
check("and no error", problem, nil)
fail = true
runMachine(40)
check("an error of the machine is shown", problem, "the machine broke")
problem = nil
fail = false

## ── Pause and fast forward ───────────────────────────────────────────────────────────────────────────────────────────────────
inMenu = false
deltaTime = 0.001
elapsedTime += 1
ran = []
check("PAUSE is a button of the shell", shellButton("PAUSE", 1) and shellButton("PAUSE", "mouse"), true)
check("and stops the machine, once for a finger that is also the mouse", [updateMachine(100), #ran].join(","), "false,0")
elapsedTime += 1
check("F7 lets it go on", machineKey("f7") and updateMachine(100), true)
check("at its speed, with its sound", [ran.join(","), fast, chipMuted].join(","), "1,false,false")
shellButton("FAST", 1)
shellButton("FAST", "mouse")
updateMachine(100)
check("under a finger FAST runs it several times as fast, without sound", [ran[2], fast, chipMuted].join(","), "4,true,true")
fastFingers[1] = nil
fastFingers["mouse"] = nil
updateMachine(100)
check("until the finger is lifted", [ran[3], fast, chipMuted].join(","), "1,false,false")
paused = true
startGuarded("other", func() end)
check("a program that starts is not stopped", paused, false)
inMenu = true
deltaTime = 0
check("a notice lasts a few seconds", (showNotice("saved") or noticeUntil) - elapsedTime, NOTICE_SECONDS)
check("and says what", notice, "saved")

## ── Snapshots ────────────────────────────────────────────────────────────────────────────────────────────────────────────────
quickForget()           ## the store of the run before
kept = 0
restores = 0
global followed = 0
onRestored = func() followed += 1 end
check("another key is not for the snapshots", machineKey("a"), false)
inMenu = false
check("nor for the shell while a program runs", shellKey("a", ["tab"]), false)
touchSeen = false
check("F9 with nothing kept is taken", machineKey("f9"), true)
check("and says so", notice, "no snapshot yet - F8 takes one")
check("and the program is told nothing", followed, 0)
check("F8 is taken", machineKey("f8"), true)
check("it keeps the machine", kept, 1)
check("and says it", notice, "snapshot kept - F9 goes back to it")
check("F9 goes back", shellKey("f9", ["tab"]), true)
inMenu = true
check("and says it too", notice, "back to the snapshot")
check("and the program is told once the machine is back", [restores, followed].join(","), "1,1")
touchSeen = false
machineKey("f8")
check("on a keyboard the notice names the keys", notice, "snapshot kept - F9 goes back to it")
touchSeen = true
machineKey("f8")
check("on a touch screen it names the buttons", notice, "snapshot kept - LOAD goes back to it")
quickForget()
machineKey("f9")
check("and so does the refusal", notice, "no snapshot yet - SAVE takes one")
check("the SAVE button keeps a snapshot", shellButton("SAVE", 1), true)
check("a key of the host is no button", shellButton("F8", 1), false)
touchSeen = false

## ── A line that is a setting ─────────────────────────────────────────────────────────────────────────────────────────────────
var programs = entries
var level = 1
entries = [["Level: 1", "", SETTINGS_GROUP, func(step)
    level += step
    return "Level: {level}"
end]]
inMenu = true
changedAt = -1
started = []
x, y, w, h = choiceRect(1, choiceGroups(entries))
elapsedTime += 1
tapAt(x + 5, y + 5)
settle()
check("a tap changes it, once, and its line says so", entries[1][1], "Level: 2")
menuKey("right", ["m"])
menuKey("left", ["m"])
menuKey("left", ["m"])
keyOf("return", ["m"])
check("left and right go either way, return goes to the next", entries[1][1], "Level: 2")
check("and it starts nothing", [#started, choosing()].join(","), "0,true")
entries = programs
changedAt = -1

## ── Starting an entry goes on from its last snapshot ───────────────────────────────────────────────────────────────────────
inMenu = true
notice = ""
quickForget()
startEntry(1)
check("a program without a snapshot begins at power-on", notice, "")
inMenu = true
quickSave()
startEntry(1)
check("one with a snapshot goes back to it", notice, "back to the snapshot")
inMenu = true

global newer = false
gameSaved = func() return true end
snapshotOutdated = func() return newer end
restores = 0
startEntry(1)
check("a game with a snapshot and a save of its own asks which to go on from", question.title, "GO ON FROM?")
check("and waits, with neither menu nor machine", [playing(), choosing(), restores].join(","), "false,false,0")
check("the snapshot stands out when it is the later", question.chosen, 1)
check("return takes it", keyOf("return", ["tab"]) and restores, 1)
check("and the machine runs", playing(), true)
newer = true
inMenu = true
startEntry(1)
check("the game's save stands out when it is the later", question.chosen, 2)
keyOf("return", ["tab"])
check("and the snapshot is left alone", [playing(), restores].join(","), "true,1")
check("which the notice says", notice, "from the game's save - F9 for the snapshot")
inMenu = true
startEntry(1)
shellKey("up", ["tab"])
keyOf("return", ["tab"])
check("the other line can be chosen", restores, 2)
inMenu = true
startEntry(1)
shellKey("escape", ["tab"])
check("escape goes back to the menu", [choosing(), question == nil, restores].join(","), "true,true,2")
quickForget()
startEntry(1)
check("a game with only its own save asks nothing", playing(), true)

## ── Where the program was left ──────────────────────────────────────────────────────────────────
quickSave()
var mine = quick
inMenu = false
shellButton("MENU", 1)
check("the menu keeps the place, and not in the player's snapshot", [inMenu, quickLeft.n > mine.n, quick == mine].join(","), "true,true,true")
var place = quickLeft
keepPlace()
check("nothing is kept on the menu", quickLeft == place, true)
startEntry(1)
check("the game's own save or the place", question.labels[1], "Where you left off")
shellKey("escape", ["tab"])
check("leaving that question keeps nothing: the machine was just powered on", [inMenu, quickLeft == place].join(","), "true,true")
gameSaved = nil
snapshotOutdated = nil
startEntry(1)
check("the program goes on from its place", notice, "where you left off")
goBackToSnapshot()
check("and F9 still goes to the player's snapshot", notice, "back to the snapshot")
var keptBefore = kept
elapsedTime += LEFT_SECONDS - 1
runMachine(10)
check("the place is not kept at each image", kept, keptBefore)
elapsedTime += 1
runMachine(10)
runMachine(10)
check("but every LEFT_SECONDS, once", kept, keptBefore + 1)
askRestart()
check("asking to start over keeps it, the application may be left there", kept, keptBefore + 2)
answerQuestion(2)
check("starting over forgets it, and not the player's snapshot", [hasLeft(), hasQuick()].join(","), "false,true")
elapsedTime += LEFT_SECONDS
fail = true
runMachine(10)
check("a machine that broke is not kept", hasLeft(), false)
fail = false
problem = nil
quickForget()
inMenu = false

## ── Starting over ──────────────────────────────────────────────────────────────────────────────
quickSave()
restores = 0
started = []
choice = 3
check("F10 is taken", shellKey("f10", ["tab"]), true)
check("it asks before anything is lost", [question.title, playing(), #started].join(","), "START OVER?,false,0")
check("and no is the line that stands out", question.chosen, 1)
check("a key of the machine does not reach it, nor does the one of the menu", shellKey("a", ["tab"]) and shellKey("tab", ["tab"]) and question <> nil, true)
keyOf("return", ["tab"])
check("no goes on as if nothing had been asked", [playing(), #started].join(","), "true,0")
machineKey("f10")
shellKey("down", ["tab"])
down = {left: true}
keyboard = fakeKeyboard(func() return down end)
keyOf("return", ["tab"])
check("yes powers the same entry on", started.join(","), "3")
check("and does not go back to the snapshot", [restores, notice].join(","), "0,started over")
check("a key that is down as the question goes is not the machine's yet", hostKeyHeld("left"), false)
keyboard = nil
machineKey("f10")
shellKey("escape", ["tab"])
check("escape is no", [playing(), #started].join(","), "true,1")
replaceEntries([["New", "", ""], ["A", "", ""], ["B", "", ""], ["C", "", ""]])
check("a list that grew above the line leaves the menu on it", entries[choice][1], "C")
replaceEntries([["New", "", ""], ["A", "", ""]])
check("a line the new list has no more is kept at its end", [#entries, choice, entries[choice][1]].join(","), "3,3,C")

## The order of the menu: the programs that have a snapshot first in their group, the latest first, then by name.
func order()
    return entries.map(func(entry) return entry[1] end).join(",")
end
data.set(DATES_KEY, {old: 100, new: 200.5, wrong: "x", BASIC: 900})
openMenu(func() return [["BASIC", "", ""], ["Zoo", "zoo", "Demos"], ["Old", "old", "Demos"], ["zebra", "z", "Games"], ["Wrong", "wrong", "Games"], ["New", "new", "Games"], ["Apple", "a", "Games"],
    ["Saved 2", "", "Saved"], ["Saved 1", "", "Saved"], ["Level", "", SETTINGS_GROUP]] end)
check("the lines of the menu are in their order", order(), "BASIC,Old,Zoo,New,Apple,Wrong,zebra,Saved 2,Saved 1,Level")
choice = 7
problem = nil
question = nil
inMenu = false
quickOpen("z")
backToMenu()
check("a program that is left comes first, and the menu stays on it", order() + " " + entries[choice][1], "BASIC,Old,Zoo,zebra,New,Apple,Wrong,Saved 2,Saved 1,Level zebra")
quickForget()
listAgain()
check("until its snapshots are forgotten", order(), "BASIC,Old,Zoo,New,Apple,Wrong,zebra,Saved 2,Saved 1,Level")
choice = 7
global forgotten = []
menuForgets.push(func(entry)
    forgotten.push(entry[1])
    data.set(DATES_KEY, {})
end)
data.set(DATES_KEY, {z: 300})
listAgain()
keyOf("delete", ["tab"])
check("the delete key forgets what the line keeps, and the menu stays on it", forgotten.join(",") + " " + order() + " " + entries[choice][1],
    "zebra BASIC,Old,Zoo,Apple,New,Wrong,zebra,Saved 2,Saved 1,Level zebra")
menuForgets = []
snapshotNames = func(key) return [key, key + " big"] end
data.set(DATES_KEY, {new: 200, "a big": 300})
listAgain()
check("a program that has several names has the date of the latest", order(), "BASIC,Old,Zoo,Apple,New,Wrong,zebra,Saved 2,Saved 1,Level")
data.delete(DATES_KEY)
listEntries = nil
entries = [["A", "", ""], ["B", "", ""], ["C", "", ""]]
choice = 3
inMenu = false

started = []
check("RESET is a button of the shell", shellButton("RESET", 1) and question <> nil, true)
var ax, ay, aw, ah = choiceRect(2, nil)
tapAt(ax + 5, ay + 5)
check("the tap that asked does not answer", question <> nil, true)
tapAt(1, 1)
check("a tap beside the lines answers nothing", question <> nil, true)
tapAt(ax + 5, ay + 5)
check("one on yes starts over", started.join(","), "3")
check("and the question is gone", playing(), true)
quickForget()
inMenu = true

## ── The buttons of the screen ────────────────────────────────────────────────────────────────────────────────────────────────
check("a button that is not the shell's is left to the program", shellButton("KBD", 1), false)
check("and so is no button at all", shellButton(nil, 1), false)
var before = kept
check("SAVE is the shell's", shellButton("SAVE", 1), true)
check("it keeps the machine", kept, before + 1)
check("a finger that also comes as a click is still on it", shellButton("SAVE", 1), true)
check("and does not keep a second snapshot", kept, before + 1)
check("LOAD is the shell's", shellButton("LOAD", 1), true)
check("it goes back", notice, "back to the snapshot")
inMenu = false
check("MENU is the shell's", shellButton("MENU", 1), true)
check("it brings the menu up", inMenu, true)

## ── The game controller ──────────────────────────────────────────────────────────────────────────────────────────────────────
updateMachine(0)
check("on the menu the controller has the keys of the menu", [gamepad.keys.a, gamepad.keys.b, gamepad.keys.l1].join(","), "return,escape,nil")
inMenu = false
paused = true
updateMachine(0)
check("while the machine runs, only those of the shell", [gamepad.keys.a, gamepad.keys.up, gamepad.keys.l1].join(","), "nil,nil,tab")
paused = false
inMenu = true

entries = [["A", "", ""], ["B", "", ""], ["C", "", ""]]
choice = 1
down = {down: true}
keyboard = fakeKeyboard(func() return down end)
repeatTick()
elapsedTime += REPEAT_AFTER / 2
repeatTick()
check("a key that is held does not repeat at once", choice, 1)
elapsedTime += REPEAT_AFTER
repeatTick()
repeatTick()
check("then it goes down the menu", choice, 2)
elapsedTime += REPEAT_EVERY
repeatTick()
elapsedTime += REPEAT_EVERY
repeatTick()
check("to its end", choice, 3)
keyboard = nil

## ── The photograph behind the menu ───────────────────────────────────────────────────────────────────────────────────────────
check("no photograph is loaded until there is a window", menuBackdrop, nil)
check("and then there is nothing to draw", drawBackdrop(), nil)

print("emushell: ALL GREEN")
