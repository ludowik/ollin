## Where everything is on backgammon's screen (docs/samples/backgammon/layout.ol): the field follows the shape of the area, the points are
## where the rules number them, a point is found from a position and its checkers sit in its row, and nothing overlaps or leaves the field.

import "layout.ol"

func within(r, viewH)
    return r.x >= 0 and r.y >= 0 and r.x + r.w <= VIEW_W and r.y + r.h <= viewH
end

func overlap(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

## ── The height of the field ──────────────────────────────────────────────────────────────────────────────────────────────
assert(viewHeight(400, 800) == 800 and viewHeight(400, 1200) == VIEW_MAX and viewHeight(400, 500) == VIEW_MIN, "as tall as the shape asks, within bounds")
assert(viewHeight(1000, 600) == VIEW_MIN and viewHeight(0, 0) == VIEW_MIN, "a wide area, and one with no width yet")

for viewH in [VIEW_MIN, 760, 800, VIEW_MAX] do
    var lay = playLayout(viewH)
    var all = [lay.board, lay.trays[1], lay.trays[2], lay.dice, lay.left, lay.right]
    for r in all do
        assert(within(r, viewH), "{viewH}: on the field")
    end
    assert(lay.headerY >= 0 and lay.board.y > lay.headerY, "{viewH}: the header is above the board")
    assert(not overlap(lay.board, lay.trays[1]) and not overlap(lay.board, lay.dice) and not overlap(lay.trays[1], lay.dice) and not overlap(lay.dice, lay.left), "{viewH}: in the order they are read")
    assert(not overlap(lay.left, lay.right) and not overlap(lay.trays[1], lay.trays[2]), "{viewH}: side by side")
    assert(lay.rowH >= 30 and lay.radius >= 13 and lay.radius <= 16, "{viewH}: rows a finger can hit: {lay.rowH}")
    assert(lay.field.h == 12 * lay.rowH + lay.hinge.h and lay.hinge.y == lay.field.y + 6 * lay.rowH)

    ## every point has a row of its own, in the field, in the half it belongs to
    var rows = []
    for a = 1, POINTS do
        var r = pointRect(lay, a)
        assert(r.y >= lay.field.y and r.y + r.h <= lay.field.y + lay.field.h and r.x >= lay.field.x and r.x + r.w <= lay.field.x + lay.field.w, "{viewH}: point {a} in the field")
        assert(not overlap(r, lay.hinge), "{viewH}: point {a} clear of the hinge")
        for other in rows do
            assert(not overlap(r, other), "{viewH}: point {a} has a place of its own")
        end
        rows.push(r)
        assert((a <= 12) == (r.x < lay.field.x + lay.field.w / 2), "{viewH}: 1 to 12 on the left, 13 to 24 on the right")
    end
    assert(pointRect(lay, 1).y > pointRect(lay, 6).y and pointRect(lay, 12).y < pointRect(lay, 7).y, "{viewH}: 1 is at the bottom of its column, 12 at the top")
    assert(pointRect(lay, 24).y > pointRect(lay, 19).y and pointRect(lay, 13).y < pointRect(lay, 18).y, "{viewH}: and 24 at the bottom of the other, 13 at the top")
    assert(pointRect(lay, 6).y > lay.hinge.y and pointRect(lay, 7).y + lay.rowH <= lay.hinge.y, "{viewH}: White's home board is under the hinge, and the outer board above")
    assert(pointRect(lay, 19).y > lay.hinge.y and pointRect(lay, 18).y + lay.rowH <= lay.hinge.y, "{viewH}: and Black's home board too, on the other side")

    ## a point is found from where it is
    for a = 1, POINTS do
        var r = pointRect(lay, a)
        assert(pointAt(lay, r.x + r.w / 2, r.y + r.h / 2) == a, "{viewH}: the middle of point {a}")
        assert(pointAt(lay, r.x + 1, r.y + 1) == a and pointAt(lay, r.x + r.w - 1, r.y + r.h - 1) == a, "{viewH}: and its corners")
    end
    assert(pointAt(lay, lay.field.x + 40, lay.hinge.y + 3) == BAR and pointAt(lay, lay.field.x + lay.field.w - 40, lay.hinge.y + lay.hinge.h - 3) == BAR, "{viewH}: the hinge is the bar")
    assert(pointAt(lay, 2, lay.field.y + 5) == nil and pointAt(lay, lay.field.x + 5, lay.field.y - 4) == nil and pointAt(lay, 200, lay.dice.y + 5) == nil, "{viewH}: outside the field is no point")
    assert(pointAt(lay, 100.5, lay.field.y + lay.rowH * 2.5) == 10 and typeof(pointAt(lay, 100.5, lay.field.y + lay.rowH * 2.5)) == "int", "{viewH}: a position that is not whole is still a point, and a whole number")

    ## checkers sit in their row, from the outer edge, and do not leave it
    for a in [1, 6, 12, 13, 19, 24] do
        var r = pointRect(lay, a)
        for n in [1, 2, 5, 9, 15] do
            for k = 0, n - 1 do
                var x, y = checkerSlot(lay, a, k, n)
                assert(x - lay.radius >= r.x - 0.001 and x + lay.radius <= r.x + r.w + 0.001 and y == r.y + r.h / 2, "{viewH}: checker {k} of {n} on {a} stays in its row")
            end
        end
        var x1 = checkerSlot(lay, a, 0, 5)
        var x2 = checkerSlot(lay, a, 1, 5)
        assert((x2 > x1) == (a <= 12), "{viewH}: they pile up from the outer edge towards the middle")
    end
    var xa, ya = checkerSlot(lay, 1, 0, 5)
    var xb, yb = checkerSlot(lay, 1, 1, 5)
    assert(xb - xa >= 2 * lay.radius - 0.001, "{viewH}: five do not overlap")

    ## the bar's checkers sit along the hinge, each side's on its own side of the middle
    var mid = lay.field.x + lay.field.w / 2
    for n in [1, 3, 8] do
        for k = 0, n - 1 do
            var wx, wy = barSlot(lay, 1, k, n)
            var bx, by = barSlot(lay, 2, k, n)
            assert(wx < mid and bx > mid and wy == by and wy > lay.hinge.y and wy < lay.hinge.y + lay.hinge.h, "{viewH}: bar checker {k} of {n}")
            assert(wx - lay.radius >= lay.field.x and bx + lay.radius <= lay.field.x + lay.field.w, "{viewH}: and in the field")
        end
    end

    ## the trays are under the home boards, and hold fifteen
    for p = 1, 2 do
        var t = lay.trays[p]
        for k = 0, CHECKERS - 1 do
            var chip = traySlot(lay, p, k)
            assert(chip.x >= t.x and chip.x + chip.w <= t.x + t.w and chip.y >= t.y and chip.y + chip.h <= t.y + t.h, "{viewH}: chip {k} of tray {p} in it")
        end
    end
    assert(lay.trays[1].x < lay.trays[2].x and trayAt(lay, lay.trays[1].x + 5, lay.trays[1].y + 5) == 1 and trayAt(lay, lay.trays[2].x + 5, lay.trays[2].y + 5) == 2 and trayAt(lay, 200, 5) == nil)
end

## ── The title ────────────────────────────────────────────────────────────────────────────────────────────────────────────
for viewH in [VIEW_MIN, 800, VIEW_MAX] do
    for resumable in [false, true] do
        var watch = titleLayout(viewH, 3, 2, resumable, true)
        assert(watch.first == nil and #watch.rivals == 3, "each side has its level")
        var rows = watch.modes.concat(watch.levels).concat(watch.rivals).concat(watch.languages)
        for i, r in rows do
            assert(within(r, viewH) and r.w >= 44, "{viewH}: title element {i} on the field, the computer alone")
            for j = i + 1, #rows do
                assert(not overlap(r, rows[j]), "{viewH}: title elements {i} and {j} apart, the computer alone")
            end
        end
        var lay = titleLayout(viewH, 3, 2, resumable, false)
        var all = [lay.modes[1], lay.modes[2], lay.modes[3], lay.levels[1], lay.levels[2], lay.levels[3], lay.languages[1], lay.languages[2], lay.help, lay.first, lay.scores, lay.start]
        if resumable then
            all.push(lay.cont)
        end
        for i, r in all do
            assert(within(r, viewH), "{viewH}: title element {i} on the field")
            for j = i + 1, #all do
                assert(not overlap(r, all[j]), "{viewH}: title elements {i} and {j} apart")
            end
        end
        assert(lay.titleY < lay.subtitleY and lay.subtitleY < lay.modes[1].y and lay.modes[1].y < lay.levels[1].y and lay.levels[1].y < lay.first.y and lay.first.y < lay.languages[1].y and lay.languages[1].y < lay.scores.y, "{viewH}: in the order they are read")
        assert((lay.cont <> nil) == resumable and lay.start.y > lay.scores.y and #lay.languages == 2)
    end
end

## ── The page of rules ────────────────────────────────────────────────────────────────────────────────────────────────────
for viewH in [VIEW_MIN, 800, VIEW_MAX] do
    var lay = helpArea(viewH)
    assert(within(lay.text, viewH) and lay.headingY < lay.text.y and lay.text.y + lay.text.h < lay.hintY and lay.hintY < viewH, "{viewH}: heading, text and hint in order, in the field")
    assert(lay.text.h >= 500, "{viewH}: room for the rules")
end
print("backgammon layout ok")
