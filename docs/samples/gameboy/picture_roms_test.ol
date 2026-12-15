## The picture chip against the ROMs written to test it: dmg-acid2 must be drawn exactly, and the Mealybug Tearoom tests, which change the registers of the chip in the
## middle of a line to the dot, are drawn as far as the chip's timing is right. For each of those the number of pixels that differ from what a DMG draws is held to what it
## is today (a bound, not a goal): it can only go down, and a change that makes a picture worse is seen.

import "machine.ol"
import "roms_testlib.ol"

check("dmg-acid2 is drawn exactly", pictureDiff("dmg-acid2", 60), 0)

## ROM, pixels that differ now.
const MEALYBUG = {
    "m2-win-en-toggle": 18060, "m3-bgp-change": 5084, "m3-bgp-change-sprites": 5736, "m3-lcdc-bg-en-change": 2686, "m3-lcdc-bg-map-change": 1082,
    "m3-lcdc-obj-en-change": 146, "m3-lcdc-obj-en-change-variant": 998, "m3-lcdc-obj-size-change": 310, "m3-lcdc-obj-size-change-scx": 190,
    "m3-lcdc-tile-sel-change": 1918, "m3-lcdc-tile-sel-win-change": 2308, "m3-lcdc-win-en-change-multiple": 8982, "m3-lcdc-win-en-change-multiple-wx": 6021,
    "m3-lcdc-win-map-change": 1588, "m3-obp0-change": 432, "m3-scx-high-5-bits": 84, "m3-scx-low-3-bits": 540, "m3-scy-change": 10634, "m3-window-timing": 1496,
    "m3-window-timing-wx-0": 1138, "m3-wx-4-change": 229, "m3-wx-4-change-sprites": 10, "m3-wx-5-change": 638, "m3-wx-6-change": 13799
}
for name, bound in MEALYBUG do
    var bad = pictureDiff("mealybug-{name}", 40)
    assert(bad <= bound, "mealybug {name}: {bad} pixels differ, more than the {bound} of the last measure")
end
