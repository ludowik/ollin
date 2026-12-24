## Where everything is on the table of Klondike (docs/samples/klondike/layout.ol), on the areas it is played in.

import "layout.ol"
import "../lib/cardlayout_testlib.ol"

for area in TEST_AREAS do
    checkCardLayout(klondikeLayout(area[1], area[2]), area[1], area[2], STOCKS + GOALS + COLUMNS, STOCKS + GOALS + 1, ROWS_SHOWN)
end

var phone = klondikeLayout(390, 844)
assert(phone.spots[1].x == phone.spots[7].x and phone.spots[2].x == phone.spots[8].x, "a phone that stands has the stock and the waste above the first two columns")
assert(phone.spots[3].x == phone.spots[10].x and phone.spots[6].x == phone.spots[13].x, "and the goals above the last four")
var lying = klondikeLayout(844, 390)
assert(lying.spots[1].x == lying.spots[2].x and lying.spots[2].x < lying.spots[7].x, "one that lies has the stock and the waste on the left")
assert(lying.spots[3].x == lying.spots[6].x and lying.spots[6].x > lying.spots[13].x and lying.spots[3].y == lying.spots[1].y, "and the goals on the right")

print("klondike layout: ALL GREEN")
