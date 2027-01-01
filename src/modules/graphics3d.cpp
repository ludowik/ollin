// The 3D: the begin3d block, the solids collected by mesh, the textures and the tiles.
#include "graphics3d_internal.h"
#include "platform/window.h"
#include "graphics_quat.h"
#include "image_module.h"
#include "module_utils.h"
#include "value.h"
#include <map>
#include <stdexcept>
#include <string>
#include <vector>

bool gfx_in_3d() {
    return gfx_ctx.view3d.open;
}

// Is argument `i` a colour (an instance of the Color class, which is a map)?
bool is_color_arg(const Value* args, int argc, int i) {
    return argc > i && (args[i].is_map() || args[i].is_class());
}

// Argument `i` as a colour, white when it is missing or not a colour.
Rgba color_arg_or_white(const Value* args, int argc, int i) {
    return is_color_arg(args, argc, i) ? gfx_to_color(args[i]) : k_white;
}

// A colour as four floats in [0;1], the way every instance and uniform carries it.
void color_to_floats(Rgba c, float* out) {
    out[0] = c.r / 255.0f;
    out[1] = c.g / 255.0f;
    out[2] = c.b / 255.0f;
    out[3] = c.a / 255.0f;
}

static void push_color(std::vector<float>& out, Rgba c) {
    float f[4];
    color_to_floats(c, f);
    out.insert(out.end(), f, f + 4);
}

// The camera is a first-class value (a map) built by gfx.camera; begin3d/end3d
// bracket the 3D drawing inside draw(). The shapes follow the fill/stroke state exactly
// as the 2D primitives do (solid if fill, wireframe if stroke, both if both). Depth is
// cleared by a gfx.clear(opaque colour) at the start of the frame.

// A number stored in a map under `key`, or `def` when it is missing or not a number.
double map_number_or(const Value& map, const char* key, double def) {
    Value f = map.map_get(Value(std::string(key)));
    return f.is_number() ? f.as_num() : def;
}

// A numeric flag stored in a map: true when the field is a non-zero number.
bool map_flag(const Value& map, const char* key) {
    return map_number_or(map, key, 0.0) != 0.0;
}

// Tested on the FLOAT values the shader and the view get: 1e-46 is not zero as a double and is as a float.
bool is_null_direction(double x, double y, double z) {
    return (float)x == 0.0f && (float)y == 0.0f && (float)z == 0.0f;
}
static std::vector<Bucket3D> s_buckets;

// Mesh cache keyed by (shape, segments): several resolutions coexist, so a
// push→segments(8)→sphere→pop does not invalidate the 64-segment sphere of the same frame.
static std::map<std::pair<Solid, int>, GpuMesh> s_shape_cache;

static void reset3d_shape_cache() {
    for (auto& kv : s_shape_cache)
        mesh_free(kv.second);
    s_shape_cache.clear();
}

GpuMesh get_shape_mesh(Solid shape) {
    const int segments = gfx_ctx.style.segments;
    GpuMesh& mesh = s_shape_cache[{shape, segments}];
    if (mesh.id == 0)
        mesh = mesh_solid(shape, segments);
    return mesh;
}

// The bucket of (mesh, texture) in `list`, created on demand: N shapes of the same pair are one draw call.
static Bucket3D& bucket_for(std::vector<Bucket3D>& list, GpuMesh mesh, unsigned int texture) {
    for (Bucket3D& b : list) {
        if (b.mesh.id == mesh.id && b.texture.id == texture)
            return b;
    }
    list.push_back(Bucket3D{mesh, SolidTexture{texture, image_gl_flipped(texture)}, {}});
    return list.back();
}

void push_instance(GpuMesh mesh, unsigned int texture, Vec3 pos, Vec3 size, Rgba color) {
    // Its own size and place, THEN the transform in force, captured here: each instance freezes its own.
    const Mat4 local = mat_combined(mat_scaling(size.x, size.y, size.z), mat_translation(pos.x, pos.y, pos.z));
    std::vector<Bucket3D>& list = !gfx_ctx.chunk.open ? s_buckets : color.a < 250 ? gfx_ctx.chunk.alpha : gfx_ctx.chunk.opaque;
    // A baked group ignores the texture: it is white, or the atlas, plus a per-instance colour.
    Bucket3D& b = bucket_for(list, mesh, gfx_ctx.chunk.open ? 0 : texture);
    b.copies.places.push_back(mat_combined(local, gfx_ctx.transform));
    push_color(b.copies.colors, color);
    b.copies.tiles.insert(b.copies.tiles.end(), gfx_atlas.current, gfx_atlas.current + 3);
}

void gfx_solids_begin() {
    const View3D& v = gfx_ctx.view3d;
    solids_begin(mat_combined(v.view, v.projection), v.camera.position, gfx_lighting, gfx_atlas.sheet, (float)window_time());
}

// Before the window closes or serves another program, whose own would take the numbers of these.
void reset3d_graphics_state() {
    reset3d_shape_cache();
    reset3d_models();
    reset3d_chunks();
    s_buckets.clear();
    gfx_ctx.view3d.open = false;
    gfx_ctx.style.tex3d = 0;
    gfx_atlas = Tiles{};
}

void flush3d_buckets() {
    if (s_buckets.empty())
        return;
    gfx_solids_begin();
    for (const Bucket3D& b : s_buckets)
        solids_draw(b.mesh, b.texture, b.copies);
    solids_end();
    s_buckets.clear();
}

void end3d_internal() {
    if (!gfx_ctx.view3d.open) {
        return;
    }
    gfx_close_inside(Block::SCENE);
    flush3d_buckets();
    draw_flat();
    gfx_close_level();
    gfx_ctx.view3d.open = false;
}

static int gfx_begin3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.begin3d: expected a camera (gfx.camera)");
    const Viewpoint camera = camera_from_map(args[0], "gfx.begin3d");
    end3d_internal();
    gfx_ctx.view3d.camera = camera;
    s_buckets.clear();
    gfx_ctx.view3d.view = camera_view(camera);
    gfx_ctx.view3d.projection = camera_projection(camera, area_aspect());
    draw_scene(gfx_ctx.view3d.view, gfx_ctx.view3d.projection);
    gfx_ctx.view3d.frustum_ready = false;
    gfx_open_level(Block::SCENE);
    gfx_ctx.view3d.open = true;
    return ctx.ret(Value{});
}

static int gfx_end3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    if (gfx_ctx.view3d.open && !gfx_innermost(Block::SCENE))
        throw std::runtime_error("gfx.end3d: a chunk is being recorded, call gfx.endChunk first");
    end3d_internal();   // idempotent
    return ctx.ret(Value{});
}

// gfx.grid(slices, spacing): a ground grid (XZ plane) centred on the origin. Its
// grey is fixed (it uses neither fill nor stroke).
static int gfx_grid(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    int slices = argc > 0 ? gfx_to_int(args[0]) : 10;
    float spacing = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.grid") : 1.0f;
    draw_ground_grid(slices, spacing);
    return ctx.ret(Value{});
}

// gfx.texture(img) / gfx.noTexture(): the current 3D texture (an image handle).
static int gfx_texture(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_map()) {
        Value idv = args[0].map_get(Value(std::string("id")));
        gfx_ctx.style.tex3d = idv.is_integer() ? image_texture((int)idv.as_int()).id : 0;
    }
    return ctx.ret(Value{});
}

static int gfx_no_texture(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_ctx.style.tex3d = 0;
    return ctx.ret(Value{});
}

// gfx.tileset(img, cols, rows): declares the tile atlas (voxel terrain). A single
// grid texture, sampled tile by tile according to the cube's face.
static int gfx_tileset(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_map()) {
        Value idv = args[0].map_get(Value(std::string("id")));
        const GpuTexture atlas = idv.is_integer() ? image_texture((int)idv.as_int()) : GpuTexture{};
        gfx_atlas.atlas = atlas.id;
        gfx_atlas.flipped = image_gl_flipped(atlas.id);
        if (atlas.id != 0)
            texture_sampling(atlas, Sampling::NEAREST);   // crisp pixels, the voxel look
    }
    gfx_atlas.sheet.grid[0] = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.tileset") : 1.0f;
    gfx_atlas.sheet.grid[1] = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.tileset") : 1.0f;
    return ctx.ret(Value{});
}

// gfx.tiles(top, side, bottom): tiles of the next cube (state, like fill).
static int gfx_tiles(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    gfx_atlas.current[0] = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tiles") : -1.0f;
    gfx_atlas.current[1] = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.tiles") : gfx_atlas.current[0];
    gfx_atlas.current[2] = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.tiles") : gfx_atlas.current[1];
    return ctx.ret(Value{});
}

// gfx.tile(t): the same tile on all six faces (a shorthand). tile(-1) = none.
static int gfx_tile(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float t = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tile") : -1.0f;
    gfx_atlas.current[0] = t;
    gfx_atlas.current[1] = t;
    gfx_atlas.current[2] = t;
    return ctx.ret(Value{});
}

// gfx.tileAnim(t [, scroll, speed, frequency, amplitude]): a tile whose UV scrolls and
// ripples over time (water). -1 = none. The four optional parameters tune the ripple
// (defaults give a water look); the spatial phase is in world coordinates.
static int gfx_tile_anim(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    gfx_atlas.sheet.animated = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tileAnim") : -1.0f;
    if (argc > 1) {
        gfx_atlas.sheet.ripple[0] = (float)num_arg(args, argc, 1, "gfx.tileAnim");
    }
    if (argc > 2) {
        gfx_atlas.sheet.ripple[1] = (float)num_arg(args, argc, 2, "gfx.tileAnim");
    }
    if (argc > 3) {
        gfx_atlas.sheet.ripple[2] = (float)num_arg(args, argc, 3, "gfx.tileAnim");
    }
    if (argc > 4) {
        gfx_atlas.sheet.ripple[3] = (float)num_arg(args, argc, 4, "gfx.tileAnim");
    }
    return ctx.ret(Value{});
}

// gfx.cube(x,y,z, w,h,l): a cube centred on (x,y,z). Solid if fill (instanced, lit,
// textured), edges if stroke (immediate, unlit).
static int gfx_cube(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos{(float)num_arg(args, argc, 0, "gfx.cube"), (float)num_arg(args, argc, 1, "gfx.cube"),
                (float)num_arg(args, argc, 2, "gfx.cube")};
    Vec3 size{(float)num_arg(args, argc, 3, "gfx.cube"), (float)num_arg(args, argc, 4, "gfx.cube"),
                 (float)num_arg(args, argc, 5, "gfx.cube")};
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(Solid::CUBE), gfx_ctx.style.tex3d, pos, size, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_box_wires(pos, size, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.sphere(x,y,z, r): a sphere centred on (x,y,z). Solid if fill (instanced, lit,
// textured), wireframe if stroke (immediate). The unit mesh has radius 0.5.
static int gfx_sphere(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos{(float)num_arg(args, argc, 0, "gfx.sphere"), (float)num_arg(args, argc, 1, "gfx.sphere"),
                (float)num_arg(args, argc, 2, "gfx.sphere")};
    float r = (float)num_arg(args, argc, 3, "gfx.sphere");
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(Solid::SPHERE), gfx_ctx.style.tex3d, pos, Vec3{2.0f * r, 2.0f * r, 2.0f * r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_sphere_wires(pos, r, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.cylinder(x,y,z, r, h): a cylinder, (x,y,z) being the centre of the base, of
// radius r and height h (towards +Y). Solid if fill (instanced), wireframe if stroke
// (immediate). Single-radius, a constraint of the instancing: the unit mesh is frozen at radius 1, height 1.
static int gfx_cylinder(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos{(float)num_arg(args, argc, 0, "gfx.cylinder"), (float)num_arg(args, argc, 1, "gfx.cylinder"),
                (float)num_arg(args, argc, 2, "gfx.cylinder")};
    float r = (float)num_arg(args, argc, 3, "gfx.cylinder");
    float h = (float)num_arg(args, argc, 4, "gfx.cylinder");
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(Solid::CYLINDER), gfx_ctx.style.tex3d, pos, Vec3{r, h, r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_cone_wires(pos, r, r, h, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.cone(x,y,z, r, h): a cone, (x,y,z) being the centre of the base, of radius r and height h (towards +Y).
static int gfx_cone(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos{(float)num_arg(args, argc, 0, "gfx.cone"), (float)num_arg(args, argc, 1, "gfx.cone"),
                (float)num_arg(args, argc, 2, "gfx.cone")};
    float r = (float)num_arg(args, argc, 3, "gfx.cone");
    float h = (float)num_arg(args, argc, 4, "gfx.cone");
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(Solid::CONE), gfx_ctx.style.tex3d, pos, Vec3{r, h, r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_cone_wires(pos, r, 0.0f, h, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.torus(x,y,z, r, tube): a torus centred on (x,y,z), of major radius r and tube radius tube.
// The unit mesh has r=0.5 and tube=0.25, hence a uniform scale with tube/r fixed at 0.5.
// To expose the two parameters independently, X and Z scale on r, and Y on tube.
static int gfx_torus(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos{(float)num_arg(args, argc, 0, "gfx.torus"), (float)num_arg(args, argc, 1, "gfx.torus"),
                (float)num_arg(args, argc, 2, "gfx.torus")};
    float r    = (float)num_arg(args, argc, 3, "gfx.torus");
    float tube = (float)num_arg(args, argc, 4, "gfx.torus");
    // Mesh: major=1 (XY), tube=0.3 (Z), hence XY scaled by r and Z by tube/0.3.
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(Solid::TORUS), gfx_ctx.style.tex3d, pos, {r, r, tube / 0.3f}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_circle_wire(pos, r, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.plane(x,y,z, sx,sz): a horizontal plane (XZ) centred on (x,y,z), of size sx×sz.
// Instanced and lit (it uses the fill colour, falling back to stroke to stay visible).
static int gfx_plane(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos{(float)num_arg(args, argc, 0, "gfx.plane"), (float)num_arg(args, argc, 1, "gfx.plane"),
                (float)num_arg(args, argc, 2, "gfx.plane")};
    float sx = (float)num_arg(args, argc, 3, "gfx.plane");
    float sz = (float)num_arg(args, argc, 4, "gfx.plane");
    if (gfx_ctx.style.has_fill || gfx_ctx.style.has_stroke) {   // nothing to draw without fill or stroke, consistently with cube and sphere
        const Rgba c = gfx_ctx.style.has_fill ? gfx_ctx.style.fill : gfx_ctx.style.stroke;
        push_instance(get_shape_mesh(Solid::PLANE), gfx_ctx.style.tex3d, pos, Vec3{sx, 1.0f, sz}, c);
    }
    return ctx.ret(Value{});
}

// gfx.line3d(x1,y1,z1, x2,y2,z2): a 3D segment, drawn as a cylinder (radius = strokeSize * 0.02).
static int gfx_line3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 a{(float)num_arg(args, argc, 0, "gfx.line3d"), (float)num_arg(args, argc, 1, "gfx.line3d"),
              (float)num_arg(args, argc, 2, "gfx.line3d")};
    Vec3 b{(float)num_arg(args, argc, 3, "gfx.line3d"), (float)num_arg(args, argc, 4, "gfx.line3d"),
              (float)num_arg(args, argc, 5, "gfx.line3d")};
    float r = gfx_ctx.style.stroke_size * 0.02f;
    draw_rod(a, b, r, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.point3d(x,y,z): a 3D point, drawn as a small sphere (radius = strokeSize * 0.015).
static int gfx_point3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float x = (float)num_arg(args, argc, 0, "gfx.point3d");
    float y = (float)num_arg(args, argc, 1, "gfx.point3d");
    float z = (float)num_arg(args, argc, 2, "gfx.point3d");
    float r = gfx_ctx.style.stroke_size * 0.015f;
    push_instance(get_shape_mesh(Solid::SPHERE), gfx_ctx.style.tex3d, {x, y, z}, {2.0f * r, 2.0f * r, 2.0f * r}, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.rotateQuat(q): applies the quaternion q's rotation in the current transformation
// stack — like rotate/rotateX-Y-Z but from a Quat.
static int gfx_rotate_quat(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.rotateQuat: expected a Quat (gfx.quat…)");
    gfx_transform(mat_of(quat_from_instance(args[0], "gfx.rotateQuat")));
    return ctx.ret(Value{});
}

// Called every frame by reset_styles, on the 2D side.
void reset3d_frame_state() {
    // Once per FRAME, not per chunk drawn: the two chunk draws asked per call and
    // image_gl_flipped scans every image, which is a hundred scans a frame for one texture. Asked
    // here and not only at tileset() time, because a script may paint the atlas by RENDERING into
    // it after declaring it, which changes the answer.
    if (gfx_atlas.atlas != 0)
        gfx_atlas.flipped = image_gl_flipped(gfx_atlas.atlas);
    gfx_atlas.no_tile();
}

// Registers the 3D builtins in the graphics module (called by make_graphics_module).
void register3d_graphics(Value& m) {
    m.map_set(Value(std::string("begin3d")), Value::make_builtin(with_area<gfx_begin3d>));
    m.map_set(Value(std::string("end3d")), Value::make_builtin(with_area<gfx_end3d>));
    m.map_set(Value(std::string("texture")), Value::make_builtin(gfx_texture));
    m.map_set(Value(std::string("noTexture")), Value::make_builtin(gfx_no_texture));
    m.map_set(Value(std::string("tileset")), Value::make_builtin(with_area<gfx_tileset>));
    m.map_set(Value(std::string("tiles")), Value::make_builtin(gfx_tiles));
    m.map_set(Value(std::string("tile")), Value::make_builtin(gfx_tile));
    m.map_set(Value(std::string("tileAnim")), Value::make_builtin(gfx_tile_anim));
    m.map_set(Value(std::string("grid")), Value::make_builtin(with_area<gfx_grid>));
    m.map_set(Value(std::string("cube")), Value::make_builtin(with_area<gfx_cube>));
    m.map_set(Value(std::string("sphere")), Value::make_builtin(with_area<gfx_sphere>));
    m.map_set(Value(std::string("cylinder")), Value::make_builtin(with_area<gfx_cylinder>));
    m.map_set(Value(std::string("cone")), Value::make_builtin(with_area<gfx_cone>));
    m.map_set(Value(std::string("torus")), Value::make_builtin(with_area<gfx_torus>));
    m.map_set(Value(std::string("plane")), Value::make_builtin(with_area<gfx_plane>));
    m.map_set(Value(std::string("line3d")), Value::make_builtin(with_area<gfx_line3d>));
    m.map_set(Value(std::string("point3d")), Value::make_builtin(with_area<gfx_point3d>));
    m.map_set(Value(std::string("rotateQuat")), Value::make_builtin(with_area<gfx_rotate_quat>));
    register_camera(m);
    register_light(m);
    register_models(m);
    register_chunks(m);
    register_quat(m);   // quat / quatAxis / quatEuler (the Quat class, graphics_quat.cpp)
}
