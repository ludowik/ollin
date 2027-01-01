import "view_distance.ol"

var vd = ViewDistance(2, 1, 3)
var press = func(i)
    var r = vd.button(i)
    return vd.hit(r.x + r.w / 2, r.y + r.h / 2)
end
assert(vd.hit(-1, -1) == 0 and not vd.manual, "nothing is there")
assert(press(0) == 1 and vd.radius == 3 and vd.manual, "+ grows it, by hand from then on")
assert(press(0) == 2 and vd.radius == 3, "no further than the most")
assert(press(1) == -1 and press(1) == -1 and press(1) == 2 and vd.radius == 1, "- shrinks it, down to the least")
assert(press(2) == 2 and not vd.manual and vd.radius == 1, "A gives the hand back")
print("view distance ok")
