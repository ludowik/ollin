## The page of rules that connect4 and backgammon share (docs/samples/lib/helppage.ol), as far as it can be tried without a screen: where
## its parts are, and the flag that says it is open. The cutting of the paragraphs into lines needs the engine's fonts.

import "helppage.ol"

for viewH in [600, 720, 880] do
    var lay = helpPageLayout(24, 352, viewH)
    assert(lay.text.x == 24 and lay.text.w == 352, "{viewH}: the text is where it was asked")
    assert(lay.headingY < lay.text.y and lay.text.y + lay.text.h < lay.hintY and lay.hintY < viewH, "{viewH}: heading, text and hint in order, in the field")
    assert(lay.text.h == viewH - HELP_TEXT_TOP - HELP_TEXT_BOTTOM, "{viewH}: the text takes what the heading and the foot leave")
end

assert(not helpOpen, "the page starts closed")
openHelp(nil)
assert(helpOpen, "opened, with no sound built")
closeHelp(nil)
assert(not helpOpen, "and closed")
print("helppage ok")
