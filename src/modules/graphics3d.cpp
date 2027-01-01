// The 3D: the begin3d block, the solids collected by mesh, the textures and the tiles.
#include "graphics3d_internal.h"
#include "platform/window.h"
#include "graphics_quat.h"
#include "image_module.h"
#include "module_utils.h"
#include "value.h"
#include <algorithm>
#include <cmath>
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

Vec3 vec3_arg(const Value* args, int argc, int i, const char* fn) {
    return {(float)num_arg(args, argc, i, fn), (float)num_arg(args, argc, i + 1, fn), (float)num_arg(args, argc, i + 2, fn)};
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
static std::vector<WaitingGroup> s_waiting_groups;

// Mesh cache keyed by (shape, segments): several resolutions coexist, so a
// push→segments(8)→sphere→pop does not invalidate the 64-segment sphere of the same frame.
static std::map<std::pair<Solid, int>, GpuMesh> s_shape_cache;

static void reset3d_shape_cache() {
    for (auto& kv : s_shape_cache)
        mesh_free(kv.second);
    s_shape_cache.clear();
}

// At the smoothness in force.
static GpuMesh get_shape_mesh(Solid shape) {
    const int segments = gfx_ctx.style.segments;
    GpuMesh& mesh = s_shape_cache[{shape, segments}];
    if (mesh.id == 0)
        mesh = mesh_solid(shape, segments);
    return mesh;
}

// The bucket of (mesh, texture) in `list`, created on demand: N shapes of the same pair are one draw call.
static Bucket3D& bucket_for(std::vector<Bucket3D>& list, GpuMesh mesh, SolidTexture texture) {
    for (Bucket3D& b : list) {
        if (b.mesh.id == mesh.id && b.texture.id == texture.id)
            return b;
    }
    list.push_back(Bucket3D{mesh, texture, {}});
    return list.back();
}

void push_instance(GpuMesh mesh, SolidTexture texture, Vec3 pos, Vec3 size, Rgba color) {
    if (!gfx_ctx.chunk.open && !gfx_ctx.view3d.open)
        return;
    // Its own size and place, THEN the transform in force, captured here: each instance freezes its own.
    const Mat4 local = mat_combined(mat_scaling(size.x, size.y, size.z), mat_translation(pos.x, pos.y, pos.z));
    std::vector<Bucket3D>& list = !gfx_ctx.chunk.open ? s_buckets : color.a < 250 ? gfx_ctx.chunk.alpha : gfx_ctx.chunk.opaque;
    // A baked group ignores the texture: it is white, or the atlas, plus a per-instance colour.
    Bucket3D& b = bucket_for(list, mesh, gfx_ctx.chunk.open ? SolidTexture{} : texture);
    b.copies.places.push_back(mat_combined(local, gfx_ctx.transform));
    push_color(b.copies.colors, color);
    b.copies.tiles.insert(b.copies.tiles.end(), gfx_atlas.current, gfx_atlas.current + 3);
}

static void push_solid(Solid shape, Vec3 pos, Vec3 size, Rgba color) {
    push_instance(get_shape_mesh(shape), image_solid_texture(gfx_ctx.style.tex3d), pos, size, color);
}

void gfx_wait_for_shadows(const WaitingGroup& group) {
    s_waiting_groups.push_back(group);
}

void gfx_draw_waiting_group(int id) {
    for (const WaitingGroup& g : s_waiting_groups) {
        if (g.id == id) {
            flush3d_buckets();
            return;
        }
    }
}

void gfx_solids_begin() {
    const View3D& v = gfx_ctx.view3d;
    solids_begin(v.seen, v.eye, gfx_lighting, gfx_atlas.sheet, v.time);
}

// Before the window closes or serves another program, whose own would take the numbers of these.
void reset3d_graphics_state() {
    reset3d_shape_cache();
    reset3d_models();
    reset3d_chunks();
    gfx_ctx.style.tex3d = 0;
}

// What the lamp must see, for the shadows of what the camera sees as far as they show: a square field around that part of the view.
static Mat4 lamp_view(float* side) {
    const View3D& v = gfx_ctx.view3d;
    const Vec3 ahead{-v.view.m[2], -v.view.m[6], -v.view.m[10]};
    const float reach = gfx_lighting.shadows;
    const float across = 1.0f / v.projection.m[0];
    const float up = 1.0f / v.projection.m[5];
    const float spread = across * across + up * up;
    float middle;
    float radius;
    if (v.projection.m[15] == 1.0f) {   // an orthographic camera
        middle = reach * 0.5f;
        radius = std::sqrt(spread + middle * middle);
    } else {   // the sphere through the eye and the far corners, or around these when they are wide apart
        middle = std::min(reach * (1.0f + spread) * 0.5f, reach);
        radius = spread < 1.0f ? middle : reach * std::sqrt(spread);
    }
    const Vec3 center{v.eye.x + ahead.x * middle, v.eye.y + ahead.y * middle, v.eye.z + ahead.z * middle};
    const Vec3 along = normalized(gfx_lighting.target - gfx_lighting.position);
    const Vec3 upwards = std::fabs(along.y) > 0.99f ? Vec3{0.0f, 0.0f, 1.0f} : Vec3{0.0f, 1.0f, 0.0f};
    const Mat4 view = mat_view(Vec3{}, along, upwards);
    // Moved by whole texels only, or the edges would crawl as the camera goes.
    const float texel = 2.0f * radius / (float)k_shadow_pixels;
    const float x = std::floor((view.m[0] * center.x + view.m[4] * center.y + view.m[8] * center.z) / texel) * texel;
    const float y = std::floor((view.m[1] * center.x + view.m[5] * center.y + view.m[9] * center.z) / texel) * texel;
    const float z = -(view.m[2] * center.x + view.m[6] * center.y + view.m[10] * center.z);
    *side = 2.0f * radius;
    // Seen from far before the field: a solid much wider than it, lit aslant, must be whole there (see shadow.vert).
    return mat_combined(view, mat_ortho(x - radius, x + radius, y - radius, y + radius, z - 256.0f * radius, z + radius));
}

static void draw_buckets() {
    for (const Bucket3D& b : s_buckets)
        solids_draw(b.mesh, b.texture, b.copies);
}

// What waits, as the lamp sees it. False when no shadow is to be shown.
static bool draw_shadow_map() {
    float side = 0.0f;
    if (!gfx_has_shadows())
        return false;
    const Mat4 lamp = lamp_view(&side);
    if (!shadows_begin(lamp, side, gfx_lighting.shadows, gfx_atlas.sheet))
        return false;
    for (const WaitingGroup& g : s_waiting_groups) {
        if (!g.alpha)
            draw_group_parts(g);
    }
    draw_buckets();
    shadows_end();
    return true;
}

void flush3d_buckets() {
    if (s_buckets.empty() && s_waiting_groups.empty())
        return;
    const bool shadows = draw_shadow_map();
    const View3D& v = gfx_ctx.view3d;
    for (const WaitingGroup& g : s_waiting_groups) {
        draw_blend(g.blend);
        solids_begin(v.seen, v.eye, g.lighting, g.sheet, v.time, shadows);
        draw_group_parts(g);
        solids_end();
    }
    gfx_apply_blend_mode();
    if (!s_buckets.empty()) {
        solids_begin(v.seen, v.eye, gfx_lighting, gfx_atlas.sheet, v.time, shadows);
        draw_buckets();
        solids_end();
    }
    s_waiting_groups.clear();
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
    View3D& scene = gfx_ctx.view3d;
    scene.eye = camera.position;
    scene.view = camera_view(camera);
    scene.projection = camera_projection(camera, area_aspect());
    scene.seen = mat_combined(scene.view, scene.projection);
    scene.time = (float)window_time();
    scene.frustum_ready = false;
    draw_scene(scene.view, scene.projection);
    gfx_open_level(Block::SCENE);
    scene.open = true;
    return ctx.ret(Value{});
}

static int gfx_end3d(CallCtx& ctx) {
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
        gfx_ctx.style.tex3d = idv.is_integer() ? (int)idv.as_int() : 0;
    }
    return ctx.ret(Value{});
}

static int gfx_no_texture(CallCtx& ctx) {
    gfx_ctx.style.tex3d = 0;
    return ctx.ret(Value{});
}

// gfx.tileset(img, cols, rows): declares the tile atlas (voxel terrain). A single
// grid texture, sampled tile by tile according to the cube's face.
static int gfx_tileset(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_map()) {
        Value idv = args[0].map_get(Value(std::string("id")));
        gfx_atlas.atlas = idv.is_integer() ? (int)idv.as_int() : 0;
        const GpuTexture atlas = image_texture(gfx_atlas.atlas);
        if (atlas.id != 0) {
            flush3d_buckets();
            texture_sampling(atlas, Sampling::NEAREST);   // crisp pixels, the voxel look
        }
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
    Vec3 pos = vec3_arg(args, argc, 0, "gfx.cube");
    Vec3 size = vec3_arg(args, argc, 3, "gfx.cube");
    if (gfx_ctx.style.has_fill)
        push_solid(Solid::CUBE, pos, size, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_box_wires(pos, size, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.sphere(x,y,z, r): a sphere centred on (x,y,z). Solid if fill (instanced, lit,
// textured), wireframe if stroke (immediate). The unit mesh has radius 0.5.
static int gfx_sphere(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos = vec3_arg(args, argc, 0, "gfx.sphere");
    float r = (float)num_arg(args, argc, 3, "gfx.sphere");
    if (gfx_ctx.style.has_fill)
        push_solid(Solid::SPHERE, pos, Vec3{2.0f * r, 2.0f * r, 2.0f * r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_sphere_wires(pos, r, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// (x,y,z, r, h): a solid of radius r whose base is centred on (x,y,z), of height h (towards +Y) and, for the wireframe, of
// radius r * `top` at its end. Filled if fill (instanced), wireframe if stroke (immediate). One radius only for the
// cylinder, a constraint of the instancing: the unit mesh is frozen at radius 1, height 1.
static int standing_solid(CallCtx& ctx, Solid shape, float top, const char* fn) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos = vec3_arg(args, argc, 0, fn);
    float r = (float)num_arg(args, argc, 3, fn);
    float h = (float)num_arg(args, argc, 4, fn);
    if (gfx_ctx.style.has_fill)
        push_solid(shape, pos, Vec3{r, h, r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_cone_wires(pos, r * top, r, h, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

static int gfx_cylinder(CallCtx& ctx) {
    return standing_solid(ctx, Solid::CYLINDER, 1.0f, "gfx.cylinder");
}

static int gfx_cone(CallCtx& ctx) {
    return standing_solid(ctx, Solid::CONE, 0.0f, "gfx.cone");
}

// gfx.torus(x,y,z, r, tube): a torus centred on (x,y,z), of major radius r and tube radius tube.
// The unit mesh lies in the plane x, y: x and y are scaled on r, and z on tube.
static int gfx_torus(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos = vec3_arg(args, argc, 0, "gfx.torus");
    float r    = (float)num_arg(args, argc, 3, "gfx.torus");
    float tube = (float)num_arg(args, argc, 4, "gfx.torus");
    if (gfx_ctx.style.has_fill)
        push_solid(Solid::TORUS, pos, {r, r, tube / k_torus_tube}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        draw_circle_wire(pos, r, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.plane(x,y,z, sx,sz): a horizontal plane (XZ) centred on (x,y,z), of size sx×sz.
// Instanced and lit (it uses the fill colour, falling back to stroke to stay visible).
static int gfx_plane(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 pos = vec3_arg(args, argc, 0, "gfx.plane");
    float sx = (float)num_arg(args, argc, 3, "gfx.plane");
    float sz = (float)num_arg(args, argc, 4, "gfx.plane");
    if (gfx_ctx.style.has_fill || gfx_ctx.style.has_stroke) {   // nothing to draw without fill or stroke, consistently with cube and sphere
        const Rgba c = gfx_ctx.style.has_fill ? gfx_ctx.style.fill : gfx_ctx.style.stroke;
        push_solid(Solid::PLANE, pos, Vec3{sx, 1.0f, sz}, c);
    }
    return ctx.ret(Value{});
}

// gfx.line3d(x1,y1,z1, x2,y2,z2): a 3D segment, drawn as a cylinder (radius = strokeSize * 0.02).
static int gfx_line3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vec3 a = vec3_arg(args, argc, 0, "gfx.line3d");
    Vec3 b = vec3_arg(args, argc, 3, "gfx.line3d");
    float r = gfx_ctx.style.stroke_size * 0.02f;
    draw_rod(a, b, r, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.point3d(x,y,z): a 3D point, drawn as a small sphere (radius = strokeSize * 0.015).
static int gfx_point3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float r = gfx_ctx.style.stroke_size * 0.015f;
    push_solid(Solid::SPHERE, vec3_arg(args, argc, 0, "gfx.point3d"), {2.0f * r, 2.0f * r, 2.0f * r}, gfx_ctx.style.stroke);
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
