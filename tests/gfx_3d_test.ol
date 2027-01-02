## The 3D part of the graphics module for real: cameras, the solids and their lighting, textures and tile
## atlases, chunks, terrain meshes, models. It needs a window, so it runs under Xvfb with the raylib build
## (tests/run_gfx.sh). Each frame ends in a screenshot read back with image.load on the next one, so what is
## checked is what reached the screen — with the smoothing off, to keep the edges exact.

const SHOT = "/tmp/ollin_gfx_3d_"
const MODELS = "../docs/samples/model_3d/"
const Q = string.fromCode(34)   ## a double quote: a string has no escape for it

global frames = 0
global cam = nil
global pattern = nil
global atlas = nil
global chunk = nil
global water = nil
global ground = nil

func refusal(f)
    var msg = ""
    try
        f()
    catch e
        msg = e
    end
    return msg
end

func expect(got, want)
    assert(got == want, "want [{want}] got [{got}]")
end

func near(a, b)
    return math.abs(a - b) < 0.02
end

## How many pixels of the box are within 0.1 of (r, g, b).
func count(img, x0, y0, x1, y1, r, g, b)
    var n = 0
    for y = y0, y1 do
        for x = x0, x1 do
            var pr, pg, pb, pa = image.getPixel(img, x, y)
            if math.abs(pr - r) < 0.1 and math.abs(pg - g) < 0.1 and math.abs(pb - b) < 0.1 then
                n += 1
            end
        end
    end
    return n
end

## Asked before the canvas exists: refused, and not a crash.
for early in [func() gfx.beginChunk() end, func() gfx.heightfield({cols: 1, rows: 1, x: 0, z: 0, cell: 1, heights: [0, 0, 0, 0]}) end] do
    expect(refusal(early), "gfx: no drawing area — call gfx.canvas(w, h) first, or define draw() and the engine opens one")
end

func setup()
    gfx.canvas(120, 90, "3d test")
    gfx.antialias(false)
    cam = gfx.camera(0, 0, 10, 0, 0, 0)
    pattern = image.fromPattern(["ab", "cd"], {"a": Color(1, 0, 0), "b": Color(0, 1, 0), "c": Color(0, 0, 1), "d": Color(1, 1, 0)})
    atlas = image.fromPattern(["ab"], {"a": Color(1, 0, 0), "b": Color(0, 1, 0)})
end

func grey(img, x, y)
    var r, g, b, a = image.getPixel(img, x, y)
    return r
end

## What `f` asks, in white to begin with, as `camera` sees it.
func paint(img, camera, f)
    image.beginDraw(img)
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    gfx.begin3d(camera)
    f()
    gfx.end3d()
    image.endDraw()
end

## ── cameras, lights and what is refused ───────────────────────────────────
## The outline of a cone stands as its solid does: wide at the bottom.
## The tube of a torus has the radius that is asked, across the ring as along its axis, seen from both sides.
func check_torus()
    var scene = image.create(160, 160)
    var lit = func(eye, r, tube, across)
        paint(scene, gfx.cameraOrtho(eye[1], eye[2], eye[3], 0, 0, 0, 4), func()
            gfx.clear(0, 0, 0)
            gfx.torus(0, 0, 0, r, tube)
        end)
        var n = 0
        for i = 80, 159 do
            if grey(scene, if across then i else 80, if across then 80 else i) > 0.1 then
                n += 1
            end
        end
        return n
    end
    for size in [[1, 0.1], [1, 0.4], [1.5, 0.05], [0.5, 0.3]] do
        var wide = size[2] * 80                       ## 40 pixels for a unit, and the tube is twice its radius
        for eye in [[0, 0, 5], [0, 0, -5]] do
            var n = lit(eye, size[1], size[2], true)
            assert(math.abs(n - wide) <= 2, "{size}: {n} pixels across for {wide}")
        end
        var thick = 2 * lit([5, 0, 0], size[1], size[2], true)
        assert(math.abs(thick - wide) <= 2, "{size}: {thick} pixels thick for {wide}")
    end
    assert(lit([0, 0, 5], 1, 0, true) == 0 and lit([0, 0, 5], 0, 1, true) == 0, "no tube, no ring")
    image.free(scene)
end

func check_cone_outline()
    var scene = image.create(80, 80)
    image.beginDraw(scene)
    gfx.clear(0, 0, 0)
    gfx.noFill()
    gfx.stroke(1, 1, 1)
    gfx.begin3d(gfx.camera(0, 1, 5, 0, 1, 0))
    gfx.cone(0, 0, 0, 1, 2)
    gfx.end3d()
    image.endDraw()
    var width = func(y)
        var left = 80
        var right = 0
        for x = 0, 79 do
            if image.getPixel(scene, x, y) > 0.1 then
                left = math.min(left, x)
                right = math.max(right, x)
            end
        end
        return right - left
    end
    assert(width(52) > width(40) + 5 and width(40) > width(28) + 5, "{width(28)} {width(40)} {width(52)}")
    image.free(scene)
end

## A new image needs no gfx.clear to hold solids, and making it inside a scene changes nothing of that scene.
func check_new_image()
    var solid_in = func(img, inside)
        paint(img, gfx.camera(0, 0, 5, 0, 0, 0), func()
            gfx.cube(0, 0, 0, 1.5, 1.5, 1.5)
            inside()
        end)
        var r, g, b, a = image.getPixel(img, 10, 10)
        assert(r == 1 and a == 1, "no solid: {r} {a}")
        r, g, b, a = image.getPixel(img, 0, 0)
        assert(r == 0 and a == 0, "around the solid: {r} {a}")
    end
    var second = nil
    var first = image.create(20, 20)
    solid_in(first, func() second = image.create(20, 20) end)
    solid_in(second, func() end)
    image.free(first)
    image.free(second)
end

## gfx.shadows, seen from above with a slanted lamp: a white ground, and what stands on it. The ambient is 0.25, and a lit ground 1.
func check_shadows()
    gfx.ambient(0.25)
    gfx.specular(0)
    var lamp = gfx.light("dir", 1, -1, 0, Color(1, 1, 1))     ## 45 degrees: a shadow falls as far to the right as its solid is high
    lamp.setColor(Color(1, 1, 1))
    var scene = image.create(100, 100)
    var above = gfx.cameraOrtho(0, 20, 0, 0, 0, 0, 10)
    above.setUp(0, 0, -1)
    ## The brightness at (x, z), of the 10 units that are seen, with `f` on the ground.
    var ground = func(f, x, z)
        paint(scene, above, func()
            gfx.clear(0, 0, 0)
            gfx.plane(0, 0, 0, 9, 9)
            f()
            gfx.end3d()
            gfx.fill(1, 1, 1)
            gfx.rect(98, 98, 2, 2)        ## the surface and its size are back in place
        end)
        assert(grey(scene, 99, 99) == 1 and grey(scene, 97, 97) == 0, "what follows a scene is out of place")
        return grey(scene, math.round(50 + x * 10), math.round(50 + z * 10))
    end
    var lit = 0.25 + math.sin(math.PI / 4)
    var box = func() gfx.cube(0, 2, 0, 1, 1, 1) end      ## its shadow is around x = 2
    var chunk = func(f)
        gfx.beginChunk()
        gfx.noStroke()
        f()
        return gfx.endChunk()
    end
    assert(near(ground(box, 2, 0), lit), "a shadow nobody asked for")
    gfx.shadows(40)
    assert(near(ground(box, 2, 0), 0.25), "no shadow: {ground(box, 2, 0)}")
    assert(near(ground(box, 3.5, 0), lit) and near(ground(box, -2, 0), lit) and near(ground(box, 2, 1.5), lit), "a shadow too wide")
    ## What lets the light through throws none.
    assert(near(ground(func()
        gfx.fill(1, 1, 1, 0.5)
        box()
    end, 2, 0), lit), "the shadow of a transparent solid")
    ## A baked chunk throws one on the solids, whatever the order, and shows theirs.
    var baked = chunk(func()
        gfx.fill(1, 1, 1)
        box()
        gfx.cube(3, 0.05, 3, 2, 0.1, 2)
    end)
    assert(near(ground(func() gfx.drawChunk(baked) end, 2, 0), 0.25), "no shadow from a chunk")
    assert(near(ground(func()
        gfx.drawChunk(baked)
        gfx.cube(1, 2, 3, 1, 1, 1)
    end, 3, 3), 0.25), "no shadow on a chunk")
    ## Freed before the scene ends, it has been drawn.
    assert(near(ground(func()
        gfx.drawChunk(baked)
        gfx.freeChunk(baked)
    end, 2, 0), 0.25), "a freed chunk is lost")
    ## Another one freed in the middle does not part the solids from what they stand on.
    var other = chunk(box)
    assert(near(ground(func()
        gfx.freeChunk(other)
        box()
    end, 2, 0), 0.25), "the shadows are lost when another chunk is freed")
    ## A roof much wider than what the shadows cover, over the camera.
    assert(near(ground(func() gfx.cube(0, 30, 0, 600, 1, 600) end, 2, 0), 0.25), "a wide roof throws no shadow")
    ## The same baked, then a chunk that goes far on one side: its middle is out of the field, and it throws what is inside.
    var roof = chunk(func() gfx.cube(0, 30, 0, 600, 1, 600) end)
    assert(near(ground(func() gfx.drawChunk(roof) end, 2, 0), 0.25), "a wide baked roof throws no shadow")
    var long = chunk(func()
        box()
        gfx.cube(0, 2, 900, 1, 1, 1)
    end)
    assert(near(ground(func() gfx.drawChunk(long) end, 2, 0), 0.25), "a chunk is thought out of the field")
    ## One height of a terrain that is no number spoils its own triangles, and not the shadow of the others.
    var heights = [math.sqrt(-1)]
    for i = 2, 25 do
        heights.push(3)
    end
    var torn = gfx.heightfield({cols: 4, rows: 4, x: -2, z: -2, cell: 1, heights: heights})
    assert(near(ground(func() gfx.drawChunk(torn) end, 4, 0), 0.25), "a terrain with a hole throws no shadow")
    ## A picture written in the middle of the scene, that nothing in it shows, parts nothing either.
    var aside = image.fromPattern(["#"])
    assert(near(ground(func()
        image.setPixel(aside, 0, 0, Color(1, 0, 0))
        image.filter(aside, "linear")
        box()
    end, 2, 0), 0.25), "the shadows are lost when another picture is written")
    ## A hole in a texture lets the light through.
    var net = image.fromPattern(["."])
    assert(near(ground(func()
        gfx.texture(net)
        box()
        gfx.noTexture()
    end, 2, 0), lit), "the shadow of a hole")
    ## A chunk waits for the end of the scene, and keeps the blend mode it was asked with.
    var block = func(y, light)
        return chunk(func()
            gfx.fill(light, light, light)
            gfx.cube(0, y, 0, 1, 1, 1)
        end)
    end
    var under = block(1, 0.5)
    var glow = block(3, 0.3)
    var glowing = func()
        gfx.drawChunk(under)
        gfx.blendMode("add")
        gfx.drawChunk(glow)
        gfx.blendMode("alpha")
    end
    var waited = ground(glowing, 0, 0)
    gfx.shadows(0)
    assert(near(waited, ground(glowing, 0, 0)) and near(waited, 0.8 * lit), "the blend mode of a chunk is lost: {waited}")
    gfx.shadows(40)
    ## Out of reach of the camera, 20 above.
    gfx.shadows(10)
    assert(near(ground(box, 2, 0), lit), "a shadow out of reach")
    gfx.shadows(40)
    ## Only a directional light throws them.
    lamp.setPos(0, 1000, 0)
    assert(near(ground(box, 0.9, 0), 1), "the shadow of a point light: {ground(box, 0.9, 0)}")
    lamp.setDir(0, -1, 0)                 ## straight down, where a lamp has no up of its own
    assert(near(ground(box, 0.9, 0), 1), "a vertical shadow beside its solid")
    for wrong in [-1, 1000000000] do
        expect(refusal(func() gfx.shadows(wrong) end), "gfx.shadows: the reach must be from 0 to 1000000")
    end
    gfx.shadows(0)
    gfx.specular()
    lamp.enable(false)
    image.free(scene)
end

## Solids are drawn at the end of their scene: what is asked after one must not reach it, nor be covered by it.
func check_solids_in_order()
    var scene = image.create(40, 40)
    var skin = image.fromPattern(["##", "##"], {"#": Color(0, 1, 0)})
    var front = gfx.camera(0, 0, 10, 0, 0, 0)
    var pixel = func(x, y)
        var r, g, b, a = image.getPixel(scene, x, y)
        return "{r:.1f} {g:.1f} {b:.1f}"
    end
    var draw = func(f)
        paint(scene, front, func()
            gfx.clear(0, 0, 0)
            f()
        end)
    end
    ## A solid asked in an image has no scene there, and does not go into the one around it.
    draw(func()
        var other = image.create(4, 4)
        image.beginDraw(other)
        gfx.cube(0, 0, 0, 3, 3, 3)
        image.endDraw()
    end)
    expect(pixel(20, 20), "0.0 0.0 0.0")
    ## Read before the scene ends, the picture has what was asked so far.
    draw(func()
        expect(pixel(20, 20), "0.0 0.0 0.0")
        gfx.cube(0, 0, 0, 3, 3, 3)
        expect(pixel(20, 20), "1.0 1.0 1.0")
    end)
    ## A solid keeps the filter its texture had: two texels have a hard edge between them, then a soft one.
    var halves = image.fromPattern(["#o"], {"#": Color(1, 0, 0), "o": Color(0, 0, 1)})
    draw(func()
        gfx.texture(halves)
        gfx.cube(0, 0, 0, 6, 6, 6)
        image.filter(halves, "linear")
        gfx.noTexture()
    end)
    for x = 2, 37 do
        assert(pixel(x, 20) == "1.0 0.0 0.0" or pixel(x, 20) == "0.0 0.0 1.0", "{x}: {pixel(x, 20)}")
    end
    image.free(halves)
    draw(func()
        gfx.cube(0, 0, 0, 3, 3, 3)
        gfx.clear(0, 0, 1)
    end)
    expect(pixel(20, 20), "0.0 0.0 1.0")
    draw(func()
        gfx.cube(0, 0, 0, 3, 3, 3)
        gfx.clear(0, 0, 0, 0.5)
        gfx.cube(3, 0, 0, 2, 2, 2)                ## still in the scene after the fade
    end)
    expect(pixel(20, 20), "0.5 0.5 0.5")
    expect(pixel(34, 20), "1.0 1.0 1.0")
    draw(func()
        gfx.clear(1, 1, 1)
        gfx.clear(0, 0, 0, 0.5)
    end)
    for corner in [[1, 1], [38, 1], [1, 38], [38, 38]] do
        expect(pixel(corner[1], corner[2]), "0.5 0.5 0.5")
    end
    draw(func()
        gfx.texture(skin)
        gfx.cube(-3, 0, 0, 2, 2, 2)
        image.beginPixels(skin)
        for y = 0, 1 do
            for x = 0, 1 do
                image.setPixel(skin, x, y, Color(1, 0, 0))
            end
        end
        image.endPixels(skin)
        gfx.cube(3, 0, 0, 2, 2, 2)
        image.free(skin)
        gfx.noTexture()
    end)
    expect(pixel(6, 20), "0.0 1.0 0.0")
    expect(pixel(34, 20), "1.0 0.0 0.0")
    image.free(scene)
end

func check_state()
    var c = gfx.camera(0, 0, 10, 0, 0, 0)
    assert(c.px == 0 and c.pz == 10 and c.fovy == 45)
    assert(gfx.camera(0, 0, 10, 0, 0, 0, 30).fovy == 30)
    c.setPos(1, 2, 3).lookAt(4, 5, 6)
    assert(c.px == 1 and c.py == 2 and c.pz == 3 and c.tx == 4 and c.ty == 5 and c.tz == 6)
    c.move(1, 1, 1)
    assert(c.px == 2 and c.tx == 5 and c.ty == 6 and c.tz == 7)
    c.zoom(2)                                          ## twice as far from the target
    assert(near(c.px, -1) and near(c.py, 0) and near(c.pz, 1))
    c.zoom(0)                                          ## not a factor: nothing changes
    assert(near(c.px, -1))
    c.orbit(0, 5)
    assert(near(c.px, 10) and near(c.py, 0) and near(c.pz, 7))
    c.orbit(0, 5, 2)                                   ## the height is relative to the target
    assert(near(c.py, 8))
    var d = c.getViewDir()
    assert(near(d.x * d.x + d.y * d.y + d.z * d.z, 1) and d.x < 0 and d.z == 0)
    ## The three axes are unit vectors, square to one another, whatever the up the camera was given.
    var axes = gfx.camera(0, 0, 10, 0, 0, 0)
    var f = axes.getViewDir()
    var r = axes.getRight()
    var u = axes.getUp()
    assert(near(f.x, 0) and near(f.y, 0) and near(f.z, -1))        ## looking down -Z, up being +Y: right is +X
    assert(near(r.x, 1) and near(r.y, 0) and near(r.z, 0))
    assert(near(u.x, 0) and near(u.y, 1) and near(u.z, 0))
    axes.setPos(3, 4, 5).lookAt(1, 1, 1)
    axes.uy = 0.2                                                   ## an up that is not square to the view
    axes.uz = 1
    f = axes.getViewDir()
    r = axes.getRight()
    u = axes.getUp()
    assert(near(r.x * r.x + r.y * r.y + r.z * r.z, 1) and near(u.x * u.x + u.y * u.y + u.z * u.z, 1))
    assert(near(f.x * r.x + f.y * r.y + f.z * r.z, 0) and near(f.x * u.x + f.y * u.y + f.z * u.z, 0) and near(r.x * u.x + r.y * u.y + r.z * u.z, 0))
    var straight = gfx.camera(0, 5, 0, 0, 0, 0)               ## looking straight down with the default up: no right to find
    var none = straight.getRight()
    assert(none.x == 0 and none.y == 0 and none.z == 0)
    axes.lookAt(0, 0, 0)
    assert(axes.setPos(0, 10, 0).setUp(1, 0, 0) == axes and axes.getUp().x == 1)      ## seen from above, x upwards
    expect(refusal(func() axes.setUp(0, 1e-46, 0) end), "Camera.setUp: (0, 0, 0) is no direction")
    expect(refusal(func() axes.setUp(1, 2) end), "Camera.setUp: missing argument")
    assert(axes.ux == 1 and axes.uy == 0)              ## a refused up leaves the camera as it was
    var o = gfx.cameraOrtho(0, 0, 10, 0, 0, 0)
    assert(o.ortho == 1 and o.fovy == 10)
    o.zoom(0.5)                                        ## for an orthographic camera it narrows the view
    assert(o.fovy == 5)
    assert(gfx.cameraOrtho(0, 0, 10, 0, 0, 0, 20).fovy == 20)
    assert(near(gfx.fitDistance(2), 5.226) and near(gfx.fitDistance(2, 30), 7.727))
    ## 120 x 90 is wide enough for 50 degrees across, not for 80: the angle opens, up to its limit.
    assert(gfx.fitFov(50) == 45 and gfx.fitFov(50, 30, 35) == 35)
    assert(near(gfx.fitFov(80), 64.37) and gfx.fitFov(120) == 75 and near(gfx.fitFov(120, 45, 110), 104.82))
    assert(gfx.fitFov(120, 80) == 80)                  ## the angle asked for is never narrowed
    expect(refusal(func() gfx.fitFov(0) end), "gfx.fitFov: an angle must be between 0 and 180 degrees")
    expect(refusal(func() gfx.fitFov(50, 45, 180) end), "gfx.fitFov: an angle must be between 0 and 180 degrees")

    ## The classes build the objects the module factories build, with the same checks.
    var cc = Camera(1, 2, 3, 4, 5, 6)
    assert(instanceOf(cc, Camera) and classOf(cc) == classOf(gfx.camera(0, 0, 10, 0, 0, 0)))
    assert(cc.px == 1 and cc.tz == 6 and cc.fovy == 45 and Camera(0, 0, 1, 0, 0, 0, 30).fovy == 30)
    expect(refusal(func() Camera(1, 2) end), "Camera: missing argument")
    var cl = Light("point", 1, 2, 3)
    assert(instanceOf(cl, Light) and classOf(cl) == classOf(gfx.light("dir", 0, -1, 0)) and cl.type == 1 and cl.dz == 3)
    expect(refusal(func() gfx.antialias(1) end), "gfx.antialias: argument 1 expected true or false, got int")
    expect(refusal(func() Light("zzz", 0, 0, 1) end), "Light: unknown kind 'zzz' — expected {Q}dir{Q} or {Q}point{Q}")
    var cq = Quat()
    assert(instanceOf(cq, Quat) and classOf(cq) == classOf(gfx.quat()) and cq.w == 1 and cq.x == 0)
    expect(refusal(func() Quat(1, 2, 3, 4) end), "Quat: takes no argument, it is the identity (gfx.quatAxis and gfx.quatEuler build a rotation)")

    var l = gfx.light("dir", 0, -1, 0)
    assert(l.type == 0 and l.dy == -1 and l.enabled == true)
    l.setPos(1, 2, 3)
    assert(l.type == 1 and l.dx == 1)
    l.setDir(0, 0, 1).setColor(Color(1, 0, 0)).enable(false)
    assert(l.type == 0 and l.dz == 1 and l.r == 1 and l.g == 0 and l.enabled == false)
    l.setColor()
    l.enable()
    assert(l.enabled == true)
    ## A refused direction leaves the light as it was.
    expect(refusal(func() l.setDir(0, 0, 0) end), "gfx.light: a directional light needs a direction, and (0, 0, 0) is none")
    assert(l.dz == 1)
    ## A direction too small for a float is no direction either, and the light still keeps its old one.
    expect(refusal(func() l.setDir(1e-46, 0, 0) end), "gfx.light: a directional light needs a direction, and (0, 0, 0) is none")
    expect(refusal(func() l.setPos("a", "b", "c") end), "Light.setPos: argument 2 expected number, got string")     ## the first wrong one, and the light as it was
    expect(refusal(func() gfx.rotate("a", "b", "c", "d") end), "gfx.rotate: argument 1 expected number, got string")
    assert(l.dz == 1 and l.dx == 0)
    l.enable(true)
    gfx.light("point", 1, 2, 3, Color(0, 1, 0))
    gfx.ambient(Color(0.2, 0.2, 0.2))
    gfx.ambient()
    gfx.tiles()
    gfx.tileAnim()

    expect(refusal(func() gfx.begin3d() end), "gfx.begin3d: expected a camera (gfx.camera)")
    expect(refusal(func() gfx.begin3d(5) end), "gfx.begin3d: expected a camera (gfx.camera)")
    expect(refusal(func() gfx.camera(1, 2) end), "gfx.camera: missing argument")
    expect(refusal(func() gfx.light(5) end), "gfx.light: expected {Q}dir{Q} or {Q}point{Q}")
    expect(refusal(func() gfx.light("spot", 1, 1, 1) end), "gfx.light: unknown kind 'spot' — expected {Q}dir{Q} or {Q}point{Q}")
    expect(refusal(func() gfx.light("dir", 0, 0, 0) end), "gfx.light: a directional light needs a direction, and (0, 0, 0) is none")
    expect(refusal(func() gfx.rotateQuat(5) end), "gfx.rotateQuat: expected a Quat (gfx.quat / quatAxis / quatEuler)")
    expect(refusal(func() gfx.model(5) end), "gfx.model: expected a model name (string)")
    expect(refusal(func() gfx.model("nope.glb") end), "gfx.model: model not found or unreadable: nope.glb")
    expect(refusal(func() gfx.drawModel(5, 0, 0, 0) end), "gfx.drawModel: expected a model handle (gfx.model)")
    expect(refusal(func() gfx.drawModel({}, 0, 0, 0) end), "gfx.drawModel: invalid model handle")
    expect(refusal(func() gfx.modelSize(5) end), "gfx.modelSize: expected a model handle (gfx.model)")
    expect(refusal(func() gfx.modelSize({}) end), "gfx.modelSize: invalid model handle")
    expect(refusal(func() gfx.drawChunk(5) end), "gfx.drawChunk: expected a chunk handle (gfx.endChunk)")
    expect(refusal(func() gfx.drawChunk({}) end), "gfx.drawChunk: invalid chunk handle")
    for name in ["cube", "plane", "cylinder", "cone", "torus", "line3d", "point3d", "terrainHeight", "inFrustum", "fitDistance", "fitFov"] do
        expect(refusal(func() gfx[name]() end), "gfx.{name}: missing argument")
    end
    expect(refusal(func() gfx.sphere(1, 2, 3) end), "gfx.sphere: missing argument")

    var field = {cols: 1, rows: 1, x: 0, z: 0, cell: 1, heights: [0, 0, 0, 0]}
    expect(refusal(func() gfx.heightfield(5) end), "gfx.heightfield: expected a map \{cols, rows, x, z, cell, heights, ...}")
    expect(refusal(func() gfx.heightfield({cols: "a"}) end), "gfx.heightfield: 'cols' must be a number")
    expect(refusal(func() gfx.heightfield({cols: 1, rows: 1, x: 0, z: 0, cell: 1}) end), "gfx.heightfield: 'heights' must be an array")
    expect(refusal(func() gfx.heightfield({cols: 2, rows: 2, x: 0, z: 0, cell: 1, heights: [1, 2]}) end), "gfx.heightfield: 'heights' needs 9 values, got 2")
    expect(refusal(func() gfx.heightfield({cols: 300, rows: 300, x: 0, z: 0, cell: 1, heights: [1]}) end), "gfx.heightfield: at most 65535 vertices per patch (a mesh indexes with 16 bits), got 90601")
    expect(refusal(func() gfx.heightfield({cols: 1, rows: 1, x: 0, z: 0, cell: 1, heights: [0, 0, 0, "a"]}) end), "gfx.heightfield: 'heights' must hold numbers only")
    expect(refusal(func() gfx.heightfield({cols: 1, rows: 1, x: 0, z: 0, cell: 1, heights: [0, 0, 0, 0], slopesX: [0, 0, 0, 0]}) end), "gfx.heightfield: give both slopesX and slopesZ, or neither")
    expect(refusal(func() gfx.heightfield({cols: 1, rows: 1, x: 0, z: 0, cell: 1, heights: [0, 0, 0, 0], colors: [1, 2, 3, 4]}) end), "gfx.heightfield: 'colors' must hold Color objects only")
    expect(refusal(func() gfx.heightfield({cols: 0, rows: 1, x: 0, z: 0, cell: 1, heights: [0, 0]}) end), "gfx.heightfield: cols and rows must be between 1 and 65535 and cell positive")
    expect(refusal(func() gfx.heightfield({cols: 1, rows: 1, x: 0, z: 0, cell: 0, heights: [0, 0, 0, 0]}) end), "gfx.heightfield: cols and rows must be between 1 and 65535 and cell positive")
    var slopes = gfx.heightfield({cols: 1, rows: 1, x: 0, z: 0, cell: 1, heights: [0, 0, 0, 0],
        slopesX: [0, 0, 0, 0], slopesZ: [0, 0, 0, 0]})
    gfx.freeChunk(slopes)
    gfx.freeChunk({})
    gfx.freeChunk(5)
    gfx.freeChunk(slopes)
end

## ── scene A: the solids, unlit ─────────────────────────────────────────────
func scene_a()
    gfx.clear(0, 0, 0)
    gfx.begin3d(cam)
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.cube(-3, 2, 0, 1.5, 1.5, 1.5)
    gfx.fill(0, 1, 0)
    gfx.sphere(0, 2, 0, 1)
    gfx.fill(0, 0, 1)
    gfx.cylinder(3, 2, 0, 0.7, 1.5)
    gfx.fill(1, 1, 0)
    gfx.cone(-3, -1.5, 0, 0.8, 1.6)
    gfx.fill(1, 0, 1)
    gfx.torus(0, -1.5, 0, 0.8, 0.25)
    gfx.fill(0, 1, 1)
    gfx.push()
    gfx.rotateX(90)
    gfx.plane(3, 0, 1.5, 1.5, 1.5)
    gfx.pop()
    gfx.end3d()
    gfx.screenshot(SHOT + "a.png")
end

func check_a()
    var s = image.load(SHOT + "a.png")
    assert(count(s, 17, 12, 38, 33, 1, 0, 0) > 150)       ## the cube
    assert(count(s, 50, 12, 70, 33, 0, 1, 0) > 150)       ## the sphere
    assert(count(s, 82, 6, 102, 28, 0, 0, 1) > 100)       ## the cylinder
    assert(count(s, 17, 45, 38, 65, 1, 1, 0) > 100)       ## the cone
    assert(count(s, 48, 48, 72, 72, 1, 0, 1) > 100)       ## the torus
    assert(count(s, 82, 50, 102, 70, 0, 1, 1) > 100)      ## the plane, turned to face the camera
    assert(count(s, 0, 0, 119, 89, 1, 1, 1) == 0)
    check_project(s)
    image.free(s)
end

## gfx.project must agree with what begin3d drew: the centre of each solid projects onto its own colour.
func check_project(s)
    var sx, sy, depth = gfx.project(cam, 0, 0, 0)
    assert(near(sx, 60) and near(sy, 45) and near(depth, 10))         ## the target is at the middle of the screen, 10 away
    for p in [[-3, 2, 0, 1, 0, 0], [0, 2, 0, 0, 1, 0], [3, 2, 0, 0, 0, 1], [-3, -1.5, 0, 1, 1, 0]] do
        var px, py, pd = gfx.project(cam, p[1], p[2], p[3])
        assert(count(s, math.floor(px) - 1, math.floor(py) - 1, math.floor(px) + 1, math.floor(py) + 1, p[4], p[5], p[6]) >= 4,
            "the solid at {p[1]}, {p[2]} is not where gfx.project says: {px}, {py}")
    end
    var bx, by, behind = gfx.project(cam, 0, 0, 20)             ## behind the camera: no place, and a depth that says so
    assert(bx == nil and by == nil and near(behind, -10))
    var ox, oy, od = gfx.project(cam, 0, 0, 10)                 ## at the camera itself: not in front either
    assert(ox == nil and near(od, 0))
    ## The last camera read is kept, and every change to it must show: a field written directly, a method, another camera in between.
    var left = gfx.camera(0, 0, 10, 0, 0, 0)
    var right = gfx.camera(0, 0, 10, 4, 0, 0)
    var lx = gfx.project(left, 0, 0, 0)
    assert(near(lx, 60) and gfx.project(right, 0, 0, 0) < 59 and near(gfx.project(left, 0, 0, 0), 60))
    left.tx = 3
    assert(gfx.project(left, 0, 0, 0) < 59)
    left.lookAt(0, 0, 0)
    assert(near(gfx.project(left, 0, 0, 0), 60))
    for i = 1, 20 do                                                 ## cameras made and dropped: a recycled map must not hit the cache
        var made = gfx.camera(i, 0, 10, i, 0, 0)
        assert(near(gfx.project(made, i, 0, 0), 60))
    end
    expect(refusal(func() gfx.project(5, 0, 0, 0) end), "gfx.project: expected a camera (gfx.camera)")
    expect(refusal(func() gfx.project(cam, 0, 0) end), "gfx.project: missing argument")
end

## ── scene B: lighting ──────────────────────────────────────────────────────
## The light is ONE state for the frame, read when the block ends: setDir between two solids of the same
## block changes both. So each picture gets its own frame.
global lamp = nil

func scene_b(name, dx, dy, dz)
    gfx.clear(0, 0, 0)
    gfx.ambient(0.1)
    if lamp == nil then
        lamp = gfx.light("dir", dx, dy, dz, Color(1, 1, 1))
    else
        lamp.setDir(dx, dy, dz)
    end
    gfx.begin3d(cam)
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    gfx.sphere(0, 0, 0, 4)
    gfx.end3d()
    gfx.screenshot(SHOT + name)
end

func check_b_front()
    var s = image.load(SHOT + "b1.png")
    assert(grey(s, 60, 45) > 0.8)                      ## facing the light
    assert(grey(s, 60 + 43, 45) < grey(s, 60, 45) - 0.1)    ## the rim turns away from it
    assert(grey(s, 5, 5) == 0)                         ## no sphere there: nothing is drawn
    image.free(s)
end

func check_b_side()
    var s = image.load(SHOT + "b2.png")
    assert(grey(s, 60 - 25, 45) > grey(s, 60 + 25, 45) + 0.3)   ## light travelling to +x lights the left side
    image.free(s)
end

## The highlight is its own setting: a half-bright sphere facing the light, whose centre is where the
## highlight lands. The light is already on (scene B), and the setting is put back to its default after.
func scene_specular(name, strength, shininess)
    gfx.clear(0, 0, 0)
    gfx.ambient(0.1)
    lamp.setDir(0, 0, -1)
    gfx.specular(strength, shininess)
    gfx.begin3d(cam)
    gfx.noStroke()
    gfx.fill(0.5, 0.5, 0.5)
    gfx.sphere(0, 0, 0, 4)
    gfx.end3d()
    gfx.screenshot(SHOT + name)
    gfx.specular()
end

func check_specular()
    var none = image.load(SHOT + "b3.png")
    var soft = image.load(SHOT + "b4.png")
    var tight = image.load(SHOT + "b5.png")
    assert(near(grey(none, 60, 45), 0.55))                      ## the diffuse light alone: 0.5 x (0.1 + 1)
    assert(near(grey(soft, 60, 45), 0.85))                      ## plus the highlight, 0.3 at its peak
    assert(near(grey(tight, 60, 45), 0.85))                     ## as strong at the peak...
    assert(grey(soft, 60 + 8, 45) > grey(tight, 60 + 8, 45) + 0.05)   ## ...but narrower: less of it off the peak
    assert(grey(tight, 60 + 8, 45) >= grey(none, 60 + 8, 45) - 0.01)
    image.free(none)
    image.free(soft)
    image.free(tight)
    expect(refusal(func() gfx.specular(-1) end), "gfx.specular: the strength must be 0 or more")
    expect(refusal(func() gfx.specular(math.sqrt(-1)) end), "gfx.specular: the strength must be 0 or more")
    expect(refusal(func() gfx.specular(1, math.sqrt(-1)) end), "gfx.specular: the shininess must be at least 1")
    expect(refusal(func() gfx.specular(1, 0) end), "gfx.specular: the shininess must be at least 1")
    expect(refusal(func() gfx.specular("a") end), "gfx.specular: argument 1 expected number, got string")
end

## Relief drawn from the texture: a lit sphere wrapped in the two-by-two pattern, whose colours differ in
## brightness, so that the edges between them become steps that the light catches.
func scene_bump(name, height, textured)
    gfx.clear(0, 0, 0)
    gfx.ambient(0.1)
    lamp.setDir(0.5, 0.5, -1)
    gfx.bump(height, height)
    gfx.begin3d(cam)
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    if textured then
        gfx.texture(pattern)
    end
    gfx.sphere(0, 0, 0, 4)
    gfx.noTexture()
    gfx.end3d()
    gfx.screenshot(SHOT + name)
    gfx.bump()
end

func differing(a, b)
    var n = 0
    for y = 20, 70 do
        for x = 25, 95 do
            if math.abs(grey(a, x, y) - grey(b, x, y)) > 0.03 then
                n += 1
            end
        end
    end
    return n
end

func check_bump()
    var flat = image.load(SHOT + "b6.png")
    var bumpy = image.load(SHOT + "b7.png")
    var plain = image.load(SHOT + "b8.png")
    var blank = image.load(SHOT + "b9.png")
    var differ = differing(flat, bumpy)
    assert(differ > 50, "the relief changed {differ} pixels")
    assert(differing(plain, blank) == 0, "the relief marked a surface that has no texture")
    image.free(plain)
    image.free(blank)
    assert(grey(flat, 5, 5) == 0 and grey(bumpy, 5, 5) == 0)      ## nothing is drawn off the sphere
    image.free(flat)
    image.free(bumpy)
    expect(refusal(func() gfx.bump(-1) end), "gfx.bump: the height must be 0 or more")
    expect(refusal(func() gfx.bump(math.sqrt(-1)) end), "gfx.bump: the height must be 0 or more")
    expect(refusal(func() gfx.bump(1, -1) end), "gfx.bump: the grain must be 0 or more")
    expect(refusal(func() gfx.bump("a") end), "gfx.bump: argument 1 expected number, got string")
end

## ── scene C: textures, flat ────────────────────────────────────────────────
func scene_c()
    lamp.enable(false)
    gfx.ambient(1)                                ## light off, ambient full: the colours as painted
    gfx.clear(0, 0, 0)
    gfx.begin3d(cam)
    gfx.noStroke()
    gfx.fill(1, 1, 1)
    gfx.texture(pattern)
    gfx.push()
    gfx.rotateX(90)
    gfx.plane(-3, 0, 0, 4, 4)                     ## a textured plane facing the camera
    gfx.pop()
    gfx.noTexture()
    gfx.fill(1, 0, 0)
    gfx.cube(3, 0, 0, 3, 3, 3)                    ## untextured again
    gfx.end3d()
    gfx.screenshot(SHOT + "c.png")
end

func check_c()
    var s = image.load(SHOT + "c.png")
    ## the four colours of the pattern are all there, each over a quarter of the plane
    assert(count(s, 8, 20, 62, 70, 1, 0, 0) > 100)
    assert(count(s, 8, 20, 62, 70, 0, 1, 0) > 100)
    assert(count(s, 8, 20, 62, 70, 0, 0, 1) > 100)
    assert(count(s, 8, 20, 62, 70, 1, 1, 0) > 100)
    assert(count(s, 75, 20, 115, 70, 1, 0, 0) > 200)
    assert(count(s, 75, 20, 115, 70, 0, 1, 0) == 0)
    image.free(s)
end

## ── scene D: atlas tiles, chunks, transparency and a terrain mesh ─────────
global cam2 = nil

func scene_d_setup()
    cam2 = gfx.camera(0, 6, 8, 0, 0, 0)
    gfx.tileset(atlas, 2, 1)
    gfx.tiles(0, 1, 0)                            ## top: tile 0 (red), sides: tile 1 (green)
    gfx.beginChunk()
    gfx.fill(1, 1, 1)
    gfx.cube(-2, 1, 0, 2, 2, 2)
    gfx.tile(1)
    gfx.cube(2, 1, 0, 2, 2, 2)                    ## the one tile everywhere: green
    var block = gfx.endChunk()
    chunk = block
    gfx.beginChunk()
    gfx.fill(0, 0, 1, 0.5)
    gfx.plane(0, 0.2, 3, 6, 2)
    water = gfx.endChunk()
    ground = gfx.heightfield({cols: 2, rows: 2, x: -4, z: -4, cell: 4,
        heights: [0, 0, 0, 0, 0.5, 0, 0, 0, 0],
        colors: [Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5),
                 Color(0.5, 0.5, 0.5), Color(1, 1, 1), Color(0.5, 0.5, 0.5),
                 Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.5)]})
end

func scene_d()
    gfx.clear(0, 0, 0)
    gfx.begin3d(cam2)
    ## A chunk is drawn with the atlas bound at that moment as its texture: the terrain and the water carry
    ## no tile, so they are drawn with no atlas (a handle without an id unbinds it).
    gfx.tileset({}, 1, 1)
    gfx.drawChunk(ground)
    gfx.tileset(atlas, 2, 1)
    gfx.drawChunk(chunk)
    gfx.tileset({}, 1, 1)
    gfx.drawChunkAlpha(water)
    gfx.end3d()
    gfx.screenshot(SHOT + "d.png")
end

func check_d()
    assert(chunk.count == 2 and chunk.wcount == 0 and chunk.idw == 0)
    assert(water.wcount == 1 and water.count == 0 and water.id <> nil)
    assert(near(gfx.terrainHeight(0, 0), 0.5))
    assert(near(gfx.terrainHeight(-4, -4), 0))
    assert(gfx.terrainHeight(50, 50) == nil)
    assert(ground.r > 0 and ground.x == 0 and ground.z == 0)
    var s = image.load(SHOT + "d.png")
    assert(count(s, 0, 0, 119, 89, 1, 0, 0) > 50)      ## the tops of the first cube: tile 0
    assert(count(s, 0, 0, 119, 89, 0, 1, 0) > 100)     ## the sides: tile 1
    assert(count(s, 0, 0, 119, 89, 0.5, 0.5, 0.5) > 100)   ## the terrain
    image.free(s)
end

## ── scene E: models, wires, transforms and quaternions ────────────────────
global cube_model = nil

func scene_e()
    gfx.clear(0, 0, 0)
    cube_model = gfx.model(MODELS + "rubik.glb")
    var size = gfx.modelSize(cube_model)
    assert(size.w > 0 and size.h > 0 and size.d > 0 and size.radius > size.w / 2)
    var eye = gfx.camera(size.cx, size.cy, size.cz + gfx.fitDistance(size.radius), size.cx, size.cy, size.cz)
    gfx.begin3d(eye)
    gfx.fill(1, 1, 1)
    gfx.noStroke()
    gfx.drawModel(cube_model, 0, 0, 0, 1)
    gfx.drawModel(gfx.model(MODELS + "rubik.glb"), 0, 0, 0)
    gfx.end3d()
    gfx.screenshot(SHOT + "e.png")
end

func check_e()
    var s = image.load(SHOT + "e.png")
    assert(count(s, 0, 0, 119, 89, 0, 0, 0) < 120 * 90 - 1500)   ## the model covers a good part of the picture
    image.free(s)
end

## Wires use the stroke, solids the fill; the transforms move a solid as the 2D ones move a rectangle.
func scene_f()
    gfx.clear(0, 0, 0)
    gfx.begin3d(cam)
    gfx.stroke(1, 0, 0)
    gfx.line3d(-5, -3, 0, -1, -3, 0)
    gfx.stroke(0, 1, 0)
    gfx.strokeSize(20)                            ## a point is a sphere of strokeSize * 0.015, a line a tube of * 0.02
    gfx.point3d(0, -3, 0)
    gfx.strokeSize(2)
    gfx.grid(4, 1)                                ## drawn in its own grey, edge-on from here: one line
    gfx.noStroke()
    gfx.fill(1, 1, 0)
    gfx.push()
    gfx.translate(3, 2, 0)
    gfx.rotateY(45)
    gfx.rotateZ(10)
    gfx.rotate(10, 0, 1, 0)
    gfx.scale(1, 2, 1)
    gfx.cube(0, 0, 0, 1, 1, 1)
    gfx.pop()
    gfx.fill(0, 1, 1)
    gfx.push()
    gfx.translate(-3, 2, 0)
    gfx.rotateQuat(gfx.quatAxis(0, 0, 1, 45))
    gfx.cube(0, 0, 0, 2, 0.5, 0.5)
    gfx.pop()
    gfx.end3d()
    assert(gfx.inFrustum(0, 0, 0) == true)
    assert(gfx.inFrustum(0, 0, 0, 1) == true)
    assert(gfx.inFrustum(500, 0, 0) == false)
    assert(gfx.inFrustum(0, 0, 500, 2) == false)
    gfx.screenshot(SHOT + "f.png")
end

func check_f()
    var s = image.load(SHOT + "f.png")
    assert(count(s, 0, 74, 50, 80, 1, 0, 0) > 30)      ## the red line
    assert(count(s, 54, 72, 66, 84, 0, 1, 0) > 10)     ## the point
    assert(count(s, 30, 43, 90, 47, 0.75, 0.75, 0.75) > 30)   ## the grid
    assert(count(s, 80, 0, 115, 40, 1, 1, 0) > 100)    ## the transformed cube, tall and turned
    assert(count(s, 10, 0, 45, 40, 0, 1, 1) > 100)     ## the cube turned by the quaternion
    image.free(s)
end

## ── scene G: wires, an animated tile, a chunk slot reused, a block left open ─
func scene_g()
    gfx.clear(0, 0, 0)
    gfx.begin3d(cam)
    gfx.noFill()
    gfx.stroke(1, 1, 1)
    gfx.cube(-3, 2, 0, 1.5, 1.5, 1.5)
    gfx.sphere(0, 2, 0, 1)
    gfx.cylinder(3, 2, 0, 0.7, 1.5)
    gfx.cone(-3, -1.5, 0, 0.8, 1.6)
    gfx.torus(0, -1.5, 0, 0.8, 0.25)
    gfx.plane(3, -1.5, 0, 1.5, 1.5)
    gfx.tileAnim(0, 0.2, 2, 4, 0.05)
    gfx.tileAnim(-1)
    gfx.freeChunk(chunk)                          ## its slot is the first free one when the next chunk is placed
    gfx.beginChunk()
    gfx.noStroke()
    gfx.fill(0, 1, 0)
    gfx.cube(0, 0, 0, 1, 1, 1)
    var again = gfx.endChunk()
    assert(again.count == 1)
    ## No end3d(): the engine closes the block at the end of draw().
    gfx.screenshot(SHOT + "g.png")
end

func check_g()
    var s = image.load(SHOT + "g.png")
    assert(count(s, 0, 0, 119, 89, 1, 1, 1) > 100)     ## the wires
    assert(count(s, 0, 0, 119, 89, 0, 0, 0) > 120 * 90 - 1500)
    image.free(s)
end

## ── scene H: a chunk draws exactly what the same calls draw at once ────────
func turnedShapes()
    gfx.noStroke()
    gfx.fill(1, 0, 0)
    gfx.push()
    gfx.translate(-2, 1, 0)
    gfx.rotateZ(30)
    gfx.scale(1, 0.5, 1)
    gfx.cube(0, 0, 0, 3, 1, 1)
    gfx.pop()
    gfx.fill(0, 1, 0)
    gfx.sphere(2, 1, 0, 1)
    gfx.translate(0, -2, 0)                       ## bare: it carries on to what follows
    gfx.fill(0, 0, 1)
    gfx.cone(-2, 0, 0, 1, 1.5)
end

func turnedGlass()
    gfx.fill(1, 1, 0, 0.5)
    gfx.rotateX(60)
    gfx.plane(2, 0, 0, 2, 2)
    gfx.cube(0, 0, 0, 1, 1, 1)
end

func scene_h(baked)
    gfx.clear(0, 0, 0)
    gfx.noStroke()
    gfx.tileset({}, 1, 1)
    if baked then
        gfx.push()
        gfx.translate(50, 0, 0)                   ## around the recording: no part of it, and still there after it
        gfx.beginChunk()
        turnedShapes()
        turnedGlass()
        var shapes = gfx.endChunk()
        gfx.fill(1, 1, 1)
        gfx.rect(-50, 0, 5, 5)
        gfx.pop()
        assert(shapes.count == 3 and shapes.wcount == 2)
        gfx.beginChunk()
        gfx.fill(1, 0, 0)
        gfx.sphere(0, 0, 0, 9)
        gfx.freeChunk(gfx.endChunk())
        gfx.beginChunk()
        var empty = gfx.endChunk()                ## nothing of the chunk before it
        assert(empty.count == 0 and empty.wcount == 0)
        gfx.beginChunk()
        gfx.cube(0, 0, 0, 1, 1, 1)
        gfx.freeChunk(gfx.endChunk())
        assert(gfx.endChunk().count == 0)         ## an end without a beginning gives nothing back
        gfx.begin3d(cam)
        gfx.drawChunk(empty)
        gfx.drawChunk(shapes)
        gfx.drawChunkAlpha(shapes)
        gfx.end3d()
    else
        gfx.fill(1, 1, 1)
        gfx.rect(0, 0, 5, 5)
        gfx.begin3d(cam)
        turnedShapes()
        gfx.end3d()
        gfx.begin3d(cam)                          ## the glass last, as drawChunkAlpha has it
        gfx.translate(0, -2, 0)
        turnedGlass()
        gfx.end3d()
    end
    ## A chunk's transparent part, empty or not, gives the script's blending back.
    gfx.beginChunk()
    gfx.fill(1, 1, 1, 0.5)
    gfx.cube(0, 0, 500, 1, 1, 1)                  ## behind the camera
    var unseen = gfx.endChunk()
    gfx.beginChunk()
    var nothing = gfx.endChunk()
    assert(unseen.id == 0 and nothing.id == 0 and nothing.idw == 0)      ## no slot for what is empty
    for i, c in [unseen, nothing] do
        gfx.blendMode("add")
        gfx.fill(1, 0, 0)
        gfx.rect(90 + 10 * i, 0, 5, 5)
        if baked then
            gfx.begin3d(cam)
            gfx.drawChunkAlpha(c)
            gfx.end3d()
        end
        gfx.fill(0, 0, 1)
        gfx.rect(90 + 10 * i, 0, 5, 5)
        gfx.blendMode("alpha")
        gfx.freeChunk(c)
    end
    gfx.screenshot(SHOT + (if baked then "h2.png" else "h1.png"))
end

func check_h()
    var a = image.load(SHOT + "h1.png")
    var b = image.load(SHOT + "h2.png")
    var drawn = 0
    var apart = 0
    for y = 0, 89 do
        for x = 0, 119 do
            var ar, ag, ab = image.getPixel(a, x, y)
            var br, bg, bb = image.getPixel(b, x, y)
            drawn += if ar + ag + ab > 0.1 then 1 else 0
            apart += if math.abs(ar - br) + math.abs(ag - bg) + math.abs(ab - bb) > 0.05 then 1 else 0
        end
    end
    assert(drawn > 1500, "{drawn} pixels drawn")
    assert(apart == 0, "{apart} pixels differ between the shapes and their chunk")
    var mr, mg, mb = image.getPixel(b, 102, 2)
    assert(mr == 1 and mb == 1)                   ## red and blue added
    image.free(a)
    image.free(b)
end

func draw()
    frames += 1
    if frames == 1 then
        scene_a()
    elseif frames == 2 then
        check_a()
        scene_b("b1.png", 0, 0, -1)
    elseif frames == 3 then
        check_b_front()
        scene_b("b2.png", 1, 0, 0)
    elseif frames == 4 then
        check_b_side()
        scene_specular("b3.png", 0, 16)
    elseif frames == 5 then
        scene_specular("b4.png", 0.3, 16)
    elseif frames == 6 then
        scene_specular("b5.png", 0.3, 64)
    elseif frames == 7 then
        check_specular()
        scene_bump("b6.png", 0, true)
    elseif frames == 8 then
        scene_bump("b7.png", 3, true)
    elseif frames == 9 then
        scene_bump("b8.png", 0, false)
    elseif frames == 10 then
        scene_bump("b9.png", 3, false)
    elseif frames == 11 then
        check_bump()
        scene_c()
    elseif frames == 12 then
        check_c()
        scene_d_setup()
        scene_d()
    elseif frames == 13 then
        check_d()
        scene_e()
    elseif frames == 14 then
        check_e()
        scene_f()
    elseif frames == 15 then
        check_f()
        scene_g()
    elseif frames == 16 then
        check_g()
        scene_h(false)
    elseif frames == 17 then
        scene_h(true)
    elseif frames == 18 then
        check_h()
        check_new_image()
        check_solids_in_order()
        check_shadows()
        check_torus()
        check_cone_outline()
        check_state()                                  ## last: creating a light turns the lighting on for good
        gfx.quit()
    end
end
