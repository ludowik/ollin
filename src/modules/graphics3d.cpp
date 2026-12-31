// Module graphics — 3D PART. The 2D drawing, the window and render loop, the styles and the
// transforms live in graphics_module.cpp; the boundary between the two units is
// graphics_internal.h. Compiled only in the raylib/WASM builds.
#include "graphics_internal.h"
#include "../paths.h"
#include "shader_sources.h"
#include "graphics_quat.h"
#include "image_module.h"
#include "module_utils.h"
#include "value.h"
#include "vm.h"
#include <raylib.h>
#include <rlgl.h>
#include <raymath.h>
#include <cmath>
#include <cstdio>
#include <map>
#include <stdexcept>
#include <string>
#include <vector>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#endif

// 3D state private to this unit.
// s_in_3d: true between begin3d and end3d. s_cur_tex3d: current 3D texture
// (0 = white), reset every frame by reset3d_frame_state().
static bool s_in_3d = false;

bool gfx_in_3d() {
    return s_in_3d;
}
static unsigned int s_cur_tex3d = 0;

// Tile atlas (voxel terrain): one texture as a grid (cols×rows). Each cube carries a
// triple of tiles (top/side/bottom); the shader picks according to the normal and samples
// the atlas. s_cur_tile = tiles of the next cube (state, like fill); -1 = no tile
// (plain colour / ordinary texture0).
static unsigned int s_atlas_texid = 0;
// Whether the atlas's rows are bottom-up, answered ONCE when the atlas is declared: the two chunk
// draws asked per call, and image_gl_flipped scans every image — a hundred scans a frame for a
// texture that cannot change until the next tileset().
static bool s_atlas_flipped = false;
static float s_atlas_grid[2] = {1.0f, 1.0f};
static float s_cur_tile[3] = {-1.0f, -1.0f, -1.0f};
// Is argument `i` a colour (an instance of the Color class, which is a map)?
static bool is_color_arg(const Value* args, int argc, int i) {
    return argc > i && (args[i].is_map() || args[i].is_class());
}

// Argument `i` as a colour, white when it is missing or not a colour.
static Color color_arg_or_white(const Value* args, int argc, int i) {
    return is_color_arg(args, argc, i) ? gfx_to_color(args[i]) : WHITE;
}

// A colour as four floats in [0;1], the way every instance and uniform carries it.
static void color_to_floats(Color c, float* out) {
    out[0] = c.r / 255.0f;
    out[1] = c.g / 255.0f;
    out[2] = c.b / 255.0f;
    out[3] = c.a / 255.0f;
}

// A colour as the r/g/b/a fields (0..1) of a map — how a Light instance carries its colour.
static void set_color_fields(Value& map, Color c) {
    map.map_set(Value(std::string("r")), Value(c.r / 255.0));
    map.map_set(Value(std::string("g")), Value(c.g / 255.0));
    map.map_set(Value(std::string("b")), Value(c.b / 255.0));
    map.map_set(Value(std::string("a")), Value(c.a / 255.0));
}

static void push_color(std::vector<float>& out, Color c) {
    float f[4];
    color_to_floats(c, f);
    out.insert(out.end(), f, f + 4);
}

static float s_anim_tile = -1.0f;   // the animated tile, whose UV scrolls, water for one; -1 means none
// Ripple parameters of the animated tile: {scroll, wave speed, spatial frequency,
// amplitude}. Defaults give a water look; tunable through gfx.tileAnim(t, ...).
static float s_anim_params[4] = {0.09f, 1.6f, 8.0f, 0.045f};

// 3D display rests DIRECTLY on raylib's API (Camera3D / BeginMode3D…).
// The camera is a first-class value (a map) built by gfx.camera; begin3d/end3d
// bracket the 3D drawing inside draw(). The shapes follow the fill/stroke state exactly
// as the 2D primitives do (solid if fill, wireframe if stroke, both if both). Depth is
// cleared by a gfx.clear(opaque colour) at the start of the frame (ClearBackground
// clears the colour buffer AND the depth buffer, through rlClearScreenBuffers).

// A number stored in a map under `key`, or `def` when it is missing or not a number.
static double map_number_or(const Value& map, const char* key, double def) {
    Value f = map.map_get(Value(std::string(key)));
    return f.is_number() ? f.as_num() : def;
}

// A numeric flag stored in a map: true when the field is a non-zero number.
static bool map_flag(const Value& map, const char* key) {
    return map_number_or(map, key, 0.0) != 0.0;
}

// Tested on the FLOAT values the shader and the view get: 1e-46 is not zero as a double and is as a float.
static bool is_null_direction(double x, double y, double z) {
    return (float)x == 0.0f && (float)y == 0.0f && (float)z == 0.0f;
}

static Camera3D read_camera(const Value& v) {
    auto get = [&](const char* k, double def) -> float { return (float)map_number_or(v, k, def); };
    bool ortho = map_flag(v, "ortho");
    Camera3D cam{};
    cam.position = Vector3{get("px", 0), get("py", 0), get("pz", 0)};
    cam.target = Vector3{get("tx", 0), get("ty", 0), get("tz", 0)};
    cam.up = Vector3{get("ux", 0), get("uy", 1), get("uz", 0)};
    cam.fovy = get("fovy", ortho ? 10.0f : 45.0f);
    cam.projection = ortho ? CAMERA_ORTHOGRAPHIC : CAMERA_PERSPECTIVE;
    return cam;
}

// Rebuilds a raylib Camera3D from the map handle (gfx.camera). Default up = +Y,
// perspective projection, raylib's default near/far. Reading the camera out of its map is most of the cost
// of a call that projects a point, and a script projects a few thousand a frame through ONE camera: the
// last one read is kept, as long as the map has not changed (a version of 0 is a map never written to,
// which says nothing about what it held before).
static Camera3D camera_from_map(const Value& v, const char* fn) {
    static const Map* s_map = nullptr;
    static uint64_t s_version = 0;
    static Camera3D s_camera{};
    if (!v.is_map())
        throw std::runtime_error(std::string(fn) + ": expected a camera (gfx.camera)");
    const Map* map = v.mptr;
    if (map != s_map || map->version != s_version || map->version == 0) {
        s_camera = read_camera(v);
        s_map = map;
        s_version = map->version;
    }
    return s_camera;
}

// Camera class (native, like Color).
// A camera is a class INSTANCE (a map with a class) carrying px,py,pz (position),
// tx,ty,tz (target) and fovy. Since an instance is still a T_MAP, camera_from_map reads
// it unchanged. The methods MUTATE self in place (a camera is mutable between frames)
// and return self, so calls chain.
static double cam_field(const Value& self, const char* k) {
    return map_number_or(self, k, 0.0);
}

// cam.setPos(x,y,z): sets the camera position.
static int cam_set_pos(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    self.map_set(Value(std::string("px")), Value(num_arg(args, argc, 1, "Camera.setPos")));
    self.map_set(Value(std::string("py")), Value(num_arg(args, argc, 2, "Camera.setPos")));
    self.map_set(Value(std::string("pz")), Value(num_arg(args, argc, 3, "Camera.setPos")));
    return ctx.ret(self);
}

// cam.lookAt(x,y,z): aims the camera at the target point (x,y,z).
static int cam_look_at(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    self.map_set(Value(std::string("tx")), Value(num_arg(args, argc, 1, "Camera.lookAt")));
    self.map_set(Value(std::string("ty")), Value(num_arg(args, argc, 2, "Camera.lookAt")));
    self.map_set(Value(std::string("tz")), Value(num_arg(args, argc, 3, "Camera.lookAt")));
    return ctx.ret(self);
}

// cam.setUp(x,y,z): what is up on the screen, a hint that need not be square to the view (camera_axes).
static int cam_set_up(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    double x = num_arg(args, argc, 1, "Camera.setUp");
    double y = num_arg(args, argc, 2, "Camera.setUp");
    double z = num_arg(args, argc, 3, "Camera.setUp");
    if (is_null_direction(x, y, z)) {
        throw std::runtime_error("Camera.setUp: (0, 0, 0) is no direction");
    }
    self.map_set(Value(std::string("ux")), Value(x));
    self.map_set(Value(std::string("uy")), Value(y));
    self.map_set(Value(std::string("uz")), Value(z));
    return ctx.ret(self);
}

// cam.move(dx,dy,dz): translates the camera AND its target by the same delta, so the
// viewing direction is preserved (a sideways or forward move of the viewpoint).
static int cam_move(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    double dx = num_arg(args, argc, 1, "Camera.move");
    double dy = num_arg(args, argc, 2, "Camera.move");
    double dz = num_arg(args, argc, 3, "Camera.move");
    self.map_set(Value(std::string("px")), Value(cam_field(self, "px") + dx));
    self.map_set(Value(std::string("py")), Value(cam_field(self, "py") + dy));
    self.map_set(Value(std::string("pz")), Value(cam_field(self, "pz") + dz));
    self.map_set(Value(std::string("tx")), Value(cam_field(self, "tx") + dx));
    self.map_set(Value(std::string("ty")), Value(cam_field(self, "ty") + dy));
    self.map_set(Value(std::string("tz")), Value(cam_field(self, "tz") + dz));
    return ctx.ret(self);
}

// cam.zoom(factor): multiplies the size of the visible world (ortho: fovy *= factor;
// perspective: moves the position along the viewing axis).
static int cam_zoom(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    double factor = num_arg(args, argc, 1, "Camera.zoom");
    if (factor <= 0.0) return ctx.ret(self);
    bool ortho = map_flag(self, "ortho");
    if (ortho) {
        double fovy = cam_field(self, "fovy");
        self.map_set(Value(std::string("fovy")), Value(std::max(0.01, fovy * factor)));
    } else {
        double tx = cam_field(self, "tx"), ty = cam_field(self, "ty"), tz = cam_field(self, "tz");
        double px = cam_field(self, "px"), py = cam_field(self, "py"), pz = cam_field(self, "pz");
        double dx = px - tx, dy = py - ty, dz = pz - tz;
        self.map_set(Value(std::string("px")), Value(tx + dx * factor));
        self.map_set(Value(std::string("py")), Value(ty + dy * factor));
        self.map_set(Value(std::string("pz")), Value(tz + dz * factor));
    }
    return ctx.ret(self);
}

// cam.orbit(angle, radius [, height]): puts the camera in orbit around its target, on a
// circle of the XZ plane. `angle` is in RADIANS (composable with elapsedTime and
// math.cos/sin). The optional `height` is the altitude ABOVE the target (by default the
// current height is kept).
static int cam_orbit(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    double angle = num_arg(args, argc, 1, "Camera.orbit");
    double radius = num_arg(args, argc, 2, "Camera.orbit");
    double tx = cam_field(self, "tx");
    double ty = cam_field(self, "ty");
    double tz = cam_field(self, "tz");
    double py = (argc > 3) ? ty + num_arg(args, argc, 3, "Camera.orbit") : cam_field(self, "py");
    self.map_set(Value(std::string("px")), Value(tx + std::cos(angle) * radius));
    self.map_set(Value(std::string("py")), Value(py));
    self.map_set(Value(std::string("pz")), Value(tz + std::sin(angle) * radius));
    return ctx.ret(self);
}

static Vector3 camera_forward(const Camera3D& camera) {
    return Vector3Normalize(Vector3Subtract(camera.target, camera.position));
}

// The camera's own axes, unit vectors: where it looks (forward), what is to the right of the screen and what
// is up on it. The up the camera was given is only a hint (it need not be square to the view): `up` here is
// the axis it implies, square to both. A target equal to the position, or an up along the view, leaves the
// axes that cannot be worked out as null vectors.
struct CameraAxes {
    Vector3 forward;
    Vector3 right;
    Vector3 up;
};

static CameraAxes camera_axes(const Value& self) {
    Camera3D camera = camera_from_map(self, "Camera");
    CameraAxes axes;
    axes.forward = camera_forward(camera);
    axes.right = Vector3Normalize(Vector3CrossProduct(axes.forward, camera.up));
    axes.up = Vector3CrossProduct(axes.right, axes.forward);
    return axes;
}

static Value vector_map(Vector3 v) {
    Value out = Value::make_map();
    out.map_set(Value(std::string("x")), Value((double)v.x));
    out.map_set(Value(std::string("y")), Value((double)v.y));
    out.map_set(Value(std::string("z")), Value((double)v.z));
    return out;
}

// cam.getViewDir() / cam.getRight() / cam.getUp(): one axis of the camera, as a map {x,y,z}.
static int cam_get_view_dir(CallCtx& ctx) {
    return ctx.ret(vector_map(camera_axes(ctx.args[0]).forward));
}

static int cam_get_right(CallCtx& ctx) {
    return ctx.ret(vector_map(camera_axes(ctx.args[0]).right));
}

static int cam_get_up(CallCtx& ctx) {
    return ctx.ret(vector_map(camera_axes(ctx.args[0]).up));
}

// Fills a Camera instance from (px,py,pz, tx,ty,tz [, fovy or size]): what gfx.camera, gfx.cameraOrtho and the
// Camera constructor share, `who` naming the caller in an error. `last_default` is the vertical field of view, or
// the visible height of an orthographic camera, when the call gives none.
static void camera_fill(Value& cam, Value* args, int argc, const char* who, double last_default) {
    static const char* const fields[] = {"px", "py", "pz", "tx", "ty", "tz"};
    for (int i = 0; i < 6; i++)
        cam.map_set(Value(std::string(fields[i])), Value(num_arg(args, argc, i, who)));
    cam.map_set(Value(std::string("fovy")), Value(argc > 6 ? num_arg(args, argc, 6, who) : last_default));
}

// Camera(px,py,pz, tx,ty,tz [, fovy]): the constructor of a perspective camera, the same as gfx.camera.
static int cam_init(CallCtx& ctx) {
    camera_fill(ctx.args[0], ctx.args + 1, ctx.argc - 1, "Camera", 45.0);
    return ctx.ret(Value{});
}

static Value make_camera_class() {
    return MapBuilder(Value::make_class("Camera"))
        .fn("init", cam_init)
        .fn("setPos", cam_set_pos)
        .fn("lookAt", cam_look_at)
        .fn("setUp", cam_set_up)
        .fn("move", cam_move)
        .fn("orbit", cam_orbit)
        .fn("zoom", cam_zoom)
        .fn("getViewDir", cam_get_view_dir)
        .fn("getRight", cam_get_right)
        .fn("getUp", cam_get_up)
        .done();
}

// Shared Camera class, built once and reused by every instance.
Value camera_class() {
    static Value cls = make_camera_class();
    return cls;
}

// gfx.camera(px,py,pz, tx,ty,tz [, fovy]): a Camera class INSTANCE. Looks at
// (tx,ty,tz) from (px,py,pz), up = +Y, fovy = vertical field of view (45° by default).
// Mutable through its methods (setPos/lookAt/setUp/move/orbit/zoom); getViewDir, getRight and getUp return its
// axes {x,y,z}.
static int gfx_camera(CallCtx& ctx) {
    Value cam = Value::make_map();
    cam.set_class(camera_class());
    camera_fill(cam, ctx.args, ctx.argc, "gfx.camera", 45.0);
    return ctx.ret(cam);
}

// gfx.cameraOrtho(px,py,pz, tx,ty,tz [, size]): an orthographic camera. No
// perspective — the visible world is `size` units tall (10 by default). Same methods as
// camera(); zoom() adjusts size.
static int gfx_camera_ortho(CallCtx& ctx) {
    Value cam = Value::make_map();
    cam.set_class(camera_class());
    camera_fill(cam, ctx.args, ctx.argc, "gfx.cameraOrtho", 10.0);
    cam.map_set(Value(std::string("ortho")), Value((int64_t)1));
    return ctx.ret(cam);
}

// Instanced and lit 3D batcher.
// begin3d opens the collection; cube/sphere/… PUSH an instance {transform, tint} into the
// bucket of their (mesh, texture); end3d resolves each bucket into ONE custom
// DrawMeshInstanced (transform + colour PER INSTANCE, through two instance VBOs) with the
// Blinn-Phong shader. N shapes sharing a (mesh, texture) therefore cost one draw call.

enum Shape3D { SH_CUBE = 0, SH_SPHERE = 1, SH_CYLINDER = 2, SH_PLANE = 3, SH_CONE = 4, SH_TORUS = 5, SH_COUNT = 6 };

struct Bucket3D {
    unsigned int vaoId;          // the mesh key: it identifies the GPU mesh, a primitive OR an external model
    Mesh mesh;                   // the mesh to draw: a unit primitive, or one of a model's meshes
    unsigned int texId;
    bool flip_v;                // the texture's rows are bottom-up (painted by image.beginDraw)
    std::vector<Matrix> xforms;
    std::vector<float> colors;   // 4 floats (rgba 0..1) par instance
    std::vector<float> tiles;    // 3 floats per instance (top/side/bottom, -1 = none)
};
static std::vector<Bucket3D> s_buckets;
static Camera3D s_cam3d{};   // the current begin3d block's camera, for viewPos

// External models, declared here because reset3d_graphics_state refers to them (definitions further down).
struct PendingModel {
    std::vector<unsigned char> bytes;
    std::string ext;   // with the dot, e.g. ".obj"
};
static std::map<std::string, PendingModel> s_model_bytes;   // the preloaded bytes, by name
static std::map<std::string, Model> s_model_cache;          // the models loaded into the GPU, lazily

// BAKED instance groups (retained geometry).
// beginChunk/endChunk record shapes ONCE into persistent VBOs; drawChunk redraws them
// every frame in one call per kind of shape, so Ollin no longer has to re-emit each cube every frame
// (per-chunk culling on the script side).
static bool s_recording = false;

// The recorded instances of ONE mesh: an instanced draw repeats a single mesh, so a chunk holds as many of
// these as it has kinds of shapes.
struct Recorded {
    Mesh mesh;
    std::vector<Matrix> xforms;
    std::vector<float> colors;   // 4 floats (rgba 0..1) per instance
    std::vector<float> tiles;    // 3 floats per instance
};
static std::vector<Recorded> s_rec_opaque;
static std::vector<Recorded> s_rec_alpha;   // the instances whose colour is transparent (alpha < 1, water for one)

struct InstPart {
    Mesh mesh;
    unsigned int vbo_x;   // the transforms VBO, persistent
    unsigned int vbo_c;   // the colours VBO, persistent
    unsigned int vbo_t;   // the tiles VBO, persistent, 3 floats per instance
    int count;
};
struct InstGroup {
    std::vector<InstPart> parts;   // empty in a free slot
    // A gfx.heightfield patch (hf_cols > 0) has one part, whose mesh it owns; it draws the shared
    // identity-instance buffers
    // (s_hf_*, never unloaded per group) and had its instance attributes bound into the mesh's VAO once, at
    // creation. The rest is what gfx.terrainHeight reads back: the patch's grid and heights.
    int hf_cols;
    int hf_rows;
    double hf_x;
    double hf_z;
    double hf_cell;
    std::vector<float> hf_heights;
};
static std::vector<InstGroup> s_groups;   // the baked groups (index+1 = id)
// The ONE instance every heightfield patch draws (identity transform, white, no tile): its three
// instance buffers are made once and shared by all patches, instead of three tiny buffers each.
static unsigned int s_hf_vbo_x = 0, s_hf_vbo_c = 0, s_hf_vbo_t = 0;
static std::vector<int> s_free_groups;    // freed slots, reusable, which bounds s_groups while streaming

// Gives a group's GPU buffers back and forgets them. The heightfield patches' instance buffers are the
// shared ones and stay; their mesh was built for the patch, so it goes with it (the unit cubes, shared,
// never do).
static void release_group_gpu(InstGroup& g) {
    for (InstPart& part : g.parts) {
        if (g.hf_cols > 0) {
            UnloadMesh(part.mesh);
        } else {
            rlUnloadVertexBuffer(part.vbo_x);
            rlUnloadVertexBuffer(part.vbo_c);
            rlUnloadVertexBuffer(part.vbo_t);
        }
    }
    g.parts.clear();
}
static Matrix s_view3d = MatrixIdentity();   // the view frozen at begin3d, for the solids' MVP; the identity by default, as a fail-safe should a flush precede begin3d
// The six frustum planes (unit normal x,y,z and offset) of s_view3d · s_proj3d, worked out on the
// first inFrustum of a frame instead of at every call: a script culls dozens of blocks a frame.
static float s_frustum[6][4];
static bool s_frustum_ready = false;
static Matrix s_proj3d = MatrixIdentity();   // the perspective projection frozen at begin3d, for inFrustum called OUTSIDE the 3D block, where rlGetMatrixProjection returns the 2D ortho restored by end3d

// Mesh cache keyed by (shape, segments): several resolutions coexist, so a
// push→segments(8)→sphere→pop does not invalidate the 64-segment sphere of the same frame.
static std::map<std::pair<int,int>, Mesh> s_shape_cache;

void reset3d_shape_cache() {
    for (auto& kv : s_shape_cache)
        UnloadMesh(kv.second);
    s_shape_cache.clear();
}

static Mesh get_shape_mesh(int shape) {
    int seg = gfx_segments();
    auto key = std::make_pair(shape, seg);
    auto it = s_shape_cache.find(key);
    if (it != s_shape_cache.end())
        return it->second;
    Mesh mesh{};
    switch (shape) {
        case SH_CUBE:
            mesh = GenMeshCube(1.0f, 1.0f, 1.0f);
            break;
        case SH_SPHERE:
            mesh = GenMeshSphere(0.5f, seg, seg);
            break;
        case SH_CYLINDER:
            mesh = GenMeshCylinder(1.0f, 1.0f, seg);
            break;
        case SH_CONE:
            mesh = GenMeshCone(1.0f, 1.0f, seg);
            break;
        case SH_TORUS:
            // major=1, tube=0.3, size=2 → par_shapes_scale×1 → no shrink
            // The ring lies in the XY plane; XY scale = major radius, Z = tube
            mesh = GenMeshTorus(0.3f, 2.0f, seg, seg);
            break;
        default:
            mesh = GenMeshPlane(1.0f, 1.0f, 1, 1);
            break;
    }
    s_shape_cache[key] = mesh;
    return s_shape_cache[key];
}

// White 1×1 texture: "no texture" yields a white sample, so texture × tint = tint.
static Texture2D s_white_tex{};
static bool s_white_ready = false;
static unsigned int white_tex_id() {
    if (!s_white_ready) {
        Image img = GenImageColor(1, 1, WHITE);
        s_white_tex = LoadTextureFromImage(img);
        UnloadImage(img);
        s_white_ready = true;
    }
    return s_white_tex.id;
}

// Lighting state (phase 1: ambient + one directional light). Opt-in: as long as no light
// or ambient is set, the render is FLAT (white ambient, light off).
static bool s_lighting_used = false;
static float s_amb3d[4] = {0.15f, 0.15f, 0.15f, 1.0f};
static bool s_light_on = false;
static int s_light_type = 0;   // 0 = directional, 1 = point
static Vector3 s_light_pos = {0.0f, 0.0f, 0.0f};
static Vector3 s_light_tgt = {0.0f, -1.0f, 0.0f};
static float s_light_col[4] = {1.0f, 1.0f, 1.0f, 1.0f};

// Instanced Blinn-Phong shader (per-instance transform and colour) plus a texture.
static Shader s_lit{};
static bool s_lit_ready = false;
static int s_loc_vertcolor = -1;
static int s_loc_instcolor = -1, s_loc_viewpos = -1, s_loc_ambient = -1;
static int s_loc_insttile = -1, s_loc_atlasgrid = -1, s_loc_utime = -1, s_loc_animtile = -1;
static int s_loc_animparams = -1, s_loc_flipv = -1, s_loc_specular = -1, s_loc_bump = -1;
// The highlight of the light on a surface: how strong, and how narrow (the exponent of the cosine).
static constexpr float k_default_specular_strength = 0.3f;
static constexpr float k_default_specular_shininess = 16.0f;
static float s_specular[2] = {k_default_specular_strength, k_default_specular_shininess};
// Relief drawn from the texture itself (gfx.bump): the height of a white texel, then the height of the grain.
static float s_bump[2] = {0.0f, 0.0f};
static int s_loc_l_en = -1, s_loc_l_type = -1, s_loc_l_pos = -1, s_loc_l_tgt = -1, s_loc_l_col = -1;

// PERSISTENT instance VBOs (transform + colour): reused from one frame to the next
// (updated by glBufferSubData) instead of being created and destroyed for every
// bucket and frame. Capacities are in bytes, and only ever grow.
static unsigned int s_inst_vbo_xform = 0, s_inst_vbo_color = 0, s_inst_vbo_tile = 0;
static int s_inst_cap_xform = 0, s_inst_cap_color = 0, s_inst_cap_tile = 0;

// Creates (first time, or on growth) or updates an instance VBO, and leaves the VBO
// bound on exit, for the rlSetVertexAttribute that follows.
static void upload_instance_vbo(unsigned int& vbo, int& cap, const void* data, int bytes) {
    if (vbo == 0 || bytes > cap) {
        if (vbo != 0)
            rlUnloadVertexBuffer(vbo);
        vbo = rlLoadVertexBuffer(data, bytes, true);   // GL_DYNAMIC_DRAW, and it leaves the buffer bound
        cap = bytes;
    } else {
        rlEnableVertexBuffer(vbo);
        rlUpdateVertexBuffer(vbo, data, bytes, 0);
    }
}

static void load_lit_shader() {
    if (s_lit_ready) {
        return;
    }
    // The GLSL lives in src/shaders/lit.vert and lit.frag, pasted into a generated header at
    // configure time (see CMakeLists). Only the version line, which depends on the target, is
    // added here.
    std::string vs = std::string(k_shader_header) + k_lit_vertex_src;
    std::string fs = std::string(k_shader_header) + k_lit_fragment_src;
    s_lit = LoadShaderFromMemory(vs.c_str(), fs.c_str());
    if (s_lit.locs[SHADER_LOC_VERTEX_INSTANCETRANSFORM] <= 0) {
        s_lit.locs[SHADER_LOC_VERTEX_INSTANCETRANSFORM] = GetShaderLocationAttrib(s_lit, "instanceTransform");
    }
    s_loc_vertcolor = GetShaderLocationAttrib(s_lit, "vertexColor");
    s_loc_instcolor = GetShaderLocationAttrib(s_lit, "instanceColor");
    s_loc_insttile = GetShaderLocationAttrib(s_lit, "instanceTile");
    s_loc_atlasgrid = GetShaderLocation(s_lit, "atlasGrid");
    s_loc_utime = GetShaderLocation(s_lit, "uTime");
    s_loc_animtile = GetShaderLocation(s_lit, "animTile");
    s_loc_animparams = GetShaderLocation(s_lit, "animParams");
    s_loc_flipv = GetShaderLocation(s_lit, "uFlipV");
    s_loc_viewpos = GetShaderLocation(s_lit, "viewPos");
    s_loc_ambient = GetShaderLocation(s_lit, "ambient");
    s_loc_specular = GetShaderLocation(s_lit, "specular");
    s_loc_bump = GetShaderLocation(s_lit, "bump");
    s_loc_l_en = GetShaderLocation(s_lit, "light0.enabled");
    s_loc_l_type = GetShaderLocation(s_lit, "light0.type");
    s_loc_l_pos = GetShaderLocation(s_lit, "light0.position");
    s_loc_l_tgt = GetShaderLocation(s_lit, "light0.target");
    s_loc_l_col = GetShaderLocation(s_lit, "light0.color");
    s_lit_ready = true;
}

// Current bucket for (mesh, current texture), created on demand. Keyed by mesh.vaoId, so
// unit primitives AND the meshes of external models share the same instanced, lit path
// (N shapes of the same (mesh, texture) = one draw call).
static Bucket3D& bucket_for(const Mesh& mesh, unsigned int texId) {
    for (auto& b : s_buckets) {
        if (b.vaoId == mesh.vaoId && b.texId == texId) {
            return b;
        }
    }
    s_buckets.push_back(Bucket3D{mesh.vaoId, mesh, texId, image_gl_flipped(texId), {}, {}, {}});
    return s_buckets.back();
}

// The recording of `mesh` among `parts`, made on its first instance.
static Recorded& recorded_for(std::vector<Recorded>& parts, const Mesh& mesh) {
    for (Recorded& part : parts) {
        if (part.mesh.vaoId == mesh.vaoId) {
            return part;
        }
    }
    parts.push_back(Recorded{mesh, {}, {}, {}});
    return parts.back();
}

// Pushes an instance (its place, the current transform, its colour) into its (mesh, texId) bucket, or into the
// chunk being recorded.
static void push_instance(const Mesh& mesh, unsigned int texId, Vector3 pos, Vector3 size, Color col) {
    // Local placement (scale then translate) THEN the current transform, captured HERE, so
    // that each instance freezes its own. begin3d and beginChunk having opened the transform mode,
    // rlGetMatrixTransform() reflects translate/rotate/scale whether they are bracketed by
    // push/pop or left "bare" (accumulated over the block) — the same semantics as the
    // immediate primitives.
    Matrix local = MatrixMultiply(MatrixScale(size.x, size.y, size.z), MatrixTranslate(pos.x, pos.y, pos.z));
    Matrix placed = MatrixMultiply(local, rlGetMatrixTransform());
    if (s_recording) {
        // texId is ignored: a baked group is a white texture, or the atlas, plus a per-instance colour.
        Recorded& part = recorded_for(col.a < 250 ? s_rec_alpha : s_rec_opaque, mesh);
        part.xforms.push_back(placed);
        push_color(part.colors, col);
        part.tiles.insert(part.tiles.end(), s_cur_tile, s_cur_tile + 3);
        return;
    }
    Bucket3D& b = bucket_for(mesh, texId);
    b.xforms.push_back(placed);
    push_color(b.colors, col);
    b.tiles.insert(b.tiles.end(), s_cur_tile, s_cur_tile + 3);
}

// Activates the lit shader and sets the frame's uniforms (MVP = the view·proj frozen at
// begin3d, camera position, lighting). Returns false if the shader is unavailable.
// Shared by flush_bucket (collected instances) AND draw_chunk (a baked group).
static bool lit_begin_draw() {
    load_lit_shader();
    if (s_lit.id == 0) {
        return false;
    }
    rlEnableShader(s_lit.id);
    // A mesh WITHOUT per-vertex colours leaves attribute location 3 unfed, and OpenGL then serves
    // the generic value, (0, 0, 0, 1) by default: every model would come out black. The constant
    // is posted white once per draw; a mesh that HAS the buffer overrides it from its own VAO.
    if (s_loc_vertcolor >= 0) {
        float white[4] = {1.0f, 1.0f, 1.0f, 1.0f};
        rlSetVertexAttributeDefault(s_loc_vertcolor, white, SHADER_ATTRIB_VEC4, 4);
    }
    Matrix mvp = MatrixMultiply(s_view3d, rlGetMatrixProjection());
    rlSetUniformMatrix(s_lit.locs[SHADER_LOC_MATRIX_MVP], mvp);
    float vp[3] = {s_cam3d.position.x, s_cam3d.position.y, s_cam3d.position.z};
    rlSetUniform(s_loc_viewpos, vp, RL_SHADER_UNIFORM_VEC3, 1);
    float amb[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    int en = 0;
    if (s_lighting_used) {
        amb[0] = s_amb3d[0];
        amb[1] = s_amb3d[1];
        amb[2] = s_amb3d[2];
        amb[3] = s_amb3d[3];
        en = s_light_on ? 1 : 0;
    }
    rlSetUniform(s_loc_ambient, amb, RL_SHADER_UNIFORM_VEC4, 1);
    rlSetUniform(s_loc_specular, s_specular, RL_SHADER_UNIFORM_VEC2, 1);
    rlSetUniform(s_loc_bump, s_bump, RL_SHADER_UNIFORM_VEC2, 1);
    rlSetUniform(s_loc_l_en, &en, RL_SHADER_UNIFORM_INT, 1);
    rlSetUniform(s_loc_l_type, &s_light_type, RL_SHADER_UNIFORM_INT, 1);
    float lp[3] = {s_light_pos.x, s_light_pos.y, s_light_pos.z};
    rlSetUniform(s_loc_l_pos, lp, RL_SHADER_UNIFORM_VEC3, 1);
    float lt[3] = {s_light_tgt.x, s_light_tgt.y, s_light_tgt.z};
    rlSetUniform(s_loc_l_tgt, lt, RL_SHADER_UNIFORM_VEC3, 1);
    rlSetUniform(s_loc_l_col, s_light_col, RL_SHADER_UNIFORM_VEC4, 1);
    if (s_loc_atlasgrid >= 0) {
        rlSetUniform(s_loc_atlasgrid, s_atlas_grid, RL_SHADER_UNIFORM_VEC2, 1);
    }
    if (s_loc_utime >= 0) {
        float tm = (float)GetTime();
        rlSetUniform(s_loc_utime, &tm, RL_SHADER_UNIFORM_FLOAT, 1);
    }
    if (s_loc_animtile >= 0) {
        rlSetUniform(s_loc_animtile, &s_anim_tile, RL_SHADER_UNIFORM_FLOAT, 1);
    }
    if (s_loc_animparams >= 0) {
        rlSetUniform(s_loc_animparams, s_anim_params, RL_SHADER_UNIFORM_VEC4, 1);
    }
    return true;
}

// Binds the instance attributes (transform mat4 = 4 vec4, colour vec4, tiles vec3; divisor 1) from
// VBOs ALREADY FILLED. The VAO is assumed to be active. Shared by lit_bind_instances (a baked
// group) and flush_bucket (shared VBOs).
static void bind_instance_vbos(unsigned int vbo_x, unsigned int vbo_c, unsigned int vbo_t) {
    int loc_t = s_lit.locs[SHADER_LOC_VERTEX_INSTANCETRANSFORM];
    rlEnableVertexBuffer(vbo_x);
    for (unsigned int i = 0; i < 4; i++) {
        rlEnableVertexAttribute(loc_t + i);
        rlSetVertexAttribute(loc_t + i, 4, RL_FLOAT, 0, sizeof(Matrix), i * sizeof(Vector4));
        rlSetVertexAttributeDivisor(loc_t + i, 1);
    }
    rlEnableVertexBuffer(vbo_c);
    if (s_loc_instcolor >= 0) {
        rlEnableVertexAttribute(s_loc_instcolor);
        rlSetVertexAttribute(s_loc_instcolor, 4, RL_FLOAT, 0, 0, 0);
        rlSetVertexAttributeDivisor(s_loc_instcolor, 1);
    }
    if (s_loc_insttile >= 0 && vbo_t != 0) {
        rlEnableVertexBuffer(vbo_t);
        rlEnableVertexAttribute(s_loc_insttile);
        rlSetVertexAttribute(s_loc_insttile, 3, RL_FLOAT, 0, 0, 0);
        rlSetVertexAttributeDivisor(s_loc_insttile, 1);
    }
}

// Same binding, but on the mesh's VAO, which it activates and releases itself.
static void lit_bind_instances(unsigned int vaoId, unsigned int vbo_x, unsigned int vbo_c, unsigned int vbo_t) {
    rlEnableVertexArray(vaoId);
    bind_instance_vbos(vbo_x, vbo_c, vbo_t);
    rlDisableVertexBuffer();
    rlDisableVertexArray();
}

// Instanced draw (shader and attributes already in place). Binds the texture, then draws.
static void lit_draw_instanced(const Mesh& mesh, unsigned int texId, int n, bool flip_v) {
    rlActiveTextureSlot(0);
    rlEnableTexture(texId ? texId : white_tex_id());
    int slot = 0;
    rlSetUniform(s_lit.locs[SHADER_LOC_MAP_DIFFUSE], &slot, RL_SHADER_UNIFORM_INT, 1);
    // An image painted by RENDERING has its rows bottom-up (OpenGL's framebuffer origin), and
    // the 3D path samples the texture directly: without this the picture came out upside down.
    // Set per DRAW, the texture being part of a bucket's key.
    if (s_loc_flipv >= 0) {
        float fv = flip_v ? 1.0f : 0.0f;
        rlSetUniform(s_loc_flipv, &fv, RL_SHADER_UNIFORM_FLOAT, 1);
    }
    rlEnableVertexArray(mesh.vaoId);
    if (mesh.indices != nullptr) {
        rlDrawVertexArrayElementsInstanced(0, mesh.triangleCount * 3, 0, n);
    } else {
        rlDrawVertexArrayInstanced(0, mesh.vertexCount, n);
    }
    rlDisableVertexArray();
    rlActiveTextureSlot(0);
    rlDisableTexture();
}

// Resolves a bucket (the instances collected THIS frame) into ONE instanced call.
static void flush_bucket(const Bucket3D& b) {
    int n = (int)b.xforms.size();
    if (n == 0) {
        return;
    }
    if (!lit_begin_draw()) {
        return;
    }
    Mesh mesh = b.mesh;
    // A reused scratch buffer (no allocation per bucket or frame) plus SHARED persistent
    // instance VBOs (uploaded per frame, not recreated).
    static std::vector<float16> xf;
    xf.resize(n);
    for (int i = 0; i < n; i++) {
        xf[i] = MatrixToFloatV(b.xforms[i]);
    }
    rlEnableVertexArray(mesh.vaoId);
    upload_instance_vbo(s_inst_vbo_xform, s_inst_cap_xform, xf.data(), n * (int)sizeof(float16));
    upload_instance_vbo(s_inst_vbo_color, s_inst_cap_color, b.colors.data(), n * 4 * (int)sizeof(float));
    upload_instance_vbo(s_inst_vbo_tile, s_inst_cap_tile, b.tiles.data(), n * 3 * (int)sizeof(float));
    bind_instance_vbos(s_inst_vbo_xform, s_inst_vbo_color, s_inst_vbo_tile);
    rlDisableVertexBuffer();
    rlDisableVertexArray();
    lit_draw_instanced(mesh, b.texId, n, b.flip_v);
    rlDisableShader();
}

// Gives back the transform that beginChunk set aside.
static void close_recording() {
    if (s_recording) {
        rlPopMatrix();
    }
    s_recording = false;
}

void reset3d_lighting_state() {
    s_specular[0] = k_default_specular_strength;
    s_specular[1] = k_default_specular_shininess;
    s_bump[0] = 0.0f;
    s_bump[1] = 0.0f;
    s_lighting_used = false;
    s_light_on = false;
    s_cur_tex3d = 0;
    s_amb3d[0] = 0.15f;
    s_amb3d[1] = 0.15f;
    s_amb3d[2] = 0.15f;
    s_amb3d[3] = 1.0f;
}

// Frees ALL cached 3D GL resources (shader, unit meshes, white texture, instance VBOs)
// and clears the caches. To be called by gfx_canvas BEFORE destroying the GL context
// (CloseWindow): otherwise the GL ids would survive in the caches and point at objects of
// a context destroyed by the next run (playground), giving corrupt 3D or a crash. This is
// the 3D counterpart of image_reset().
// It only makes GL calls when a context is current (the IsWindowReady guard sits in the
// caller); on the first run the *_ready flags are false, so it is a no-op.
void reset3d_graphics_state() {
    if (s_lit_ready) {
        UnloadShader(s_lit);
        s_lit = Shader{};
        s_lit_ready = false;
    }
    reset3d_shape_cache();
    // Models loaded into the GPU: invalid once the context is destroyed, so we unload them
    // and clear the cache (they are reloaded lazily from the bytes on next use).
    for (auto& kv : s_model_cache) {
        UnloadModel(kv.second);
    }
    s_model_cache.clear();
    // Baked instance groups: their VBOs belong to the context, so we free and clear them
    // (the script bakes them again in setup on the next run).
    for (auto& g : s_groups) {
        release_group_gpu(g);
    }
    if (s_hf_vbo_x) {
        rlUnloadVertexBuffer(s_hf_vbo_x);
        rlUnloadVertexBuffer(s_hf_vbo_c);
        rlUnloadVertexBuffer(s_hf_vbo_t);
        s_hf_vbo_x = 0;
        s_hf_vbo_c = 0;
        s_hf_vbo_t = 0;
    }
    s_groups.clear();
    s_free_groups.clear();
    close_recording();
    s_rec_opaque.clear();
    s_rec_alpha.clear();
    if (s_white_ready) {
        UnloadTexture(s_white_tex);
        s_white_tex = Texture2D{};
        s_white_ready = false;
    }
    if (s_inst_vbo_xform != 0) {
        rlUnloadVertexBuffer(s_inst_vbo_xform);
        s_inst_vbo_xform = 0;
        s_inst_cap_xform = 0;
    }
    if (s_inst_vbo_color != 0) {
        rlUnloadVertexBuffer(s_inst_vbo_color);
        s_inst_vbo_color = 0;
        s_inst_cap_color = 0;
    }
    if (s_inst_vbo_tile != 0) {
        rlUnloadVertexBuffer(s_inst_vbo_tile);
        s_inst_vbo_tile = 0;
        s_inst_cap_tile = 0;
    }
    s_buckets.clear();
    s_in_3d = false;
    s_cur_tex3d = 0;
    s_atlas_texid = 0;
    s_atlas_flipped = false;
    s_atlas_grid[0] = 1.0f;
    s_atlas_grid[1] = 1.0f;
    s_cur_tile[0] = -1.0f;
    s_cur_tile[1] = -1.0f;
    s_cur_tile[2] = -1.0f;
    s_anim_tile = -1.0f;
    s_anim_params[0] = 0.09f;
    s_anim_params[1] = 1.6f;
    s_anim_params[2] = 8.0f;
    s_anim_params[3] = 0.045f;
}

static void flush3d_buckets() {
    // Flush the pending immediate batch (wireframe and grid, drawn during the collection)
    // before our instanced draw calls, so the order stays consistent.
    rlDrawRenderBatchActive();
    for (const auto& b : s_buckets) {
        flush_bucket(b);
    }
    s_buckets.clear();
}

void end3d_internal() {
    if (!s_in_3d) {
        return;
    }
    flush3d_buckets();   // still in Mode3D, so the view and projection matrices are available
    rlPopMatrix();      // closes the transform mode begin3d opened (rlPushMatrix)
    EndMode3D();
    s_in_3d = false;
}

static int gfx_begin3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.begin3d: expected a camera (gfx.camera)");
    s_cam3d = camera_from_map(args[0], "gfx.begin3d");
    s_buckets.clear();
    BeginMode3D(s_cam3d);
    s_view3d = rlGetMatrixModelview();   // the view ALONE, before any transform the user applied
    s_proj3d = rlGetMatrixProjection();  // the perspective projection is frozen, so inFrustum is right even outside the 3D block
    s_frustum_ready = false;
    // Enters rlgl's "transform" mode for the WHOLE 3D block, so that translate/rotate/scale
    // — WITH OR WITHOUT push/pop — write into RLGL.State.transform (world space, read by
    // rlGetMatrixTransform) instead of into the modelview. The instanced solids (baked) AND
    // the immediate primitives (transform_required) then receive the same transform, which is
    // consistent without requiring push/pop. Closed again by end3d_internal's rlPopMatrix.
    rlPushMatrix();
    s_in_3d = true;
    return ctx.ret(Value{});
}

static int gfx_end3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    end3d_internal();   // idempotent
    return ctx.ret(Value{});
}

// gfx.ambient(v | colour): ambient light, which turns the lit mode on.
static int gfx_ambient(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (is_color_arg(args, argc, 0)) {
        color_to_floats(gfx_to_color(args[0]), s_amb3d);
        s_amb3d[3] = 1.0f;
    } else {
        float v = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.ambient") : 0.15f;
        s_amb3d[0] = v;
        s_amb3d[1] = v;
        s_amb3d[2] = v;
        s_amb3d[3] = 1.0f;
    }
    s_lighting_used = true;
    return ctx.ret(Value{});
}

// gfx.specular([strength [, shininess]]): the highlight a light leaves on every lit surface. The
// default is a soft, wide one; a strength of 0 leaves the diffuse light alone, and a larger shininess
// narrows the spot. With no argument the defaults come back.
static int gfx_specular(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    double strength = argc > 0 ? num_arg(args, argc, 0, "gfx.specular") : k_default_specular_strength;
    double shininess = argc > 1 ? num_arg(args, argc, 1, "gfx.specular") : k_default_specular_shininess;
    // Written as the negation of the valid range, so that NaN (which compares false to everything) is refused too.
    if (!(strength >= 0.0)) {
        throw std::runtime_error("gfx.specular: the strength must be 0 or more");
    }
    if (!(shininess >= 1.0)) {
        throw std::runtime_error("gfx.specular: the shininess must be at least 1");
    }
    s_specular[0] = (float)strength;
    s_specular[1] = (float)shininess;
    return ctx.ret(Value{});
}

// gfx.bump([height [, grain]]): relief for the textured surfaces of the 3D block (one setting for the
// whole block, like the light), read from the texture itself — the brighter a texel, the higher it stands, and the light then shades the slopes. Both
// numbers are heights in scene units: how high a white texel stands above a black one, and how high the
// grain is. The grain is fine noise that only shows where a texel is bigger than a screen pixel, to give
// a surface seen close more to look at than the texture holds. Without argument, or with 0, the surface is flat.
static int gfx_bump(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    double height = argc > 0 ? num_arg(args, argc, 0, "gfx.bump") : 0.0;
    double grain = argc > 1 ? num_arg(args, argc, 1, "gfx.bump") : 0.0;
    if (!(height >= 0.0)) {
        throw std::runtime_error("gfx.bump: the height must be 0 or more");
    }
    if (!(grain >= 0.0)) {
        throw std::runtime_error("gfx.bump: the grain must be 0 or more");
    }
    s_bump[0] = (float)height;
    s_bump[1] = (float)grain;
    return ctx.ret(Value{});
}

// Light class (native, like Camera and Color).
// Phase 1: a single active light, directional or point. A Light object carries its own
// configuration (type, direction or position, colour, enabled) and, on every mutation,
// pushes it into the global lighting state (last written wins).

static void refuse_null_direction(double x, double y, double z) {
    if (is_null_direction(x, y, z))
        throw std::runtime_error("gfx.light: a directional light needs a direction, and (0, 0, 0) is none");
}

static void apply_light_from_instance(const Value& self) {
    int type = (int)map_number_or(self, "type", 0);
    float x = (float)map_number_or(self, "dx", 0.0);
    float y = (float)map_number_or(self, "dy", -1.0);
    float z = (float)map_number_or(self, "dz", 0.0);
    // A directional light with a NULL direction is refused: the shader would compute
    // normalize(vec3(0)), which is undefined — measured as "the light contributes nothing" on one
    // driver, but nothing guarantees that elsewhere. A meaningless argument is refused, never
    // silently ignored. A point light has no such case: its position is a place, not a direction.
    if (type == 0)
        refuse_null_direction(x, y, z);
    s_light_type = type;
    if (type == 1) {
        s_light_pos = Vector3{x, y, z};
        s_light_tgt = Vector3{0.0f, 0.0f, 0.0f};
    } else {
        s_light_pos = Vector3{0.0f, 0.0f, 0.0f};
        s_light_tgt = Vector3{x, y, z};
    }
    s_light_col[0] = (float)map_number_or(self, "r", 1.0);
    s_light_col[1] = (float)map_number_or(self, "g", 1.0);
    s_light_col[2] = (float)map_number_or(self, "b", 1.0);
    s_light_col[3] = (float)map_number_or(self, "a", 1.0);
    s_light_on = holds(self.map_get(Value(std::string("enabled"))));
    s_lighting_used = true;
}

// light.setDir(x,y,z): aims a directional light (direction of propagation).
static int light_set_dir(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    double dx = num_arg(args, argc, 1, "Light.setDir");
    double dy = num_arg(args, argc, 2, "Light.setDir");
    double dz = num_arg(args, argc, 3, "Light.setDir");
    refuse_null_direction(dx, dy, dz);   // before any write: a refused call leaves the light as it was
    self.map_set(Value(std::string("type")), Value((int64_t)0));
    self.map_set(Value(std::string("dx")), Value(dx));
    self.map_set(Value(std::string("dy")), Value(dy));
    self.map_set(Value(std::string("dz")), Value(dz));
    apply_light_from_instance(self);
    return ctx.ret(self);
}

static int light_set_pos(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    self.map_set(Value(std::string("type")), Value((int64_t)1));
    self.map_set(Value(std::string("dx")), Value(num_arg(args, argc, 1, "Light.setPos")));
    self.map_set(Value(std::string("dy")), Value(num_arg(args, argc, 2, "Light.setPos")));
    self.map_set(Value(std::string("dz")), Value(num_arg(args, argc, 3, "Light.setPos")));
    apply_light_from_instance(self);
    return ctx.ret(self);
}

// light.setColor(colour): the light's colour.
static int light_set_color(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    if (is_color_arg(args, argc, 1)) {
        set_color_fields(self, gfx_to_color(args[1]));
    }
    apply_light_from_instance(self);
    return ctx.ret(self);
}

// light.enable(bool): turns the light on or off (on by default).
static int light_enable(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    bool on = flag_arg(args, argc, 1, "Light.enable", true);
    self.map_set(Value(std::string("enabled")), Value::make_bool(on));
    apply_light_from_instance(self);
    return ctx.ret(self);
}

// Fills a Light instance from ("dir"|"point", x,y,z [, colour]) and enables it: what gfx.light and the Light
// constructor share, `who` naming the caller in an error. For "dir", (x,y,z) is the direction of propagation; for
// "point", the position.
static void light_fill(Value& inst, Value* args, int argc, const char* who) {
    const std::string name(who);
    // The kind is an IDENTIFIER: anything else used to become "dir" in silence, so a mistyped call
    // lit the scene the wrong way with no word said.
    if (argc > 0 && !args[0].is_string())
        throw std::runtime_error(name + ": expected \"dir\" or \"point\"");
    std::string type = argc > 0 ? args[0].as_string() : "dir";
    if (type != "dir" && type != "point")
        throw std::runtime_error(name + ": unknown kind '" + type + "' — expected \"dir\" or \"point\"");
    float x = (float)num_arg(args, argc, 1, who);
    float y = (float)num_arg(args, argc, 2, who);
    float z = (float)num_arg(args, argc, 3, who);
    Color c = color_arg_or_white(args, argc, 4);
    inst.map_set(Value(std::string("type")), Value((int64_t)(type == "point" ? 1 : 0)));
    inst.map_set(Value(std::string("dx")), Value((double)x));
    inst.map_set(Value(std::string("dy")), Value((double)y));
    inst.map_set(Value(std::string("dz")), Value((double)z));
    set_color_fields(inst, c);
    inst.map_set(Value(std::string("enabled")), Value::make_bool(true));
    apply_light_from_instance(inst);
}

// Light(kind, x,y,z [, colour]): the constructor, the same as gfx.light.
static int light_init(CallCtx& ctx) {
    light_fill(ctx.args[0], ctx.args + 1, ctx.argc - 1, "Light");
    return ctx.ret(Value{});
}

static Value make_light_class() {
    return MapBuilder(Value::make_class("Light"))
        .fn("init", light_init)
        .fn("setDir", light_set_dir)
        .fn("setPos", light_set_pos)
        .fn("setColor", light_set_color)
        .fn("enable", light_enable)
        .done();
}

Value light_class() {
    static Value cls = make_light_class();
    return cls;
}

// gfx.light("dir"|"point", x,y,z [, colour]): creates a Light object and enables it.
static int gfx_light(CallCtx& ctx) {
    Value inst = Value::make_map();
    inst.set_class(light_class());
    light_fill(inst, ctx.args, ctx.argc, "gfx.light");
    return ctx.ret(inst);
}

// gfx.grid(slices, spacing): a ground grid (XZ plane) centred on the origin. Its
// grey is raylib's own and fixed (it uses neither fill nor stroke).
static int gfx_grid(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    int slices = argc > 0 ? gfx_to_int(args[0]) : 10;
    float spacing = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.grid") : 1.0f;
    DrawGrid(slices, spacing);
    return ctx.ret(Value{});
}

// gfx.texture(img) / gfx.noTexture(): the current 3D texture (an image handle).
static int gfx_texture(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_map()) {
        Value idv = args[0].map_get(Value(std::string("id")));
        s_cur_tex3d = idv.is_integer() ? image_gl_texid((int)idv.as_int()) : 0;
    }
    return ctx.ret(Value{});
}

static int gfx_no_texture(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    s_cur_tex3d = 0;
    return ctx.ret(Value{});
}

// gfx.tileset(img, cols, rows): declares the tile atlas (voxel terrain). A single
// grid texture, sampled tile by tile according to the cube's face.
static int gfx_tileset(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_map()) {
        Value idv = args[0].map_get(Value(std::string("id")));
        s_atlas_texid = idv.is_integer() ? image_gl_texid((int)idv.as_int()) : 0;
        s_atlas_flipped = image_gl_flipped(s_atlas_texid);
    }
    s_atlas_grid[0] = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.tileset") : 1.0f;
    s_atlas_grid[1] = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.tileset") : 1.0f;
    if (s_atlas_texid != 0) {
        // Crisp pixels (the voxel look): NEAREST filtering, no mipmap.
        rlTextureParameters(s_atlas_texid, RL_TEXTURE_MAG_FILTER, RL_TEXTURE_FILTER_NEAREST);
        rlTextureParameters(s_atlas_texid, RL_TEXTURE_MIN_FILTER, RL_TEXTURE_FILTER_NEAREST);
    }
    return ctx.ret(Value{});
}

// gfx.tiles(top, side, bottom): tiles of the next cube (state, like fill).
static int gfx_tiles(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    s_cur_tile[0] = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tiles") : -1.0f;
    s_cur_tile[1] = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.tiles") : s_cur_tile[0];
    s_cur_tile[2] = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.tiles") : s_cur_tile[1];
    return ctx.ret(Value{});
}

// gfx.tile(t): the same tile on all six faces (a shorthand). tile(-1) = none.
static int gfx_tile(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float t = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tile") : -1.0f;
    s_cur_tile[0] = t;
    s_cur_tile[1] = t;
    s_cur_tile[2] = t;
    return ctx.ret(Value{});
}

// gfx.tileAnim(t [, scroll, speed, frequency, amplitude]): a tile whose UV scrolls and
// ripples over time (water). -1 = none. The four optional parameters tune the ripple
// (defaults give a water look); the spatial phase is in world coordinates.
static int gfx_tile_anim(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    s_anim_tile = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tileAnim") : -1.0f;
    if (argc > 1) {
        s_anim_params[0] = (float)num_arg(args, argc, 1, "gfx.tileAnim");
    }
    if (argc > 2) {
        s_anim_params[1] = (float)num_arg(args, argc, 2, "gfx.tileAnim");
    }
    if (argc > 3) {
        s_anim_params[2] = (float)num_arg(args, argc, 3, "gfx.tileAnim");
    }
    if (argc > 4) {
        s_anim_params[3] = (float)num_arg(args, argc, 4, "gfx.tileAnim");
    }
    return ctx.ret(Value{});
}

// gfx.cube(x,y,z, w,h,l): a cube centred on (x,y,z). Solid if fill (instanced, lit,
// textured), edges if stroke (immediate, unlit).
static int gfx_cube(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.cube"), (float)num_arg(args, argc, 1, "gfx.cube"),
                (float)num_arg(args, argc, 2, "gfx.cube")};
    Vector3 size{(float)num_arg(args, argc, 3, "gfx.cube"), (float)num_arg(args, argc, 4, "gfx.cube"),
                 (float)num_arg(args, argc, 5, "gfx.cube")};
    if (gfx_has_fill())
        push_instance(get_shape_mesh(SH_CUBE), s_cur_tex3d, pos, size, gfx_fill_color());
    if (gfx_has_stroke())
        DrawCubeWiresV(pos, size, gfx_stroke_color());
    return ctx.ret(Value{});
}

// gfx.sphere(x,y,z, r): a sphere centred on (x,y,z). Solid if fill (instanced, lit,
// textured), wireframe if stroke (immediate). The unit mesh has radius 0.5.
static int gfx_sphere(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.sphere"), (float)num_arg(args, argc, 1, "gfx.sphere"),
                (float)num_arg(args, argc, 2, "gfx.sphere")};
    float r = (float)num_arg(args, argc, 3, "gfx.sphere");
    if (gfx_has_fill())
        push_instance(get_shape_mesh(SH_SPHERE), s_cur_tex3d, pos, Vector3{2.0f * r, 2.0f * r, 2.0f * r}, gfx_fill_color());
    if (gfx_has_stroke())
        DrawSphereWires(pos, r, 16, 16, gfx_stroke_color());
    return ctx.ret(Value{});
}

// gfx.cylinder(x,y,z, r, h): a cylinder, (x,y,z) being the centre of the base, of
// radius r and height h (towards +Y). Solid if fill (instanced), wireframe if stroke
// (immediate). Single-radius, a constraint of the instancing: the unit mesh is frozen at radius 1, height 1.
static int gfx_cylinder(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.cylinder"), (float)num_arg(args, argc, 1, "gfx.cylinder"),
                (float)num_arg(args, argc, 2, "gfx.cylinder")};
    float r = (float)num_arg(args, argc, 3, "gfx.cylinder");
    float h = (float)num_arg(args, argc, 4, "gfx.cylinder");
    if (gfx_has_fill())
        push_instance(get_shape_mesh(SH_CYLINDER), s_cur_tex3d, pos, Vector3{r, h, r}, gfx_fill_color());
    if (gfx_has_stroke())
        DrawCylinderWires(pos, r, r, h, 16, gfx_stroke_color());
    return ctx.ret(Value{});
}

// gfx.cone(x,y,z, r, h): a cone, (x,y,z) being the centre of the base, of radius r and height h (towards +Y).
static int gfx_cone(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.cone"), (float)num_arg(args, argc, 1, "gfx.cone"),
                (float)num_arg(args, argc, 2, "gfx.cone")};
    float r = (float)num_arg(args, argc, 3, "gfx.cone");
    float h = (float)num_arg(args, argc, 4, "gfx.cone");
    if (gfx_has_fill())
        push_instance(get_shape_mesh(SH_CONE), s_cur_tex3d, pos, Vector3{r, h, r}, gfx_fill_color());
    if (gfx_has_stroke())
        DrawCylinderWires(pos, r, 0.0f, h, 16, gfx_stroke_color());
    return ctx.ret(Value{});
}

// gfx.torus(x,y,z, r, tube): a torus centred on (x,y,z), of major radius r and tube radius tube.
// The unit mesh has r=0.5 and tube=0.25, hence a uniform scale with tube/r fixed at 0.5.
// To expose the two parameters independently, X and Z scale on r, and Y on tube.
static int gfx_torus(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.torus"), (float)num_arg(args, argc, 1, "gfx.torus"),
                (float)num_arg(args, argc, 2, "gfx.torus")};
    float r    = (float)num_arg(args, argc, 3, "gfx.torus");
    float tube = (float)num_arg(args, argc, 4, "gfx.torus");
    // Mesh: major=1 (XY), tube=0.3 (Z), hence XY scaled by r and Z by tube/0.3.
    if (gfx_has_fill())
        push_instance(get_shape_mesh(SH_TORUS), s_cur_tex3d, pos, {r, r, tube / 0.3f}, gfx_fill_color());
    if (gfx_has_stroke())
        DrawCircle3D(pos, r, {1, 0, 0}, 90.0f, gfx_stroke_color());
    return ctx.ret(Value{});
}

// gfx.plane(x,y,z, sx,sz): a horizontal plane (XZ) centred on (x,y,z), of size sx×sz.
// Instanced and lit (it uses the fill colour, falling back to stroke to stay visible).
static int gfx_plane(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.plane"), (float)num_arg(args, argc, 1, "gfx.plane"),
                (float)num_arg(args, argc, 2, "gfx.plane")};
    float sx = (float)num_arg(args, argc, 3, "gfx.plane");
    float sz = (float)num_arg(args, argc, 4, "gfx.plane");
    if (gfx_has_fill() || gfx_has_stroke()) {   // nothing to draw without fill or stroke, consistently with cube and sphere
        Color c = gfx_has_fill() ? gfx_fill_color() : gfx_stroke_color();
        push_instance(get_shape_mesh(SH_PLANE), s_cur_tex3d, pos, Vector3{sx, 1.0f, sz}, c);
    }
    return ctx.ret(Value{});
}

// gfx.line3d(x1,y1,z1, x2,y2,z2): a 3D segment, drawn as a cylinder (radius = strokeSize * 0.02).
static int gfx_line3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 a{(float)num_arg(args, argc, 0, "gfx.line3d"), (float)num_arg(args, argc, 1, "gfx.line3d"),
              (float)num_arg(args, argc, 2, "gfx.line3d")};
    Vector3 b{(float)num_arg(args, argc, 3, "gfx.line3d"), (float)num_arg(args, argc, 4, "gfx.line3d"),
              (float)num_arg(args, argc, 5, "gfx.line3d")};
    float r = gfx_stroke_size() * 0.02f;
    DrawCylinderEx(a, b, r, r, 6, gfx_stroke_color());
    return ctx.ret(Value{});
}

// gfx.point3d(x,y,z): a 3D point, drawn as a small sphere (radius = strokeSize * 0.015).
static int gfx_point3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float x = (float)num_arg(args, argc, 0, "gfx.point3d");
    float y = (float)num_arg(args, argc, 1, "gfx.point3d");
    float z = (float)num_arg(args, argc, 2, "gfx.point3d");
    float r = gfx_stroke_size() * 0.015f;
    push_instance(get_shape_mesh(SH_SPHERE), s_cur_tex3d, {x, y, z}, {2.0f * r, 2.0f * r, 2.0f * r}, gfx_stroke_color());
    return ctx.ret(Value{});
}

// gfx.rotateQuat(q): applies the quaternion q's rotation in the current transformation
// stack — like rotate/rotateX-Y-Z but from a Quat. It therefore composes, works with
// push/pop, and applies to instanced solids AS WELL AS immediate ones. rlMultMatrixf
// left-multiplies (like rlRotatef), so the composition is identical.
static int gfx_rotate_quat(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.rotateQuat: expected a Quat (gfx.quat…)");
    Matrix m = QuaternionToMatrix(quat_from_instance(args[0], "gfx.rotateQuat"));
    rlMultMatrixf(MatrixToFloatV(m).v);
    return ctx.ret(Value{});
}

// External models (OBJ, GLTF…).
// raylib has no LoadModel from memory, so we store the preloaded BYTES by name and, on
// first use (once the GL context is ready), write them to the FS and call LoadModel.
// The GPU load is LAZY (after gfx.canvas, hence after InitWindow) and cached. The
// rendering reuses the batcher: draw_model pushes the model's meshes as instances, so
// they get the same lighting, fill and instancing as the primitives.
// (PendingModel, s_model_bytes and s_model_cache are declared above, because
// reset3d_graphics_state refers to them.)

// Preloading from JS or native code: keeps the raw bytes, the GPU load being deferred.
void model_preload_bytes(const std::string& name, std::vector<unsigned char> bytes, const std::string& ext) {
    s_model_bytes[name] = PendingModel{std::move(bytes), ext};
}

void model_preload_reset() {
    s_model_bytes.clear();
}

// Fetches the model `name`, loading it into the GPU on demand. It looks in the cache,
// then in the preloaded bytes (write to the FS, then LoadModel), then as a direct file
// path (native, or an asset written into MEMFS). Returns nullptr if not found or unreadable.
static Model* model_get(const std::string& name) {
    auto c = s_model_cache.find(name);
    if (c != s_model_cache.end()) {
        return &c->second;
    }
    Model m{};
    auto p = s_model_bytes.find(name);
    if (p != s_model_bytes.end()) {
        // raylib's LoadModel reads a FILE, so we write the bytes into the FS (MEMFS on WASM),
        // load them, then clean up the working file.
        std::string path = std::string("ollin_model") + p->second.ext;
        FILE* f = fopen(path.c_str(), "wb");
        if (!f) {
            return nullptr;
        }
        fwrite(p->second.bytes.data(), 1, p->second.bytes.size(), f);
        fclose(f);
        m = LoadModel(path.c_str());
        remove(path.c_str());
    } else {
        // Straight from a path (native, or an asset in MEMFS), searched where asset_candidates
        // says. The file is PROBED before being loaded: a failed LoadModel still allocates a
        // default material to undo, and writes a warning of its own.
        for (const std::string& path : asset_candidates(name)) {
            if (!FileExists(path.c_str()))
                continue;
            m = LoadModel(path.c_str());
            if (m.meshCount > 0)
                break;
            UnloadModel(m);   // the file exists but does not load: try the next place
            m = Model{};
        }
    }
    if (m.meshCount <= 0) {
        UnloadModel(m);
        return nullptr;
    }
    s_model_cache[name] = m;
    return &s_model_cache[name];
}

// gfx.model(name): returns a handle {name} to a preloaded model (or a loadable path).
// It triggers the load, and raises an error if the model cannot be found.
static int gfx_model(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_string()) {
        throw std::runtime_error("gfx.model: expected a model name (string)");
    }
    const std::string& name = args[0].as_string();
    if (!model_get(name)) {
        throw std::runtime_error("gfx.model: model not found or unreadable: " + name);
    }
    Value h = Value::make_map();
    h.map_set(Value(std::string("name")), Value(name));
    return ctx.ret(h);
}

// gfx.drawModel(handle [, x, y, z [, scale]]): inside a begin3d block, pushes the
// model's meshes as instances (current transform · translate · scale, tint = fill), hence
// the batcher's lighting and instancing.
static int gfx_draw_model(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.drawModel: expected a model handle (gfx.model)");
    }
    Value name_v = args[0].map_get(Value(std::string("name")));
    if (!name_v.is_string()) {
        throw std::runtime_error("gfx.drawModel: invalid model handle");
    }
    Model* mdl = model_get(name_v.as_string());
    if (!mdl) {
        throw std::runtime_error("gfx.drawModel: model not found: " + name_v.as_string());
    }
    float x = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.drawModel") : 0.0f;
    float y = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.drawModel") : 0.0f;
    float z = argc > 3 ? (float)num_arg(args, argc, 3, "gfx.drawModel") : 0.0f;
    float s = argc > 4 ? (float)num_arg(args, argc, 4, "gfx.drawModel") : 1.0f;
    Vector3 pos{x, y, z};
    Vector3 size{s, s, s};
    // fill is a GLOBAL tint (a multiplier): a white fill leaves the model its own colours and
    // textures, a coloured fill tints it.
    Color fill = gfx_has_fill() ? gfx_fill_color() : WHITE;
    for (int i = 0; i < mdl->meshCount; i++) {
        // The mesh's material (GLB/GLTF): diffuse texture plus base colour.
        unsigned int texId = s_cur_tex3d;   // by default the current 3D texture, or white
        Color base = WHITE;
        int mi = mdl->meshMaterial ? mdl->meshMaterial[i] : 0;
        if (mdl->materials && mi >= 0 && mi < mdl->materialCount) {
            const MaterialMap& diff = mdl->materials[mi].maps[MATERIAL_MAP_DIFFUSE];
            if (diff.texture.id != 0) {
                texId = diff.texture.id;   // the material's texture, which wins
            }
            base = diff.color;             // baseColorFactor (glTF); white by default, as for OBJ
        }
        // tint = the material's base colour times fill, component by component.
        Color tint{(unsigned char)(base.r * fill.r / 255), (unsigned char)(base.g * fill.g / 255),
                   (unsigned char)(base.b * fill.b / 255), (unsigned char)(base.a * fill.a / 255)};
        push_instance(mdl->meshes[i], texId, pos, size, tint);
    }
    return ctx.ret(Value{});
}

// gfx.modelSize(handle): the model's dimensions (its bounding box), as a map
// { w, h, d, cx, cy, cz, radius }, radius being that of the bounding sphere (half the
// diagonal). To be called ONCE: walking the vertices is not free.
static int gfx_model_size(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.modelSize: expected a model handle (gfx.model)");
    }
    Value name_v = args[0].map_get(Value(std::string("name")));
    if (!name_v.is_string()) {
        throw std::runtime_error("gfx.modelSize: invalid model handle");
    }
    Model* mdl = model_get(name_v.as_string());
    if (!mdl) {
        throw std::runtime_error("gfx.modelSize: model not found: " + name_v.as_string());
    }
    BoundingBox bb = GetModelBoundingBox(*mdl);
    float w = bb.max.x - bb.min.x;
    float h = bb.max.y - bb.min.y;
    float d = bb.max.z - bb.min.z;
    Value r = Value::make_map();
    r.map_set(Value(std::string("w")), Value((double)w));
    r.map_set(Value(std::string("h")), Value((double)h));
    r.map_set(Value(std::string("d")), Value((double)d));
    r.map_set(Value(std::string("cx")), Value((double)((bb.min.x + bb.max.x) * 0.5f)));
    r.map_set(Value(std::string("cy")), Value((double)((bb.min.y + bb.max.y) * 0.5f)));
    r.map_set(Value(std::string("cz")), Value((double)((bb.min.z + bb.max.z) * 0.5f)));
    r.map_set(Value(std::string("radius")), Value((double)(0.5f * std::sqrt(w * w + h * h + d * d))));
    return ctx.ret(r);
}

// Width over height of the drawing area.
static double area_aspect() {
    int sh = GetScreenHeight();
    int sw = GetScreenWidth();
    return (sh > 0 && sw > 0) ? (double)sw / (double)sh : 1.0;
}

// gfx.fitFov(across [, fovy [, most]]): the vertical field of view of a camera that has to show at least
// `across` degrees from side to side. It is `fovy` (45 by default) on an area wide enough for it, and opens as the
// area narrows — a phone held upright — up to `most` (75 by default), past which the picture is bent too much. The
// angles are in degrees.
static int gfx_fit_fov(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    double across = num_arg(args, argc, 0, "gfx.fitFov");
    double fovy = argc > 1 ? num_arg(args, argc, 1, "gfx.fitFov") : 45.0;
    double most = argc > 2 ? num_arg(args, argc, 2, "gfx.fitFov") : 75.0;
    // Written as the negation of the valid range, so that NaN is refused too.
    if (!(across > 0.0 && across < 180.0 && fovy > 0.0 && fovy < 180.0 && most > 0.0 && most < 180.0)) {
        throw std::runtime_error("gfx.fitFov: an angle must be between 0 and 180 degrees");
    }
    double needed = 2.0 * std::atan(std::tan(across * DEG2RAD * 0.5) / area_aspect()) * RAD2DEG;
    return ctx.ret(Value(std::max(fovy, std::min(needed, most))));
}

// gfx.fitDistance(radius [, fovy]): the camera distance at which a sphere of radius
// `radius` fits ENTIRELY in the view, given the current screen RATIO (portrait or
// landscape) and the vertical field of view `fovy` (in degrees, 45 by default). In
// landscape the constraint is vertical, in portrait horizontal, so we take the smaller
// half-angle. Cheap enough to call every frame, which follows screen rotations.
static int gfx_fit_distance(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    double radius = num_arg(args, argc, 0, "gfx.fitDistance");
    double fovy = argc > 1 ? num_arg(args, argc, 1, "gfx.fitDistance") : 45.0;
    double aspect = area_aspect();
    double half_v = fovy * DEG2RAD * 0.5;
    double half_h = std::atan(std::tan(half_v) * aspect);
    double half = half_v < half_h ? half_v : half_h;
    double s = std::sin(half);
    return ctx.ret(Value((s > 1e-4) ? radius / s : radius * 10.0));
}

// gfx.project(camera, x, y, z): where the point (x, y, z) of the scene lands on the screen, seen by
// `camera`: the pixel (x, y) in the drawing area, and the depth, its distance in front of the camera. A
// point behind the camera, or asked before the drawing area exists, has no place on the screen: x and y
// are then nil, and the test to write is on the depth (`depth > 0`). The pixel is raylib's
// own (GetWorldToScreenEx, the projection begin3d gives the solids), taken from the camera given and not
// from the last begin3d, so it answers at any time of the frame and for any camera — which is what lets a
// script draw in 2D what belongs to the 3D scene.
static int gfx_project(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Camera3D camera = camera_from_map(argc > 0 ? args[0] : Value(), "gfx.project");
    float x = (float)num_arg(args, argc, 1, "gfx.project");
    float y = (float)num_arg(args, argc, 2, "gfx.project");
    float z = (float)num_arg(args, argc, 3, "gfx.project");
    Vector3 p = Vector3{x, y, z};
    double depth = Vector3DotProduct(Vector3Subtract(p, camera.position), camera_forward(camera));
    Value sx;
    Value sy;
    // The drawing area in LOGICAL units, the space W and H name: GetScreenWidth() would be in physical pixels.
    // Before gfx.canvas there is none (0 by 0, hence a NaN aspect): no place on the screen either.
    int width = gfx_logical_width();
    int height = gfx_logical_height();
    if ((depth > 0.0 || camera.projection == CAMERA_ORTHOGRAPHIC) && width > 0 && height > 0) {
        Vector2 pixel = GetWorldToScreenEx(p, camera, width, height);
        sx = Value((double)pixel.x);
        sy = Value((double)pixel.y);
    }
    ctx.set_result(0, sx);
    ctx.set_result(1, sy);
    ctx.set_result(2, Value(depth));
    return 3;
}

// gfx.inFrustum(x, y, z [, radius]): is the sphere (centre, radius) at least partly
// INSIDE the current camera's field of view? It answers true (visible) or false (off
// screen), which serves per-chunk culling: only the visible part is drawn. To be called
// INSIDE a begin3d/end3d block, where the frame's view and projection are set. The test
// is exact: the six frustum planes are extracted from view·projection.
static int gfx_in_frustum(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float x = (float)num_arg(args, argc, 0, "gfx.inFrustum");
    float y = (float)num_arg(args, argc, 1, "gfx.inFrustum");
    float z = (float)num_arg(args, argc, 2, "gfx.inFrustum");
    float r = argc > 3 ? (float)num_arg(args, argc, 3, "gfx.inFrustum") : 0.0f;
    if (!s_frustum_ready) {
        // Uses the projection FROZEN at begin3d (s_proj3d), not rlGetMatrixProjection() live:
        // per-chunk culling happens BEFORE begin3d, where the current projection is the 2D ortho
        // restored by the previous end3d, giving a wrong frustum (distant chunks wrongly culled;
        // they "appear" as one draws near).
        Matrix vp = MatrixMultiply(s_view3d, s_proj3d);
        // Rows of VP (clip.x/y/z/w = row · (x,y,z,1)), in raylib's column-major layout.
        float rows[4][4] = {
            {vp.m0, vp.m4, vp.m8, vp.m12},   // clip.x
            {vp.m1, vp.m5, vp.m9, vp.m13},   // clip.y
            {vp.m2, vp.m6, vp.m10, vp.m14},  // clip.z
            {vp.m3, vp.m7, vp.m11, vp.m15},  // clip.w
        };
        // Six planes = row_w ± row_i (left/right, bottom/top, near/far).
        for (int i = 0; i < 3; i++) {
            for (int sgn = 0; sgn < 2; sgn++) {
                float* pl = s_frustum[i * 2 + sgn];
                for (int k = 0; k < 4; k++) {
                    pl[k] = rows[3][k] + (sgn ? -rows[i][k] : rows[i][k]);
                }
                // A degenerate plane is zeroed: 0 < -r is false for any radius, so it never culls.
                float len = std::sqrt(pl[0] * pl[0] + pl[1] * pl[1] + pl[2] * pl[2]);
                for (int k = 0; k < 4; k++) {
                    pl[k] = len >= 1e-6f ? pl[k] / len : 0.0f;
                }
            }
        }
        s_frustum_ready = true;
    }
    for (int i = 0; i < 6; i++) {
        const float* pl = s_frustum[i];
        if (pl[0] * x + pl[1] * y + pl[2] * z + pl[3] < -r) {
            return ctx.ret(Value::make_bool(false));   // entirely on the wrong side of a plane, hence off screen
        }
    }
    return ctx.ret(Value::make_bool(true));
}

// gfx.beginChunk(): starts recording a group of shapes. The gfx.cube(...) calls
// that follow are BAKED, not drawn. To be called in setup, the GL context having to be
// ready, hence after gfx.canvas.
static int gfx_begin_chunk(CallCtx& ctx) {
    // As in begin3d, the push opens rlgl's transform mode. The chunk starts from the identity whatever the
    // transform around it: it is drawn in the scene's coordinates, on frames that know nothing of that one.
    if (!s_recording) {
        rlPushMatrix();
    }
    rlLoadIdentity();
    s_recording = true;
    s_rec_opaque.clear();
    s_rec_alpha.clear();
    return ctx.ret(Value{});
}

// Builds an InstGroup (persistent VBOs) from what was recorded.
static InstGroup build_group(const std::vector<Recorded>& recorded) {
    InstGroup g{};
    for (const Recorded& r : recorded) {
        int count = (int)r.xforms.size();
        std::vector<float16> xf(count);
        for (int i = 0; i < count; i++) {
            xf[i] = MatrixToFloatV(r.xforms[i]);
        }
        InstPart part{};
        part.mesh = r.mesh;
        part.count = count;
        part.vbo_x = rlLoadVertexBuffer(xf.data(), count * (int)sizeof(float16), false);
        part.vbo_c = rlLoadVertexBuffer(r.colors.data(), count * 4 * (int)sizeof(float), false);
        part.vbo_t = rlLoadVertexBuffer(r.tiles.data(), count * 3 * (int)sizeof(float), false);
        g.parts.push_back(part);
    }
    return g;
}

static int group_count(const InstGroup& g) {
    int count = 0;
    for (const InstPart& part : g.parts) {
        count += part.count;
    }
    return count;
}

// Stores a baked group in s_groups, reusing a freed slot when one is available, which
// bounds the growth under endless streaming; otherwise it grows. Returns the 1-based id.
static int place_group(const InstGroup& g) {
    if (!s_free_groups.empty()) {
        int idx = s_free_groups.back();
        s_free_groups.pop_back();
        s_groups[idx] = g;
        return idx + 1;
    }
    s_groups.push_back(g);
    return (int)s_groups.size();
}

// gfx.endChunk(): bakes the recorded shapes into persistent VBOs and returns a handle
// { id, idw, count, wcount }. `id` is the OPAQUE group, `idw` the TRANSPARENT one (water,
// idw = 0 if there is none). It is redrawn every frame: drawChunk (opaque), then, after
// ALL the opaque, drawChunkAlpha (water).
// The handle a script holds for a baked group: the slot ids drawChunk, drawChunkAlpha and freeChunk
// read (the opaque group, the transparent one, 0 for none), and how many instances each holds.
static Value make_chunk_handle(int id, int id_alpha, int count, int count_alpha) {
    Value h = Value::make_map();
    h.map_set(Value(std::string("id")), Value((int64_t)id));
    h.map_set(Value(std::string("idw")), Value((int64_t)id_alpha));
    h.map_set(Value(std::string("count")), Value((int64_t)count));
    h.map_set(Value(std::string("wcount")), Value((int64_t)count_alpha));
    return h;
}

static int gfx_end_chunk(CallCtx& ctx) {
    close_recording();
    InstGroup g = build_group(s_rec_opaque);
    InstGroup w = build_group(s_rec_alpha);
    s_rec_opaque.clear();
    s_rec_alpha.clear();
    int count = group_count(g);
    int count_alpha = group_count(w);
    // No slot for an empty group: freeChunk gives back only the ones that hold something.
    int id_o = count > 0 ? place_group(g) : 0;
    int id_w = count_alpha > 0 ? place_group(w) : 0;
    return ctx.ret(make_chunk_handle(id_o, id_w, count, count_alpha));
}

// gfx.heightfield({cols, rows, x, z, cell, heights, [slopesX, slopesZ, colors]}): a retained
// terrain patch, ONE mesh with four vertices per cell shared with its neighbours, instead of one
// cube per cell (24 vertices, of which only the top four are ever seen). (cols+1)*(rows+1) vertices,
// row by row along x then z, the first at world (x, z) and `cell` apart; `heights`, the optional
// `slopesX`/`slopesZ` (dh/dx, dh/dz per world unit — the vertex normal is (-sx, 1, -sz), so patches
// that hand the same slopes to a shared edge are lit as one surface) and the optional `colors`
// (Color instances, interpolated across the triangles) are flat arrays of that many values. Without
// slopes they are taken from the heights by central differences, which is only seamless inside one
// patch. Each cell is two triangles split on the diagonal from its (-x,-z) corner to its (+x,+z)
// corner — the top face of the unit cube, so a height read back from the same corners (bilinear
// across that triangulation) is exactly what is drawn. The result is a chunk handle: drawChunk,
// freeChunk and inFrustum work on it, and it carries its bounding sphere as x, y, z, r.
static int gfx_heightfield(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    const char* fn = "gfx.heightfield";
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.heightfield: expected a map {cols, rows, x, z, cell, heights, ...}");
    }
    const Value& o = args[0];
    auto num = [&](const char* k) -> double {
        Value v = o.map_get(Value(std::string(k)));
        if (!v.is_number()) {
            throw std::runtime_error(std::string(fn) + ": '" + k + "' must be a number");
        }
        return v.as_num();
    };
    auto arr = [&](const char* k, bool required) -> Value {
        Value v = o.map_get(Value(std::string(k)));
        if (v.is_nil() && !required) {
            return v;
        }
        if (!v.is_array()) {
            throw std::runtime_error(std::string(fn) + ": '" + k + "' must be an array");
        }
        return v;
    };
    double cols_d = num("cols");
    double rows_d = num("rows");
    double ox = num("x");
    double oz = num("z");
    double cell = num("cell");
    // Range-checked as doubles first: casting an absurd value to int is undefined.
    if (!(cols_d >= 1.0 && cols_d <= 65535.0) || !(rows_d >= 1.0 && rows_d <= 65535.0) || !(cell > 0.0)) {
        throw std::runtime_error(
            "gfx.heightfield: cols and rows must be between 1 and 65535 and cell positive");
    }
    int cols = (int)cols_d;
    int rows = (int)rows_d;
    int64_t nv = (int64_t)(cols + 1) * (rows + 1);
    if (nv > 65535) {
        throw std::runtime_error("gfx.heightfield: at most 65535 vertices per patch (a mesh indexes with 16 bits), got " +
                                 std::to_string(nv));
    }
    Value heights = arr("heights", true);
    Value sx = arr("slopesX", false);
    Value sz = arr("slopesZ", false);
    Value cols_v = arr("colors", false);
    auto check = [&](const Value& v, const char* k) {
        if (!v.is_nil() && v.array_size() != nv) {
            throw std::runtime_error(std::string(fn) + ": '" + k + "' needs " + std::to_string(nv) + " values, got " +
                                     std::to_string(v.array_size()));
        }
    };
    check(heights, "heights");
    check(sx, "slopesX");
    check(sz, "slopesZ");
    check(cols_v, "colors");
    if (sx.is_nil() != sz.is_nil()) {
        throw std::runtime_error("gfx.heightfield: give both slopesX and slopesZ, or neither");
    }

    int stride = cols + 1;
    // Everything a script can get wrong is read and checked BEFORE the mesh arrays are allocated: a
    // throw afterwards would leak them.
    auto floats = [&](const Value& v, const char* k) {
        std::vector<float> out;
        if (v.is_nil()) {
            return out;
        }
        out.resize((size_t)nv);
        for (int64_t i = 0; i < nv; i++) {
            Value e = v.array_get(i + 1);
            if (!e.is_number()) {
                throw std::runtime_error(std::string(fn) + ": '" + k + "' must hold numbers only");
            }
            out[(size_t)i] = (float)e.as_num();
        }
        return out;
    };
    std::vector<float> h = floats(heights, "heights");
    std::vector<float> slope_x = floats(sx, "slopesX");
    std::vector<float> slope_z = floats(sz, "slopesZ");
    auto height_at = [&](int i, int j) { return h[(size_t)(j * stride + i)]; };
    std::vector<Color> tints;
    if (!cols_v.is_nil()) {
        tints.resize((size_t)nv);
        for (int64_t i = 0; i < nv; i++) {
            Value c = cols_v.array_get(i + 1);
            if (!is_color_arg(&c, 1, 0)) {
                throw std::runtime_error("gfx.heightfield: 'colors' must hold Color objects only");
            }
            tints[(size_t)i] = gfx_to_color(c);
        }
    }

    Mesh mesh{};
    mesh.vertexCount = (int)nv;
    mesh.triangleCount = cols * rows * 2;
    mesh.vertices = (float*)RL_MALLOC((size_t)nv * 3 * sizeof(float));
    mesh.normals = (float*)RL_MALLOC((size_t)nv * 3 * sizeof(float));
    mesh.texcoords = (float*)RL_CALLOC((size_t)nv * 2, sizeof(float));
    mesh.colors = (unsigned char*)RL_MALLOC((size_t)nv * 4);
    mesh.indices = (unsigned short*)RL_MALLOC((size_t)mesh.triangleCount * 3 * sizeof(unsigned short));
    float y_min = h[0];
    float y_max = h[0];
    for (int j = 0; j <= rows; j++) {
        for (int i = 0; i <= cols; i++) {
            int64_t k = (int64_t)j * stride + i;
            float y = h[(size_t)k];
            y_min = std::min(y_min, y);
            y_max = std::max(y_max, y);
            mesh.vertices[k * 3] = (float)(ox + i * cell);
            mesh.vertices[k * 3 + 1] = y;
            mesh.vertices[k * 3 + 2] = (float)(oz + j * cell);
            float dx;
            float dz;
            if (!slope_x.empty()) {
                dx = slope_x[(size_t)k];
                dz = slope_z[(size_t)k];
            } else {
                int il = std::max(i - 1, 0);
                int ir = std::min(i + 1, cols);
                int jl = std::max(j - 1, 0);
                int jr = std::min(j + 1, rows);
                dx = (height_at(ir, j) - height_at(il, j)) / (float)((ir - il) * cell);
                dz = (height_at(i, jr) - height_at(i, jl)) / (float)((jr - jl) * cell);
            }
            Vector3 n = Vector3Normalize(Vector3{-dx, 1.0f, -dz});
            mesh.normals[k * 3] = n.x;
            mesh.normals[k * 3 + 1] = n.y;
            mesh.normals[k * 3 + 2] = n.z;
            Color c = tints.empty() ? WHITE : tints[(size_t)k];
            mesh.colors[k * 4] = c.r;
            mesh.colors[k * 4 + 1] = c.g;
            mesh.colors[k * 4 + 2] = c.b;
            mesh.colors[k * 4 + 3] = c.a;
        }
    }
    size_t t = 0;
    for (int j = 0; j < rows; j++) {
        for (int i = 0; i < cols; i++) {
            unsigned short sw = (unsigned short)(j * stride + i);
            unsigned short se = (unsigned short)(sw + 1);
            unsigned short nw = (unsigned short)(sw + stride);
            unsigned short ne = (unsigned short)(nw + 1);
            mesh.indices[t++] = sw;
            mesh.indices[t++] = nw;
            mesh.indices[t++] = ne;
            mesh.indices[t++] = sw;
            mesh.indices[t++] = ne;
            mesh.indices[t++] = se;
        }
    }
    UploadMesh(&mesh, false);

    // One instance at the identity, the same for every patch (they already hold world positions):
    // its buffers are shared, and bound into this mesh's VAO ONCE here instead of at every draw.
    if (s_hf_vbo_x == 0) {
        float16 identity = MatrixToFloatV(MatrixIdentity());
        float white[4] = {1.0f, 1.0f, 1.0f, 1.0f};
        float no_tile[3] = {-1.0f, -1.0f, -1.0f};
        s_hf_vbo_x = rlLoadVertexBuffer(&identity, (int)sizeof(float16), false);
        s_hf_vbo_c = rlLoadVertexBuffer(white, (int)sizeof(white), false);
        s_hf_vbo_t = rlLoadVertexBuffer(no_tile, (int)sizeof(no_tile), false);
    }
    load_lit_shader();
    InstGroup g{};
    g.parts.push_back(InstPart{mesh, s_hf_vbo_x, s_hf_vbo_c, s_hf_vbo_t, 1});
    lit_bind_instances(mesh.vaoId, s_hf_vbo_x, s_hf_vbo_c, s_hf_vbo_t);
    g.hf_cols = cols;
    g.hf_rows = rows;
    g.hf_x = ox;
    g.hf_z = oz;
    g.hf_cell = cell;
    g.hf_heights = h;
    int id = place_group(g);

    double half_x = cols * cell / 2.0;
    double half_z = rows * cell / 2.0;
    double half_y = (y_max - y_min) / 2.0;
    Value hd = make_chunk_handle(id, 0, 1, 0);
    hd.map_set(Value(std::string("x")), Value(ox + half_x));
    hd.map_set(Value(std::string("y")), Value((double)(y_min + y_max) / 2.0));
    hd.map_set(Value(std::string("z")), Value(oz + half_z));
    hd.map_set(Value(std::string("r")), Value(std::sqrt(half_x * half_x + half_z * half_z + half_y * half_y)));
    return ctx.ret(hd);
}

// gfx.terrainHeight(x, z): the height of the heightfield patches at (x, z), read from the very
// triangles that are drawn — a cell is two triangles split on the diagonal from its (-x,-z) corner to
// its (+x,+z) corner, so the height is linear inside each of them. nil when no live patch covers the
// point. A script that stands something on the ground asks this instead of reproducing the
// triangulation: the two can never disagree.
static int gfx_terrain_height(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    double x = num_arg(args, argc, 0, "gfx.terrainHeight");
    double z = num_arg(args, argc, 1, "gfx.terrainHeight");
    for (const InstGroup& g : s_groups) {
        if (g.hf_cols <= 0) {
            continue;
        }
        double u = (x - g.hf_x) / g.hf_cell;
        double v = (z - g.hf_z) / g.hf_cell;
        if (!(u >= 0.0 && v >= 0.0 && u <= g.hf_cols && v <= g.hf_rows)) {
            continue;
        }
        int i = std::min((int)u, g.hf_cols - 1);
        int j = std::min((int)v, g.hf_rows - 1);
        double fu = u - i;
        double fv = v - j;
        int stride = g.hf_cols + 1;
        double sw = g.hf_heights[(size_t)(j * stride + i)];
        double se = g.hf_heights[(size_t)(j * stride + i + 1)];
        double nw = g.hf_heights[(size_t)((j + 1) * stride + i)];
        double ne = g.hf_heights[(size_t)((j + 1) * stride + i + 1)];
        double y = fv >= fu ? sw + fu * (ne - nw) + fv * (nw - sw) : sw + fu * (se - sw) + fv * (ne - se);
        return ctx.ret(Value(y));
    }
    return ctx.ret(Value{});
}

// Draws the baked group of this id, one instanced, lit call per part; nothing for an id that has been freed.
static void draw_group(int id) {
    if (id < 1 || id > (int)s_groups.size() || s_groups[id - 1].parts.empty() || !lit_begin_draw()) {
        return;
    }
    const InstGroup& g = s_groups[id - 1];
    for (const InstPart& part : g.parts) {
        if (g.hf_cols <= 0) {
            lit_bind_instances(part.mesh.vaoId, part.vbo_x, part.vbo_c, part.vbo_t);
        }
        // The atlas is bound if declared (tiles >= 0 sample it), otherwise white (plain colour).
        // CONTRACT: with a tileset active, give a tile to EVERY cube of the chunk — a cube with
        // tile -1 would sample the atlas at fragTexCoord (tile 0) instead of a plain colour.
        lit_draw_instanced(part.mesh, s_atlas_texid, part.count, s_atlas_flipped);
    }
    rlDisableShader();
}

// gfx.drawChunk(handle): redraws a baked group. To be
// called INSIDE a begin3d block. It re-emits NO cube from Ollin.
static int gfx_draw_chunk(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.drawChunk: expected a chunk handle (gfx.endChunk)");
    }
    Value idv = args[0].map_get(Value(std::string("id")));
    if (!idv.is_integer()) {
        throw std::runtime_error("gfx.drawChunk: invalid chunk handle");
    }
    draw_group((int)idv.as_int());
    return ctx.ret(Value{});
}

// gfx.drawChunkAlpha(handle): draws the chunk's TRANSPARENT group (water) in alpha
// blending, so the opaque background already drawn shows through. Depth test and write
// are kept, so the water surface occludes itself cleanly, with no accumulation between
// layers. To be called INSIDE begin3d AFTER drawing ALL the chunks' opaque parts.
static int gfx_draw_chunk_alpha(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        return ctx.ret(Value{});
    }
    Value idv = args[0].map_get(Value(std::string("idw")));
    if (!idv.is_integer()) {
        return ctx.ret(Value{});
    }
    BeginBlendMode(BLEND_ALPHA);
    draw_group((int)idv.as_int());
    gfx_apply_blend_mode();
    return ctx.ret(Value{});
}

// gfx.freeChunk(handle): frees a baked group's VBOs (an unloaded distant chunk),
// reclaiming GPU memory. The handle becomes a no-op when drawn. This is what makes an
// ENDLESS world possible: the chunks around the player are baked, the others freed.
static void free_group_by_id(Value& handle, const char* key) {
    Value idv = handle.map_get(Value(std::string(key)));
    if (!idv.is_integer()) {
        return;
    }
    int id = (int)idv.as_int();
    if (id < 1 || id > (int)s_groups.size()) {
        return;
    }
    InstGroup& g = s_groups[id - 1];
    bool live = !g.parts.empty();
    release_group_gpu(g);
    g.hf_cols = 0;
    g.hf_rows = 0;
    std::vector<float>().swap(g.hf_heights);
    // The slot returns to the pool ONLY if it was alive, which makes a double free idempotent
    // (a second free of the same handle is a no-op, with no duplicate slot in the pool).
    if (live) {
        s_free_groups.push_back(id - 1);
    }
}

static int gfx_free_chunk(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        return ctx.ret(Value{});
    }
    free_group_by_id(args[0], "id");    // the opaque group
    free_group_by_id(args[0], "idw");   // the transparent group (water)
    return ctx.ret(Value{});
}

// Resets the current 3D texture (called every frame by reset_styles, on the 2D side).
void reset3d_frame_state() {
    // Once per FRAME, not per chunk drawn: the two chunk draws asked per call and
    // image_gl_flipped scans every image, which is a hundred scans a frame for one texture. Asked
    // here and not only at tileset() time, because a script may paint the atlas by RENDERING into
    // it after declaring it, which changes the answer.
    if (s_atlas_texid != 0)
        s_atlas_flipped = image_gl_flipped(s_atlas_texid);
    s_cur_tex3d = 0;
    s_cur_tile[0] = -1.0f;
    s_cur_tile[1] = -1.0f;
    s_cur_tile[2] = -1.0f;
}

// Current 3D texture, exposed for style save and restore (push/pushStyle).
unsigned int gfx3d_get_texture() {
    return s_cur_tex3d;
}
void gfx3d_set_texture(unsigned int id) {
    s_cur_tex3d = id;
}

// Registers the 3D builtins in the graphics module (called by make_graphics_module).
void register3d_graphics(Value& m) {
    m.map_set(Value(std::string("camera")), Value::make_builtin(gfx_camera));
    m.map_set(Value(std::string("cameraOrtho")), Value::make_builtin(gfx_camera_ortho));
    m.map_set(Value(std::string("begin3d")), Value::make_builtin(with_area<gfx_begin3d>));
    m.map_set(Value(std::string("end3d")), Value::make_builtin(with_area<gfx_end3d>));
    m.map_set(Value(std::string("ambient")), Value::make_builtin(gfx_ambient));
    m.map_set(Value(std::string("specular")), Value::make_builtin(gfx_specular));
    m.map_set(Value(std::string("bump")), Value::make_builtin(gfx_bump));
    m.map_set(Value(std::string("light")), Value::make_builtin(gfx_light));
    m.map_set(Value(std::string("texture")), Value::make_builtin(gfx_texture));
    m.map_set(Value(std::string("noTexture")), Value::make_builtin(gfx_no_texture));
    m.map_set(Value(std::string("tileset")), Value::make_builtin(with_area<gfx_tileset>));
    m.map_set(Value(std::string("tiles")), Value::make_builtin(gfx_tiles));
    m.map_set(Value(std::string("tile")), Value::make_builtin(gfx_tile));
    m.map_set(Value(std::string("tileAnim")), Value::make_builtin(gfx_tile_anim));
    m.map_set(Value(std::string("heightfield")), Value::make_builtin(with_area<gfx_heightfield>));
    m.map_set(Value(std::string("terrainHeight")), Value::make_builtin(gfx_terrain_height));
    m.map_set(Value(std::string("grid")), Value::make_builtin(with_area<gfx_grid>));
    m.map_set(Value(std::string("cube")), Value::make_builtin(with_area<gfx_cube>));
    m.map_set(Value(std::string("sphere")), Value::make_builtin(with_area<gfx_sphere>));
    m.map_set(Value(std::string("cylinder")), Value::make_builtin(with_area<gfx_cylinder>));
    m.map_set(Value(std::string("cone")), Value::make_builtin(with_area<gfx_cone>));
    m.map_set(Value(std::string("torus")), Value::make_builtin(with_area<gfx_torus>));
    m.map_set(Value(std::string("plane")), Value::make_builtin(with_area<gfx_plane>));
    m.map_set(Value(std::string("model")), Value::make_builtin(with_area<gfx_model>));
    m.map_set(Value(std::string("drawModel")), Value::make_builtin(with_area<gfx_draw_model>));
    m.map_set(Value(std::string("modelSize")), Value::make_builtin(with_area<gfx_model_size>));
    m.map_set(Value(std::string("fitDistance")), Value::make_builtin(gfx_fit_distance));
    m.map_set(Value(std::string("fitFov")), Value::make_builtin(gfx_fit_fov));
    m.map_set(Value(std::string("project")), Value::make_builtin(gfx_project));
    m.map_set(Value(std::string("inFrustum")), Value::make_builtin(with_area<gfx_in_frustum>));
    m.map_set(Value(std::string("beginChunk")), Value::make_builtin(with_area<gfx_begin_chunk>));
    m.map_set(Value(std::string("endChunk")), Value::make_builtin(with_area<gfx_end_chunk>));
    m.map_set(Value(std::string("drawChunk")), Value::make_builtin(with_area<gfx_draw_chunk>));
    m.map_set(Value(std::string("drawChunkAlpha")), Value::make_builtin(with_area<gfx_draw_chunk_alpha>));
    m.map_set(Value(std::string("freeChunk")), Value::make_builtin(with_area<gfx_free_chunk>));
    m.map_set(Value(std::string("line3d")), Value::make_builtin(with_area<gfx_line3d>));
    m.map_set(Value(std::string("point3d")), Value::make_builtin(with_area<gfx_point3d>));
    m.map_set(Value(std::string("rotateQuat")), Value::make_builtin(with_matrix<gfx_rotate_quat>));
    register_quat(m);   // quat / quatAxis / quatEuler (the Quat class, graphics_quat.cpp)
}
