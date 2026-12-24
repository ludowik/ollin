## The Quat class of the graphics module: construction, composition, interpolation, inversion and the
## rotation of a vector. It needs the raylib build (the headless one has no `gfx`) but no window,
## so it runs without a display, like tests/gfx_ui_test.ol.

import "../docs/samples/lib/trackball.ol"

func refusal(f)
    var msg = ""
    try
        f()
    catch e
        msg = e
    end
    return msg
end

func near(a, b)
    return math.abs(a - b) < 0.0001
end

func vec_is(v, x, y, z)
    return near(v[1], x) and near(v[2], y) and near(v[3], z)
end

var identity = gfx.quat()
assert(identity.x == 0 and identity.y == 0 and identity.z == 0 and identity.w == 1)
assert(vec_is(identity.rotateVec(1, 2, 3), 1, 2, 3))

## A quarter turn about Z takes the X axis to the Y axis.
var quarterZ = gfx.quatAxis(0, 0, 1, 90)
assert(vec_is(quarterZ.rotateVec(1, 0, 0), 0, 1, 0))
## A null axis defines no rotation: the identity.
var nothing = gfx.quatAxis(0, 0, 0, 90)
assert(nothing.w == 1 and nothing.x == 0)

## mul applies the right-hand operand first: X turned about Y by 90 degrees, then about Z.
var quarterY = gfx.quatAxis(0, 1, 0, 90)
var both = quarterZ.mul(quarterY)
assert(vec_is(both.rotateVec(1, 0, 0), 0, 0, -1))
var moved = both.rotateVec(1, 2, 3)
var back = both.inverse().rotateVec(moved[1], moved[2], moved[3])
assert(vec_is(back, 1, 2, 3))
assert(quarterZ.mul(quarterZ.inverse()).w > 0.9999)

## Euler angles are in degrees.
var turned = gfx.quatEuler(0, 0, 90).rotateVec(1, 0, 0)
assert(near(turned[1] * turned[1] + turned[2] * turned[2] + turned[3] * turned[3], 1))
assert(vec_is(gfx.quatEuler(90, 0, 0).rotateVec(0, 1, 0), 0, 0, 1))
assert(vec_is(gfx.quatEuler(0, 0, 0).rotateVec(1, 2, 3), 1, 2, 3))

## slerp: halfway between the identity and a quarter turn is an eighth of a turn.
var half = identity.slerp(quarterZ, 0.5)
var eighth = gfx.quatAxis(0, 0, 1, 45)
assert(near(half.z, eighth.z) and near(half.w, eighth.w))
assert(near(identity.slerp(quarterZ, 0).w, 1))
assert(near(identity.slerp(quarterZ, 1).z, quarterZ.z))

## normalize brings a scaled quaternion back to length one; the original is untouched (a Quat is a value).
var scaled = gfx.quat()
scaled.w = 2
var unit = scaled.normalize()
assert(near(unit.w, 1) and scaled.w == 2)

## What each method refuses.
var notQuat = "Quat.mul: expected a Quat (gfx.quat / quatAxis / quatEuler)"
assert(refusal(func() quarterZ.mul({}) end) == notQuat)
assert(refusal(func() quarterZ.mul() end) == "Quat.mul: expected another Quat")
## It is the CLASS that makes a Quat, not what the object looks like or is called: a map with the four fields is refused,
## and so is an instance of another class.
assert(refusal(func() quarterZ.mul({x: 0, y: 0, z: 0, w: 1}) end) == notQuat)
assert(refusal(func() quarterZ.mul(gfx.camera(0, 0, 5, 0, 0, 0, 60)) end) == notQuat)
assert(instanceOf(quarterZ, classOf(quarterZ.mul(quarterY))) and not instanceOf(quarterZ, classOf(gfx.camera(0, 0, 5, 0, 0, 0, 60))))
assert(refusal(func() quarterZ.slerp(quarterY) end) == "Quat.slerp: expected a Quat and t")
assert(refusal(func() quarterZ.slerp(5, 0.5) end) == "Quat.slerp: expected a Quat (gfx.quat / quatAxis / quatEuler)")
assert(refusal(func() quarterZ.slerp(quarterY, "x") end) == "Quat.slerp: argument 3 expected number, got string")
assert(refusal(func() quarterZ.rotateVec(1, 2) end) == "Quat.rotateVec: missing argument")
assert(refusal(func() gfx.quatAxis(1, 2) end) == "gfx.quatAxis: missing argument")
assert(refusal(func() gfx.quatEuler(1) end) == "gfx.quatEuler: missing argument")

## Quat.axis and Quat.euler build the same rotations as gfx.quatAxis and gfx.quatEuler
var sa = Quat.axis(0, 0, 1, 90)
var sb = gfx.quatAxis(0, 0, 1, 90)
assert(instanceOf(sa, Quat) and classOf(sa) == classOf(sb))
assert(near(sa.x, sb.x) and near(sa.y, sb.y) and near(sa.z, sb.z) and near(sa.w, sb.w))
assert(vec_is(Quat.axis(0, 0, 1, 90).rotateVec(1, 0, 0), 0, 1, 0))
assert(vec_is(Quat.axis(0, 0, 0, 90).rotateVec(1, 2, 3), 1, 2, 3))
assert(vec_is(Quat.euler(90, 0, 0).rotateVec(0, 1, 0), 0, 0, 1))
assert(instanceOf(Quat.euler(1, 2, 3), Quat))
assert(refusal(func() Quat.axis(1, 2) end) == "Quat.axis: missing argument")
assert(refusal(func() Quat.euler(1) end) == "Quat.euler: missing argument")

## The trackball of the 3D samples turns around the axes of the SCREEN, wherever the camera looks from: what faces the
## viewer follows the drag, down then to the right, and the axis across the drag does not move.
func dot(v, axis)
    return v[1] * axis.x + v[2] * axis.y + v[3] * axis.z
end

for eye in [[0, 0, 10], [12, 12, 12], [0, 14, 34], [-5, 3, -8]] do
    var cam = gfx.camera(eye[1], eye[2], eye[3], 0, 0, 0)
    var ahead = cam.getViewDir()
    for drag in [{x: 0, y: 60, along: cam.getUp(), way: -1, across: cam.getRight()}, {x: 60, y: 0, along: cam.getRight(), way: 1, across: cam.getUp()}] do
        var ball = Trackball(cam)
        ball.press(100, 100)
        ball.move(100 + drag.x, 100 + drag.y)
        var facing = ball.orient().rotateVec(-ahead.x, -ahead.y, -ahead.z)
        assert(near(dot(facing, drag.along), drag.way * 0.5) and near(dot(facing, drag.across), 0), "{eye}")
        assert(vec_is(ball.orient().rotateVec(drag.across.x, drag.across.y, drag.across.z), drag.across.x, drag.across.y, drag.across.z), "{eye}")
    end
end
