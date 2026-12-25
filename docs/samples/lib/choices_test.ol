## The buttons of a choice (docs/samples/lib/choices.ol): where they are, and which one a point is on.

import "choices.ol"
import "emu_testlib.ol"

## The area, as a program that has a window would find it.
W = 480
H = 640
CX = 240

var x, y, w, h = choiceRect(1)
check("a button is as wide as the area allows, up to 420", w, math.min(W - 40, 420))
check("and is centred", x, (W - w) / 2)
var x2, y2, w2, h2 = choiceRect(2)
check("the second is below the first", y2 > y + h, true)
check("a point inside the first is on the first", choiceAt(x + 5, y + 5, 3), 1)
check("a point inside the second is on the second", choiceAt(x2 + w2 / 2, y2 + h2 / 2, 3), 2)
check("between two buttons it is on none", choiceAt(x + 5, y + h + 3, 3), nil)
check("a button past the list is not offered", choiceAt(x2 + 5, y2 + 5, 1), nil)
check("outside the column it is on none", choiceAt(1, 1, 3), nil)

check("up goes to the line above", moveChoice("up", 3, 4), 2)
check("and stops at the first", moveChoice("up", 1, 4), 1)
check("down goes to the line below", moveChoice("down", 2, 4), 3)
check("and stops at the last", moveChoice("down", 4, 4), 4)
check("another key moves nothing", moveChoice("return", 2, 4), nil)

var groups = ["", "Demos", "Demos", "Games"]
var gx, gy, gw, gh = choiceRect(1, groups)
check("the first button, without a group, is where it is without groups", gy, y)
var gx2, gy2, gw2, gh2 = choiceRect(2, groups)
check("the first of a group is lower by the room of its title", gy2, y2 + GROUP_ROOM)
var gx3, gy3, gw3, gh3 = choiceRect(3, groups)
check("the second of it has no title of its own", gy3 - gy2, 68)
var gx4, gy4, gw4, gh4 = choiceRect(4, groups)
check("the next group has its title", gy4 - gy3, 68 + GROUP_ROOM)
check("a title begins the group and no other line", startsGroup(1, groups) == false and startsGroup(2, groups) and startsGroup(3, groups) == false and startsGroup(4, groups), true)
check("a point is found on the buttons as laid out with groups", choiceAt(gx4 + 5, gy4 + 5, 4, groups), 4)
check("a point on the title is on no button", choiceAt(gx2 + 5, gy2 - 5, 4, groups), nil)
check("the groups of a list are the third element of its entries, blank for none", choiceGroups([["A", ""], ["B", "f", "G"]]).join(","), ",G")

var entries = [["A", ""], ["B", "choices_test.ol"], ["C", "no_such_file.bin"]]
check("the labels of the entries", choiceLabels(entries).join(","), "A,B,C")
check("an entry that needs no file has no bytes", entryFile(["BASIC", ""]), nil)
check("an entry is offered when it needs no file or its file is there", choiceLabels(availableEntries(entries)).join(","), "A,B")

## A long list in groups does not run off the area: it is squeezed so that its last button ends above the hint, and the buttons never overlap.
var longGroups = ["", "P", "P", "P", "G", "G", "O"]
W = 480
H = 800
var lx, ly, lw, lh = choiceRect(7, longGroups)
check("the last button of a long list ends above the hint", ly + lh <= H - 50 + 0.001, true)
var fx, fy, fw, fh = choiceRect(1, longGroups)
var sx, sy, sw, sh = choiceRect(2, longGroups)
check("and the buttons do not overlap", sy >= fy + fh, true)
H = 1400
var tx, ty, tw, th = choiceRect(1, longGroups)
check("in a tall area the list is not squeezed", th, 54)
var ux, uy = choiceRect(9, nil)
check("an ungrouped list keeps its places, whatever its length", uy, H * LIST_AT + 8 * 68)
var vx, vy = choiceRect(1, ["", "G"])
check("the first button always begins at the same height, whatever the list", vy == ty and vy == H * LIST_AT, true)
H = 800
var wx, wy = choiceRect(1, longGroups)
check("as a part of the height of the area", wy, 800 * LIST_AT)

## A phone held sideways: nine lines in three groups in 390 pixels. Every button stays on the screen, and the first starts under the title.
W = 844
H = 390
CX = 422
var phoneGroups = ["", "Demos", "Demos", "Demos", "Games", "Games", "Games", "Games", "Options"]
var pfx, pfy, pfw, pfh = choiceRect(1, phoneGroups)
check("the first button starts under the title", pfy >= H * TITLE_AT + 16 + 8, true)
var plx, ply, plw, plh = choiceRect(9, phoneGroups)
check("the last button of nine ends on the screen", ply + plh <= H, true)
check("and above the hint", ply + plh <= H - 50 + 0.001, true)
var pmx, pmy, pmw, pmh = choiceRect(5, phoneGroups)
check("every button can be touched where it is drawn", choiceAt(pmx + pmw / 2, pmy + pmh / 2, 9, phoneGroups), 5)
check("a squeezed button is still as high as a line of text", pmh >= 14, true)

## A list of more than SCROLL_FROM lines is not squeezed: it keeps its size and scrolls, and only the buttons that fit in view are shown.
W = 480
H = 800
CX = 240
var many = []
for i = 1, 100 do
    many.push(i <= 50 and "First" or "Second")
end
check("a long list is not squeezed", scaleOf(many), 1)
choiceScroll = 0
var mx, my, mw, mh = choiceRect(1, many)
check("it begins at the top of the list, under the title of its first group", my, H * LIST_AT + GROUP_ROOM)
check("with its size", mh, 54)
check("the first button is in view", choiceVisible(1, many), true)
check("the hundredth is not", choiceVisible(100, many), false)
var hx, hy, hw, hh = choiceRect(100, many)
check("a button out of view is not touched", choiceAt(hx + 5, hy + 5, 100, many), nil)
var most = choiceMaxScroll(many)
check("it can go up by what does not fit", most, choiceNeed(many) - (H - 50 - H * LIST_AT))
choiceScrollBy(100000, many)
check("a scroll goes no further than that", choiceScroll, most)
check("the last button is then in view", choiceVisible(100, many), true)
check("and the first is not", choiceVisible(1, many), false)
var lx2, ly2, lw2, lh2 = choiceRect(100, many)
check("the last button ends above the foot", ly2 + lh2 <= H - 50 + 0.001, true)
choiceScrollBy(-100000, many)
check("a scroll back goes no further than the top", choiceScroll, 0)
choiceReveal(60, many)
check("a button brought into view is in view", choiceVisible(60, many), true)
check("and the one asked for is the one revealed", choiceRevealed, 60)
var before = choiceScroll
choiceReveal(60, many)
check("revealing what is in view moves nothing", choiceScroll, before)
choiceReveal(1, many)
check("going back up brings the first back", choiceVisible(1, many), true)
check("a list with no groups is not scrolled", choiceMaxScroll(nil), 0)
choiceScroll = 0

print("choices: ALL GREEN")
