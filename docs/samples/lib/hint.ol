## The gestures a 3D example answers to, written the same way in all of them. Imported with "../lib/hint.ol".

import "draw.ol"

const HINT_SIZE = 14

## Writes `gestures`, texts like "Drag: turn", at the top left from the height `y`, on as many lines as the width asks for,
## `right` pixels being left free on the other side.
func drawHint(gestures, y = 12, right = 0)
    for line in wrapText(gestures.join("   "), HINT_SIZE, W - 24 - right, "   ") do
        drawText(line, 12, y, HINT_SIZE, "left", "top", [1, 1, 1, 0.75])
        y += HINT_SIZE * LINE_SPACING
    end
end
