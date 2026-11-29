## The page of rules that a game shows in place of its title (connect4, backgammon): a heading, paragraphs cut into lines at the largest
## size that fits, and a line that says how to leave. The game keeps its own `helpPage.open`: it opens the page from a button of the title,
## draws it with drawHelpPage instead of the title, and closes it on any press or key. The paragraphs are an array of texts in the language
## of the moment (tr). Needs the engine to cut and draw the lines. Imported with "../lib/helppage.ol".

import "draw.ol"
import "gamekit.ol"
import "i18n.ol"

const HELP_SIZE = 17            ## the size of the text when it all fits, and the one it shrinks from
const HELP_LEAST = 11           ## below this a text is not read: the paragraphs are written to fit above it
const HELP_SPACING = 1.35       ## a line is this many times as high as its text

global helpPage = {open: false, lang: "", width: 0, height: 0, size: HELP_SIZE, lines: []}

func openHelp()
    helpPage.open = true
end

func closeHelp()
    helpPage.open = false
end

## The paragraphs in lines at the largest size, `HELP_SIZE` at most, for which they are no higher than `height`; the work is kept while the
## language and the room stay what they were.
func fitHelp(paragraphs, width, height)
    var page = helpPage
    if page.lang == i18n.lang and page.width == width and page.height == height then
        return page
    end
    var size = HELP_SIZE
    var lines = wrapParagraphs(paragraphs, size, width)
    while #lines * size * HELP_SPACING > height and size > HELP_LEAST do
        size *= 0.94
        lines = wrapParagraphs(paragraphs, size, width)
    end
    page.lang = i18n.lang
    page.width = width
    page.height = height
    page.size = size
    page.lines = lines
    return page
end

## The page: `lay` has the rectangle of the text `text`, and the middles `headingY` and `hintY` of the heading and of the line at the foot;
## `look` has the colours `ink` and `muted`.
func drawHelpPage(lay, heading, paragraphs, hint, look)
    var mid = lay.text.x + lay.text.w / 2
    label(heading, mid, lay.headingY, 26, look.ink, "center")
    var page = fitHelp(paragraphs, lay.text.w, lay.text.h)
    var step = page.size * HELP_SPACING
    for i, line in page.lines do
        if line <> "" then
            label(line, lay.text.x, lay.text.y + (i - 0.5) * step, page.size, look.ink, "left")
        end
    end
    label(hint, mid, lay.hintY, 15, look.muted, "center")
end
