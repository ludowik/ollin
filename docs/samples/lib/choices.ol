## A column of buttons to choose one from: a title, a line under it, one button a choice, a hint at the foot. What an emulator shows to pick its
## cartridge or its program. The buttons stand in the upper part of the area, as wide as it allows up to 420, and are laid out again whatever
## the size of the area is. The program keeps the choice and the list; this file draws them and says which button a point falls on.

import "gamekit.ol"
import "area.ol"

func choiceRect(i)
    var w = math.min(W - 40, 420)
    return (W - w) / 2, H * 0.32 + (i - 1) * 68, w, 54
end

## The button a point is on, among `count`, or nil.
func choiceAt(x, y, count)
    for i = 1, count do
        if inRect(x, y, rectOf(choiceRect(i))) then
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

## `labels` are the texts of the buttons and `chosen` the one that stands out.
func drawChoices(title, subtitle, labels, chosen, hint)
    label(title, CX, H * 0.14, 32, palette.WHITE, "center")
    label(subtitle, CX, H * 0.14 + 40, 16, palette.GRAY, "center")
    for i = 1, #labels do
        var x, y, w, h = choiceRect(i)
        var on = i == chosen
        gfx.strokeSize(2)
        gfx.fill(on and Color(0.22) or Color(0.08))
        gfx.stroke(on and palette.WHITE or Color(0.5))
        gfx.rect(x, y, w, h, 12)
        gfx.noStroke()
        label(labels[i], x + w / 2, y + h / 2, 22, on and palette.WHITE or Color(0.75), "center")
    end
    label(hint, CX, H - 24, 13, Color(1, 0.5), "center")
end
