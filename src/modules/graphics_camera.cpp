// The Camera class, and the framing: what a camera sees, and where on the surface.
#include "graphics3d_internal.h"
#include "module_utils.h"
#include <raymath.h>
#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <string>
#include <rlgl.h>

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
Camera3D camera_from_map(const Value& v, const char* fn) {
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
    MapBuilder(self)
        .num("px", num_arg(args, argc, 1, "Camera.setPos"))
        .num("py", num_arg(args, argc, 2, "Camera.setPos"))
        .num("pz", num_arg(args, argc, 3, "Camera.setPos"));
    return ctx.ret(self);
}

// cam.lookAt(x,y,z): aims the camera at the target point (x,y,z).
static int cam_look_at(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Value self = args[0];
    MapBuilder(self)
        .num("tx", num_arg(args, argc, 1, "Camera.lookAt"))
        .num("ty", num_arg(args, argc, 2, "Camera.lookAt"))
        .num("tz", num_arg(args, argc, 3, "Camera.lookAt"));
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
    MapBuilder(self)
        .num("ux", x)
        .num("uy", y)
        .num("uz", z);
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
    MapBuilder(self)
        .num("px", cam_field(self, "px") + dx)
        .num("py", cam_field(self, "py") + dy)
        .num("pz", cam_field(self, "pz") + dz)
        .num("tx", cam_field(self, "tx") + dx)
        .num("ty", cam_field(self, "ty") + dy)
        .num("tz", cam_field(self, "tz") + dz);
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
        MapBuilder(self)
            .num("px", tx + dx * factor)
            .num("py", ty + dy * factor)
            .num("pz", tz + dz * factor);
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
    MapBuilder(self)
        .num("px", tx + std::cos(angle) * radius)
        .num("py", py)
        .num("pz", tz + std::sin(angle) * radius);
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

// Width over height of the drawing area.
double area_aspect() {
    int width = gfx_ctx.width;
    int height = gfx_ctx.height;
    return (width > 0 && height > 0) ? (double)width / (double)height : 1.0;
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
    int width = gfx_ctx.width;
    int height = gfx_ctx.height;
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
    if (!gfx_ctx.view3d.frustum_ready) {
        // Uses the projection FROZEN at begin3d (gfx_ctx.view3d.projection), not rlGetMatrixProjection() live:
        // per-chunk culling happens BEFORE begin3d, where the current projection is the 2D ortho
        // restored by the previous end3d, giving a wrong frustum (distant chunks wrongly culled;
        // they "appear" as one draws near).
        Matrix vp = MatrixMultiply(gfx_ctx.view3d.view, gfx_ctx.view3d.projection);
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
                float* pl = gfx_ctx.view3d.frustum[i * 2 + sgn];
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
        gfx_ctx.view3d.frustum_ready = true;
    }
    for (int i = 0; i < 6; i++) {
        const float* pl = gfx_ctx.view3d.frustum[i];
        if (pl[0] * x + pl[1] * y + pl[2] * z + pl[3] < -r) {
            return ctx.ret(Value::make_bool(false));   // entirely on the wrong side of a plane, hence off screen
        }
    }
    return ctx.ret(Value::make_bool(true));
}

void register_camera(Value& m) {
    m.map_set(Value(std::string("camera")), Value::make_builtin(gfx_camera));
    m.map_set(Value(std::string("cameraOrtho")), Value::make_builtin(gfx_camera_ortho));
    m.map_set(Value(std::string("fitDistance")), Value::make_builtin(gfx_fit_distance));
    m.map_set(Value(std::string("fitFov")), Value::make_builtin(gfx_fit_fov));
    m.map_set(Value(std::string("project")), Value::make_builtin(gfx_project));
    m.map_set(Value(std::string("inFrustum")), Value::make_builtin(with_area<gfx_in_frustum>));
}
