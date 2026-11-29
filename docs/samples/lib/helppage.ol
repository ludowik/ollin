## The page of rules that a game shows in place of its title (connect4, backgammon): a heading, paragraphs cut into lines at the largest
## size that fits, and a line that says how to leave. It is drawn once and not on every frame (holdPicture). The game opens it from a button of the title (openHelp), draws it with drawHelpPage
## instead of the title while `helpOpen` is true, and closes it on any press or key (closeHelp). The words are the game's texts, under the
## keys "howTo" (the heading), "help" (an array of paragraphs) and "tapBack" (the line at the foot), in every language. Needs the engine to
## cut and draw the lines. Imported with "../lib/helppage.ol".

import "draw.ol"
import "gamekit.ol"
import "i18n.ol"
import "area.ol"

const HELP_SIZE = 17            ## the size of the text when it all fits, and the one it shrinks from
const HELP_LEAST = 11           ## below this a text is not read: the paragraphs are written to fit above it
const HELP_SHRINK = 0.94
const HELP_HEADING = 26
const HELP_HINT = 15
const HELP_HEADING_Y = 44       ## the middle of the heading
const HELP_TEXT_TOP = 84
const HELP_TEXT_BOTTOM = 64     ## the room left under the text, for the line at the foot
const HELP_HINT_Y = 34          ## how far above the bottom of the field the middle of that line is

global helpOpen = false
global helpFit = {lang: "", width: 0, height: 0, size: HELP_SIZE, lines: []}     ## the paragraphs of a language, cut for a room

## The page is a still picture: nothing on it changes until a touch or a key closes it, so it is drawn ONCE (noLoop, with the one draw it
## owes) and the engine goes on with the rest of the frame without calling draw(). A game that follows the size of the area asks for gfx.redraw()
## in window.resized: the picture is laid out for a size. Where there is no screen (the tests) there is nothing to hold.
func holdPicture(still)
    if gfx == nil then
        return
    end
    if still then
        gfx.noLoop()
        gfx.redraw()
    else
        gfx.loop()
    end
end

## `click`, the game's sound of a button, is played by both.
func openHelp(click)
    helpOpen = true
    holdPicture(true)
    playSound(click)
end

func closeHelp(click)
    helpOpen = false
    holdPicture(false)
    playSound(click)
end

## Where the page is in a field `viewH` tall: the text takes the width `w` from `x`. Gives the middle of the heading, the rectangle of the
## text and the middle of the line at the foot.
func helpPageLayout(x, w, viewH)
    return {headingY: HELP_HEADING_Y, text: rectOf(x, HELP_TEXT_TOP, w, viewH - HELP_TEXT_TOP - HELP_TEXT_BOTTOM),
        hintY: viewH - HELP_HINT_Y}
end

## The paragraphs of the language cut for a room `width` by `height`; the work is kept while the language and the room stay what they were.
func fitHelp(paragraphs, width, height)
    var page = helpFit
    if page.lang <> i18n.lang or page.width <> width or page.height <> height then
        var fit = fitParagraphs(paragraphs, HELP_SIZE, width, height, HELP_LEAST, HELP_SHRINK)
        page.lang = i18n.lang
        page.width = width
        page.height = height
        page.size = fit.size
        page.lines = fit.lines
    end
    return page
end

## The page laid out by `lay` (helpPageLayout), in the colours `ink` and `muted`.
func drawHelpPage(lay, ink, muted)
    var mid = lay.text.x + lay.text.w / 2
    label(tr("howTo"), mid, lay.headingY, HELP_HEADING, ink, "center")
    var page = fitHelp(tr("help"), lay.text.w, lay.text.h)
    var step = page.size * LINE_SPACING
    gfx.push()
    gfx.fontSize(page.size)
    gfx.textMode("left", "center")
    gfx.stroke(ink)
    for i, line in page.lines do
        if line <> "" then
            gfx.text(line, lay.text.x, lay.text.y + (i - 0.5) * step)
        end
    end
    gfx.pop()
    label(tr("tapBack"), mid, lay.hintY, HELP_HINT, muted, "center")
end
