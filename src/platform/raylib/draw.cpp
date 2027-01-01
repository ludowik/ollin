#include "platform/draw.h"
#include "platform/window.h"
#include "draw_state.h"
#include "raylib_types.h"
#include "shader_sources.h"
#include <cstring>
#include <string>

static_assert((int)Blend::ALPHA == BLEND_ALPHA && (int)Blend::ADD == BLEND_ADDITIVE && (int)Blend::MULTIPLY == BLEND_MULTIPLIED &&
              (int)Blend::ADD_COLORS == BLEND_ADD_COLORS && (int)Blend::SUBTRACT == BLEND_SUBTRACT_COLORS &&
              (int)Blend::PREMULTIPLY == BLEND_ALPHA_PREMULTIPLY);

static Rectangle rect_of(const Rect& r) {
    return Rectangle{r.x, r.y, r.width, r.height};
}

static Vector2 point_of(Vec2 p) {
    return Vector2{p.x, p.y};
}

static Vector3 point_of(Vec3 p) {
    return Vector3{p.x, p.y, p.z};
}

static RenderTexture2D target_of(const GpuSurface& s) {
    return RenderTexture2D{s.id, texture_of(s.texture), {}};
}

Shader load_shader(const char* vertex, const char* fragment) {
    // Only the version line, which depends on the target, is not in the source.
    const std::string vs = vertex ? std::string(k_shader_header) + vertex : std::string();
    const std::string fs = std::string(k_shader_header) + fragment;
    return LoadShaderFromMemory(vertex ? vs.c_str() : nullptr, fs.c_str());
}

GpuSurface surface_create(int width, int height) {
    KeepTarget target;
    const RenderTexture2D made = LoadRenderTexture(width, height);
    if (made.id == 0 || made.texture.id == 0)
        return {};
    // Left as it is, its depth is whatever the card had there, which may hide everything drawn in space.
    rlEnableFramebuffer(made.id);
    rlClearColor(0, 0, 0, 0);
    rlClearScreenBuffers();
    return GpuSurface{made.id, texture_from(made.texture)};
}

void surface_free(const GpuSurface& surface) {
    batch_flush();   // what was drawn with its texture still waits for it
    KeepTarget target;
    UnloadRenderTexture(target_of(surface));
}

// rlgl moves each vertex as it comes while a matrix is pushed, and a whole batch when it is DRAWN otherwise: one push, with
// the place in it, makes the shapes of two places wait together. Nothing is pushed for the identity, which costs nothing.
static Mat4 s_place;
static bool s_place_changed = false;
static bool s_place_pushed = false;
static bool s_batch_waits = false;   // a shape came since the last flush; raylib may have drawn it meanwhile

void draw_placed(const Mat4& place) {
    s_place = place;
    s_place_changed = true;
}

static void unplace() {
    if (s_place_pushed)
        rlPopMatrix();
    s_place_pushed = false;
    s_place_changed = true;
}

void batch_ready() {
    s_batch_waits = true;
    if (!s_place_changed)
        return;
    unplace();
    s_place_changed = false;
    if (s_place == Mat4{})
        return;
    rlPushMatrix();
    rlLoadIdentity();
    rlMultMatrixf(s_place.m);
    s_place_pushed = true;
}

// Drawing an empty batch still unbinds and rewrites what it can, and a world asks it for every chunk.
void batch_flush() {
    if (s_batch_waits)
        rlDrawRenderBatchActive();
    s_batch_waits = false;
}

static Matrix s_flat_projection;
static PixelSize s_port;

void port_back() {
    rlViewport(0, 0, s_port.width, s_port.height);
}

void draw_on(const GpuSurface& surface, int width, int height) {
    text_run_end();
    unplace();
    s_place = Mat4{};
    if (surface.id != 0) {
        BeginTextureMode(target_of(surface));
    } else {
        EndTextureMode();
        const PixelSize pixels = window_pixels();   // raylib's own size of the screen is in logical units
        rlViewport(0, 0, pixels.width, pixels.height);
    }
    s_port = surface.id != 0 ? PixelSize{surface.texture.width, surface.texture.height} : window_pixels();
    rlDisableDepthTest();
    // The DEPTH window is deliberately wide, and raylib's own is not. rlgl gives every flat vertex the batch's layering
    // depth, which starts at -1, and raylib's near and far of 0 and 1 put the drawing against the far wall of a window ONE
    // unit deep: anything that moved a vertex in z fell out of it. A rotation about x or y turns the shape's own extent
    // into depth (20 degrees about x send a y of 25 to a z of 8.5). Straddling the drawing plane by the surface's own size
    // leaves room for any turn of any shape that fits on it. The depth TEST is off: what covers what stays the order of
    // drawing. At least 1 deep, or a surface of no size would have a projection of NaN.
    const double span = width + height > 0 ? width + height : 1;
    rlMatrixMode(RL_PROJECTION);
    rlLoadIdentity();
    rlOrtho(0, width, height, 0, -span, span);
    rlMatrixMode(RL_MODELVIEW);
    rlLoadIdentity();
    s_flat_projection = rlGetMatrixProjection();
}

void draw_scene(const Mat4& view, const Mat4& projection) {
    text_run_end();
    unplace();
    batch_flush();
    rlSetMatrixProjection(matrix_of(projection));
    rlSetMatrixModelview(matrix_of(view));
    rlEnableDepthTest();
}

void draw_flat() {
    text_run_end();
    unplace();
    batch_flush();
    rlSetMatrixProjection(s_flat_projection);
    rlSetMatrixModelview(matrix_of(Mat4{}));
    rlDisableDepthTest();
}

static Blend s_blend = Blend::ALPHA;

void draw_blend(Blend blend) {
    s_blend = blend;
    BeginBlendMode((int)blend);   // which draws what waits, when it changes
}

void draw_clear(Rgba color) {
    batch_flush();   // raylib empties the surface at once, and what was asked before would come over it
    ClearBackground(color_of(color));
}

void draw_line(Vec2 from, Vec2 to, float width, Rgba color) {
    batch_ready();
    DrawLineEx(point_of(from), point_of(to), width, color_of(color));
}

void draw_triangle(Vec2 a, Vec2 b, Vec2 c, Rgba color) {
    batch_ready();
    DrawTriangle(point_of(a), point_of(b), point_of(c), color_of(color));
}

// One quad and not two DrawTriangle, which raylib sends as a quad each.
void draw_quad(Vec2 a, Vec2 b, Vec2 c, Vec2 d, Rgba color) {
    batch_ready();
    const Texture2D shapes = GetShapesTexture();
    const Rectangle white = GetShapesTextureRectangle();
    rlSetTexture(shapes.id);
    rlBegin(RL_QUADS);
    rlNormal3f(0.0f, 0.0f, 1.0f);
    rlColor4ub(color.r, color.g, color.b, color.a);
    rlTexCoord2f((white.x + white.width * 0.5f) / shapes.width, (white.y + white.height * 0.5f) / shapes.height);
    rlVertex2f(a.x, a.y);
    rlVertex2f(b.x, b.y);
    rlVertex2f(c.x, c.y);
    rlVertex2f(d.x, d.y);
    rlEnd();
    rlSetTexture(0);
}

void draw_rect(const Rect& rect, Rgba color) {
    batch_ready();
    DrawRectangleRec(rect_of(rect), color_of(color));
}

void draw_rect_outline(const Rect& rect, float width, Rgba color) {
    batch_ready();
    DrawRectangleLinesEx(rect_of(rect), width, color_of(color));
}

void draw_round_rect(const Rect& rect, float roundness, int segments, Rgba color) {
    batch_ready();
    DrawRectangleRounded(rect_of(rect), roundness, segments, color_of(color));
}

void draw_disc(Vec2 center, float radius, Rgba color) {
    batch_ready();
    DrawCircleV(point_of(center), radius, color_of(color));
}

void draw_ring(Vec2 center, float inner, float outer, int segments, Rgba color) {
    batch_ready();
    DrawRing(point_of(center), inner, outer, 0.0f, 360.0f, segments, color_of(color));
}

void draw_thin_circle(Vec2 center, float radius, Rgba color) {
    batch_ready();
    DrawCircleLinesV(point_of(center), radius, color_of(color));
}

// A negative height is how raylib reads a texture from its last row.
static Rectangle whole(const GpuTexture& t, bool bottom_up) {
    return Rectangle{0.0f, 0.0f, (float)t.width, bottom_up ? -(float)t.height : (float)t.height};
}

void draw_texture(const GpuTexture& texture, const Rect& at, bool bottom_up, Rgba tint) {
    text_run_end();
    batch_ready();
    DrawTexturePro(texture_of(texture), whole(texture, bottom_up), rect_of(at), Vector2{0.0f, 0.0f}, 0.0f, color_of(tint));
}

// FXAA, on the way out of the surface: a surface has no MSAA, and a thin animated stroke has a hard edge there that pops
// between pixel rows from one frame to the next.
struct Smoothing {
    Shader shader{};
    int loc_texel = -1;
    int loc_span = -1;
};
static Smoothing s_smoothing;

static void smoothing_begin(const GpuSurface& surface, float reach) {
    if (s_smoothing.shader.id == 0) {
        s_smoothing.shader = load_shader(nullptr, k_fxaa_fragment_src);
        s_smoothing.loc_texel = GetShaderLocation(s_smoothing.shader, "texelSize");
        s_smoothing.loc_span = GetShaderLocation(s_smoothing.shader, "spanMax");
    }
    const float texel[2] = {1.0f / (float)surface.texture.width, 1.0f / (float)surface.texture.height};
    SetShaderValue(s_smoothing.shader, s_smoothing.loc_texel, texel, SHADER_UNIFORM_VEC2);
    SetShaderValue(s_smoothing.shader, s_smoothing.loc_span, &reach, SHADER_UNIFORM_FLOAT);
    BeginShaderMode(s_smoothing.shader);
}

void draw_surface(const GpuSurface& surface, const Rect& at, float smooth_reach) {
    text_run_end();
    batch_ready();
    rlSetBlendFactors(RL_ONE, RL_ZERO, RL_FUNC_ADD);
    BeginBlendMode(BLEND_CUSTOM);
    if (smooth_reach > 0.0f)
        smoothing_begin(surface, smooth_reach);
    DrawTexturePro(texture_of(surface.texture), whole(surface.texture, true), rect_of(at), Vector2{0.0f, 0.0f}, 0.0f, WHITE);
    if (smooth_reach > 0.0f)
        EndShaderMode();
    BeginBlendMode((int)s_blend);
}

static void wires_ready() {
    text_run_end();
    batch_ready();
}

void draw_ground_grid(int slices, float spacing) {
    wires_ready();
    DrawGrid(slices, spacing);
}

void draw_box_wires(Vec3 center, Vec3 size, Rgba color) {
    wires_ready();
    DrawCubeWiresV(point_of(center), point_of(size), color_of(color));
}

void draw_sphere_wires(Vec3 center, float radius, Rgba color) {
    wires_ready();
    DrawSphereWires(point_of(center), radius, 16, 16, color_of(color));
}

void draw_cone_wires(Vec3 base, float radius_top, float radius_base, float height, Rgba color) {
    wires_ready();
    DrawCylinderWires(point_of(base), radius_top, radius_base, height, 16, color_of(color));
}

void draw_circle_wire(Vec3 center, float radius, Rgba color) {
    wires_ready();
    DrawCircle3D(point_of(center), radius, {1, 0, 0}, 90.0f, color_of(color));
}

void draw_rod(Vec3 from, Vec3 to, float radius, Rgba color) {
    wires_ready();
    DrawCylinderEx(point_of(from), point_of(to), radius, radius, 6, color_of(color));
}

// LoadImageFromScreen and TakeScreenshot read raylib's size of the screen, the logical one: on a dense screen they return a
// quarter or a ninth of the picture.
Picture screen_pixels() {
    batch_flush();
    const PixelSize size = window_pixels();
    Picture picture(size.width, size.height);
    unsigned char* pixels = rlReadScreenPixels(size.width, size.height);
    std::memcpy(picture.pixels.data(), pixels, picture.pixels.size() * sizeof(Rgba));
    MemFree(pixels);
    return picture;
}

void draw_release() {
    unplace();
    s_place = Mat4{};
    text_release();
    solids_release();
    if (s_smoothing.shader.id != 0)
        UnloadShader(s_smoothing.shader);
    s_smoothing = Smoothing{};
}
