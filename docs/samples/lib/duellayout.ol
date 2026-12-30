## Where the title and the common parts of the screen of a game are, for the games of lib/duel.ol, with no drawing: the playing field is VIEW_W pixels wide and as tall as the
## shape of the area asks, and what is on it is laid out from the middle outwards, so that a tall phone screen and a wide one both look right.

import "area.ol"
import "helppage.ol"

const MODES = ["solo", "duo", "watch"]      ## who plays (see `playMode` in duel.ol), in the order of their buttons
const VIEW_W = 400
const VIEW_MAX = 800
const TITLE_H = 662             ## the title, the tallest of the screens
const SIDE = 10                 ## the grid and the buttons go to this far from the edges of the field
const FULL_W = VIEW_W - 2 * SIDE
const HEADER_H = 64
const STATUS_H = 36
const BUTTON_H = 52
const GAP = 10
const LANGUAGE_W = 176          ## the row of language buttons, with the button of the rules to the right of it
const MARGIN = 24
const MODE_ROW = BUTTON_H + GAP ## the row of the buttons that choose who plays
const MARK_W = 48               ## the room of the piece that says whose level a row is, when each side has its own

## The height of the field for an area of w x h pixels: as tall as its shape asks, within bounds.
func fieldHeight(w, h)
    return fitHeight(VIEW_W, w, h, TITLE_H, VIEW_MAX)
end

## The height that the screen of a game takes, the board being `boardH` high.
func playHeight(boardH)
    return HEADER_H + GAP + boardH + GAP + STATUS_H + GAP + BUTTON_H + MARGIN
end

## The screen of a game, in a field `viewH` tall: the header, the room of the board from `boardTop`, the line that says what is going on, and two buttons under it.
func playFrame(viewH, boardH)
    var y = (viewH - playHeight(boardH)) // 2
    var lay = {headerY: y, boardTop: y + HEADER_H + GAP}
    y = lay.boardTop + boardH + GAP
    lay.statusY = y + STATUS_H / 2
    y += STATUS_H + GAP
    var pair = rowOf(SIDE, y, FULL_W, BUTTON_H, 2, GAP)
    lay.left = pair[1]
    lay.right = pair[2]
    return lay
end

## The screen before a game: the title, a button for each of `levelCount` levels, who plays first, a button for each of `languageCount` languages with the button of the rules
## beside them, the scores of the level shown, and the buttons. `hasSave` says whether there is a game to go on with, which then has a button of its own above the one for a new
## game. Three buttons choose who plays, which `mode` tells. When the computer plays both sides ("watch"), a second row of levels
## takes the place of who plays first, each row having the piece of its side before it (`marks`), and a note that of the scores. Two people ("duo") have neither level nor scores: a note is there instead,
## and the buttons that begin a game come up under it.
func titleLayout(viewH, levelCount, languageCount, hasSave, mode)
    var top = (viewH - TITLE_H) // 2
    var x = SIDE
    var w = FULL_W
    var lay = {titleY: top + 78, subtitleY: top + 124}
    lay.modes = rowOf(x, top + 168, w, BUTTON_H, #MODES, GAP)
    top += MODE_ROW
    lay.languages = rowOf(x, top + 298, LANGUAGE_W, 40, languageCount, GAP)
    lay.help = rectOf(x + LANGUAGE_W + GAP, top + 298, w - LANGUAGE_W - GAP, 40)
    if mode == "duo" then
        lay.note = rectOf(x, top + 168, w, 122)
        top -= 126
    elseif mode == "watch" then
        lay.levels = rowOf(x + MARK_W, top + 168, w - MARK_W, 56, levelCount, GAP)
        lay.rivals = rowOf(x + MARK_W, top + 238, w - MARK_W, BUTTON_H, levelCount, GAP)
        lay.marks = [{x: x + MARK_W / 2, y: top + 196}, {x: x + MARK_W / 2, y: top + 238 + BUTTON_H / 2}]
        lay.note = rectOf(x, top + 346, w, 112)
    else
        lay.levels = rowOf(x, top + 168, w, 56, levelCount, GAP)
        lay.first = rectOf(x, top + 238, w, BUTTON_H)
        lay.scores = rectOf(x, top + 346, w, 112)
    end
    if hasSave then
        lay.cont = rectOf(x, top + 472, w, 56)
        lay.start = rectOf(x, top + 536, w, 56)
    else
        lay.start = rectOf(x, top + 480, w, 64)
    end
    return lay
end

## The page of rules in a field `viewH` tall: its text is as wide as the field inside the margins.
func helpArea(viewH)
    return helpPageLayout(MARGIN, VIEW_W - 2 * MARGIN, viewH)
end
