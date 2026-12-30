## A column of buttons to choose one from: a title, one button a choice, and a hint at the foot when there is one to give. What an emulator shows to pick its
## cartridge or its program. The buttons stand in the upper part of the area, as wide as it allows up to 420, and are laid out again whatever
## the size of the area is. The program keeps the choice and the list; this file draws them and says which button a point falls on.

import "gamekit.ol"
import "area.ol"
import "draw.ol"

## A list may be split in groups, each with a title over its first button: `groups` has the group of every entry ("" for none), and the lines
## after a title are lower by the room of that title. Without `groups` (nil) there is no title; the programs pass `choiceGroups(entries)`, which is never nil.
const GROUP_ROOM = 30

## Whether the button `i` begins a group, which then has a title over it.
func startsGroup(i, groups)
    return groups <> nil and groups[i] <> "" and (i == 1 or groups[i] <> groups[i - 1])
end

## Where the title stands and where the first button begins, as parts of the height of the area: the same for every list, so that the buttons of one program
## begin where those of another do and a menu does not move when a line is added.
const TITLE_AT = 0.08
const LIST_AT = 0.2

## The title is lower on an upright area so low that the bar of the page would cover it.
func choiceTitleY()
    return if isLandscape() then H * TITLE_AT else math.max(H * TITLE_AT, uprightTop() + 24)
end

## Every button has the same height, in every list. A grouped list that is too long for the area scrolls (`choiceScroll`): it runs off the bottom edge, which cuts a
## button in two and so tells that there is more, and a button that would reach into the title is not shown. A list with no groups does not scroll (its length is not known here).
const BUTTON_H = 54
const BUTTON_PITCH = 68

global choiceScroll = 0         ## how far a list that scrolls has gone up, in pixels
global choiceRevealed = 0       ## the line that was last brought into view, so that a scroll by hand is not undone by the next frame

## The room taken by the titles of the groups up to each line, worked out once for a list (the one the caller hands over again and again, a frame after a frame, is
## the same array until it builds another): a line asks for its place on every frame, and counting the titles before it each time made a list of n lines cost n².
global choiceRoomFor = nil
global choiceRooms = []         ## the room of the titles up to line i

func choiceMeasure(groups)
    if choiceRoomFor == groups and #choiceRooms == #groups then
        return
    end
    choiceRoomFor = groups
    choiceRooms = []
    var room = 0
    for k = 1, #groups do
        if startsGroup(k, groups) then
            room += GROUP_ROOM
        end
        choiceRooms.push(room)
    end
end

## The room the whole list takes.
func choiceNeed(groups)
    choiceMeasure(groups)
    return #groups * BUTTON_PITCH + (if #groups > 0 then choiceRooms[#groups] else 0)
end

## Where the last button ends at the lowest, above the hint.
func choiceFloor()
    return H - 50
end

## Where the list begins: always at the same height, whatever the number of buttons.
func choiceTop()
    return H * LIST_AT
end

## How far a list that scrolls can go up: what does not fit.
func choiceMaxScroll(groups)
    if groups == nil then
        return 0
    end
    return math.max(0, choiceNeed(groups) - (choiceFloor() - choiceTop()))
end

func choiceScrolls(groups)
    return choiceMaxScroll(groups) > 0
end

func choiceRect(i, groups)
    var w = math.min(W - 40, 420)
    var room = 0
    if groups <> nil then
        choiceMeasure(groups)
        room = choiceRooms[i]
    end
    var y = choiceTop() + (i - 1) * BUTTON_PITCH + room
    if choiceScrolls(groups) then
        y -= choiceScroll
    end
    return (W - w) / 2, y, w, BUTTON_H
end

## Whether button `i` is in view: always, unless the list scrolls and the button is under the title or past the bottom edge.
func choiceVisible(i, groups)
    if not choiceScrolls(groups) then
        return true
    end
    var x, y, w, h = choiceRect(i, groups)
    return y >= choiceTop() - GROUP_ROOM and y < H
end

## Moves a list that scrolls by `dy` pixels (a positive one goes down the list), within what it can.
func choiceScrollBy(dy, groups)
    choiceScroll = math.clamp(choiceScroll + dy, 0, choiceMaxScroll(groups))
end

## Brings button `i` into view, as little as it takes.
func choiceReveal(i, groups)
    if not choiceScrolls(groups) then
        return
    end
    var x, y, w, h = choiceRect(i, groups)
    var top = choiceTop()
    if y < top then
        choiceScrollBy(y - top - GROUP_ROOM, groups)
    elseif y + h > choiceFloor() then
        choiceScrollBy(y + h - choiceFloor(), groups)
    end
    choiceRevealed = i
end

## The button a point is on, among `count`, or nil.
func choiceAt(x, y, count, groups)
    for i = 1, count do
        if choiceVisible(i, groups) and inRect(x, y, rectOf(choiceRect(i, groups))) then
            return i
        end
    end
    return nil
end

## The entries of a list of [label, file] pairs that can be started: the ones whose file is there, or that need none (a file of "").
func availableEntries(list)
    var found = []
    for entry in list do
        if entry[2] == "" or file.exists(entry[2]) then
            found.push(entry)
        end
    end
    return found
end

const SETTINGS_GROUP = "Settings"        ## the title of the lines of the menu that start nothing and change something

func isSetting(entry)
    return entry[3] == SETTINGS_GROUP
end

## What is kept in the store for an entry goes under this name: its file, or its label when it has none. Two lines can share a label, never a file.
func entryKey(entry)
    return if entry[2] <> "" then entry[2] else entry[1]
end

## The bytes of the file of an entry, nil for one that needs none.
func entryFile(entry)
    return if entry[2] <> "" then file.read(entry[2]) else nil
end

## The group of every entry: its third element, or "" for an entry that has only a label and a file.
func choiceGroups(entries)
    var groups = []
    for entry in entries do
        groups.push(if #entry >= 3 then entry[3] else "")
    end
    return groups
end

## The labels of the entries, which are what `drawChoices` shows.
func choiceLabels(entries)
    var labels = []
    for entry in entries do
        labels.push(entry[1])
    end
    return labels
end

## The choice after a key of the menu among `count` buttons: up and down move it, and it stays within the list. nil for any other key.
func moveChoice(key, choice, count)
    if key == "up" then
        return math.max(1, choice - 1)
    elseif key == "down" then
        return math.min(count, choice + 1)
    end
    return nil
end

const BUTTON_ALPHA = 0.6        ## the picture behind the menu shows through the buttons, and the letters still have a contrast of 7 over its brightest part
const PRESS_IN = 3              ## how much smaller, on each side, a button is while it is pressed

## `labels` are the texts of the buttons, `chosen` the one that stands out and `pressed` the one that is held down (nil: none); `hint` is a line at the foot for what is not
## obvious, or nil for none.
func drawChoices(title, labels, chosen, hint, groups, pressed = nil)
    label(title, CX, choiceTitleY(), 32, palette.WHITE, "center")
    if choiceScrolls(groups) then
        choiceScrollBy(0, groups)
        if chosen <> choiceRevealed then
            choiceReveal(chosen, groups)
        end
    end
    for i = 1, #labels do
        if not choiceVisible(i, groups) then
            continue
        end
        var x, y, w, h = choiceRect(i, groups)
        if startsGroup(i, groups) then
            label(groups[i], x + 4, y - GROUP_ROOM / 2, 14, Color(0.8), "left")
        end
        var down = i == pressed
        var bright = i == chosen or down
        var inset = if down then PRESS_IN else 0
        gfx.strokeSize(2)
        gfx.fill(Color(if down then 0.42 elseif bright then 0.22 else 0.08, BUTTON_ALPHA))
        gfx.stroke(if bright then palette.WHITE else Color(0.5))
        gfx.rect(x + inset, y + inset, w - 2 * inset, h - 2 * inset, 12)
        gfx.noStroke()
        label(cutText(labels[i], 22, w - 24), x + w / 2, y + h / 2, 22, if bright then palette.WHITE else Color(0.85), "center")
    end
    var most = choiceMaxScroll(groups)
    if most > 0 then
        var top = choiceTop()
        var track = choiceFloor() - top
        var bar = track * track / choiceNeed(groups)
        gfx.fill(Color(0.35))
        gfx.rect(W - 8, top + (track - bar) * choiceScroll / most, 4, bar, 2)
    end
    if hint <> nil then
        labelOnGround(hint, CX, H - 24, 13, Color(1, 0.7), "center")            ## a button may be under it
    end
end
