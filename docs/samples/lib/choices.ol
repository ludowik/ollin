## A column of buttons to choose one from: a title, one button a choice, and a hint at the foot when there is one to give. What an emulator shows to pick its
## cartridge or its program. The buttons stand in the upper part of the area, as wide as it allows up to 420, and are laid out again whatever
## the size of the area is. The program keeps the choice and the list; this file draws them and says which button a point falls on.

import "gamekit.ol"
import "area.ol"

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

## How the buttons of a grouped list are laid out: where the first begins (always at LIST_AT) and how much each pitch, height and title room is scaled. A long
## list is squeezed so that it ends above the hint instead of running off the area, as much as that needs (down to 0.3, below which a button is too small to be
## a button), so that every line can be touched even on a phone held sideways. A list with no groups is not squeezed (its length is not known here).
const SQUEEZE_LEAST = 0.3

func choiceLayout(groups)
    var top = H * LIST_AT
    var scale = 1
    if groups <> nil then
        var need = #groups * 68
        for k = 1, #groups do
            if startsGroup(k, groups) then
                need += GROUP_ROOM
            end
        end
        var floor = H - 50
        if top + need > floor then
            scale = math.max(SQUEEZE_LEAST, (floor - top) / need)
        end
    end
    return top, scale
end

func choiceRect(i, groups)
    var w = math.min(W - 40, 420)
    var room = 0
    if groups <> nil then
        for k = 1, i do
            if startsGroup(k, groups) then
                room += GROUP_ROOM
            end
        end
    end
    var top, scale = choiceLayout(groups)
    return (W - w) / 2, top + ((i - 1) * 68 + room) * scale, w, 54 * scale
end

## The button a point is on, among `count`, or nil.
func choiceAt(x, y, count, groups)
    for i = 1, count do
        if inRect(x, y, rectOf(choiceRect(i, groups))) then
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

## The group of every entry: its third element, or "" for an entry that has only a label and a file.
func choiceGroups(entries)
    var groups = []
    for entry in entries do
        groups.push(#entry >= 3 and entry[3] or "")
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

## How much the buttons are squeezed, for the size of their text.
func scaleOf(groups)
    var top, scale = choiceLayout(groups)
    return scale
end

## `labels` are the texts of the buttons and `chosen` the one that stands out; `hint` is a line at the foot for what is not obvious, or nil for none.
func drawChoices(title, labels, chosen, hint, groups)
    label(title, CX, H * TITLE_AT, 32, palette.WHITE, "center")
    for i = 1, #labels do
        var x, y, w, h = choiceRect(i, groups)
        if startsGroup(i, groups) then
            var top, scale = choiceLayout(groups)
            label(groups[i], x + 4, y - GROUP_ROOM * scale / 2, 14, Color(0.5), "left")
        end
        var on = i == chosen
        gfx.strokeSize(2)
        gfx.fill(on and Color(0.22) or Color(0.08))
        gfx.stroke(on and palette.WHITE or Color(0.5))
        gfx.rect(x, y, w, h, 12)
        gfx.noStroke()
        var size = math.clamp(40 * scaleOf(groups), 12, 22)
        label(labels[i], x + w / 2, y + h / 2, size, on and palette.WHITE or Color(0.75), "center")
    end
    if hint <> nil then
        label(hint, CX, H - 24, 13, Color(1, 0.5), "center")
    end
end
