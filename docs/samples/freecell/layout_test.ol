## Where everything is on the table of FreeCell (docs/samples/freecell/layout.ol), on the areas it is played in.

import "layout.ol"
import "../lib/cardlayout_testlib.ol"

for area in TEST_AREAS do
    checkCardLayout(freecellLayout(area[1], area[2]), area[1], area[2], CELLS + GOALS + COLUMNS, CELLS + GOALS + 1, ROWS_SHOWN)
end

var phone = freecellLayout(390, 844)
assert(phone.spots[1].y == phone.spots[8].y and phone.spots[9].y > phone.spots[1].y and phone.w >= 42, "a phone that stands has the cells above the columns")
var lying = freecellLayout(844, 390)
assert(lying.spots[1].x == lying.spots[4].x and lying.spots[9].y == lying.spots[1].y and lying.w >= 50, "one that lies has them beside")

print("freecell layout: ALL GREEN")
