// The 2D shapes: lines, rectangles, polygons, circles and arcs.
#include "graphics_internal.h"
#include "module_utils.h"
#include <rlgl.h>
#include <algorithm>
#include <cmath>
#include <stdexcept>
#include <string>
#include <vector>

// In corner mode the caller passed the top-left corner of the bounding box, so we bring it back to the
// centre, the only form the drawing routines understand.
static void anchor_oval(float* cx, float* cy, float rx, float ry) {
    if (gfx_ctx.style.ellipse_mode == ELLIPSE_CORNER) {
        *cx += rx;
        *cy += ry;
    }
}
// Sub-pixel strokes: the RenderTexture has no MSAA, so a thickness below 1 renders as dots — partial
// coverage without smoothing. We approximate anti-aliasing by keeping a CONTINUOUS 1 px stroke and
// modulating the alpha by the coverage, that is by the thickness, giving a thin continuous line that
// pales as the size drops.
static void subpixel_stroke(float& w, Color& c) {
    if (w < 1.0f) {
        float cov = w < 0.0f ? 0.0f : w;
        c.a = (unsigned char)(c.a * cov + 0.5f);
        w = 1.0f;
    }
}

// Current stroke thickness and colour, adjusted for sub-pixel rendering.
struct StrokeWC {
    float w;
    Color c;
};
static StrokeWC stroke_params() {
    float w = gfx_ctx.style.stroke_size;
    Color c = gfx_ctx.style.stroke;
    subpixel_stroke(w, c);
    return {w, c};
}

static int gfx_line(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 4)
        throw std::runtime_error("gfx.line: expected x1, y1, x2, y2");
    if (!gfx_ctx.style.has_stroke)
        return ctx.ret(Value{});
    float x1 = (float)num_arg(args, 0, "gfx.line");
    float y1 = (float)num_arg(args, 1, "gfx.line");
    float x2 = (float)num_arg(args, 2, "gfx.line");
    float y2 = (float)num_arg(args, 3, "gfx.line");
    StrokeWC s = stroke_params();   // a thin continuous line: below 1 the alpha is modulated, instead of dashes
    DrawLineEx({x1, y1}, {x2, y2}, s.w, s.c);
    return ctx.ret(Value{});
}

// A step of a band, between two points of its outer edge and two of its inner edge, in this order of the corners: the other
// winding is culled, hence invisible. One quad and not two DrawTriangle, which raylib sends as a quad each.
static void draw_band_quad(Vector2 o0, Vector2 o1, Vector2 i0, Vector2 i1, Color color) {
    Texture2D shapes = GetShapesTexture();
    Rectangle white = GetShapesTextureRectangle();
    rlSetTexture(shapes.id);
    rlBegin(RL_QUADS);
    rlNormal3f(0.0f, 0.0f, 1.0f);
    rlColor4ub(color.r, color.g, color.b, color.a);
    rlTexCoord2f((white.x + white.width * 0.5f) / shapes.width, (white.y + white.height * 0.5f) / shapes.height);
    for (Vector2 p : {o0, i0, i1, o1})
        rlVertex2f(p.x, p.y);
    rlEnd();
    rlSetTexture(0);
}

// The outline of a rounded rectangle, a band of `thick` WITHIN the rectangle as on the square-cornered
// path, whose outer edge is the edge of the fill. raylib's DrawRectangleRoundedLinesEx is half a unit off,
// and up to 1 thick it draws a line of one PIXEL of the screen: on a dense screen the fill shows outside it.
void draw_round_rect_stroke(Rectangle rec, float r, float thick, Color color, int segs) {
    segs = std::max(4, segs);
    float ri = std::max(0.0f, r - thick);
    float inset = std::max(r, thick);
    Vector2 outer[2];
    Vector2 inner[2];
    int n = 4 * (segs + 1);
    for (int i = 0; i <= n; i++) {
        int corner = i / (segs + 1) % 4;   // bottom right, bottom left, top left, top right
        float a = ((float)corner + (float)(i % (segs + 1)) / segs) * 0.5f * PI;
        bool right = corner == 0 || corner == 3;
        bool bottom = corner < 2;
        // The point at the angle a of the circle of radius `rad` whose centre is `in` inside this corner.
        auto at = [&](float in, float rad) {
            float x = right ? rec.x + rec.width - in : rec.x + in;
            float y = bottom ? rec.y + rec.height - in : rec.y + in;
            return Vector2{x + rad * cosf(a), y + rad * sinf(a)};
        };
        outer[1] = at(r, r);
        inner[1] = at(inset, ri);
        if (i > 0)
            draw_band_quad(outer[0], outer[1], inner[0], inner[1], color);
        outer[0] = outer[1];
        inner[0] = inner[1];
    }
}

static int gfx_rect(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 4)
        throw std::runtime_error("gfx.rect: expected x, y, w, h[, r]");
    double wn = gfx_to_num(args[2]);
    double hn = gfx_to_num(args[3]);
    double xn = gfx_to_num(args[0]);
    double yn = gfx_to_num(args[1]);
    // Centre mode: x,y denote the CENTRE. The offset is applied before the conversion to integers,
    // otherwise an odd size would bias the position.
    if (gfx_ctx.style.rect_mode == RECT_CENTER) {
        xn -= wn * 0.5;
        yn -= hn * 0.5;
    }
    int x = (int)xn;
    int y = (int)yn;
    int w = (int)wn;
    int h = (int)hn;
    Rectangle rec = {(float)x, (float)y, (float)w, (float)h};
    // Optional corner radius, in PIXELS — it is geometry, hence an argument. raylib expects a FRACTION
    // from 0 to 1, from which it derives radius = min(w,h)*roundness/2, so we convert and clamp to half
    // the shorter side; beyond that it is a capsule.
    double r = (argc > 4 && args[4].is_number()) ? args[4].as_num() : 0.0;
    int side = (w < h) ? w : h;
    if (r > 0.0 && side > 0) {
        float roundness = (float)(2.0 * r / side);
        if (roundness > 1.0f)
            roundness = 1.0f;
        if (gfx_ctx.style.has_fill)
            DrawRectangleRounded(rec, roundness, gfx_ctx.style.segments, gfx_ctx.style.fill);
        if (gfx_ctx.style.has_stroke) {
            StrokeWC s = stroke_params();
            if ((float)side > 2.0f * s.w) {
                draw_round_rect_stroke(rec, std::min((float)r, (float)side * 0.5f), s.w, s.c, gfx_ctx.style.segments);
            } else {
                // A stroke thicker than half the shorter side covers the whole shape. The
                // square-cornered path then fills it — measured: a 20x20 square with a 12 stroke lights
                // all 400 pixels — so we degrade the same way here rather than draw nothing.
                DrawRectangleRounded(rec, roundness, gfx_ctx.style.segments, s.c);
            }
        }
        return ctx.ret(Value{});
    }
    if (gfx_ctx.style.has_fill)
        DrawRectangle(x, y, w, h, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke) {
        StrokeWC s = stroke_params();
        DrawRectangleLinesEx(rec, s.w, s.c);
    }
    return ctx.ret(Value{});
}

static void poly_fill(std::vector<Vector2> pts, Color color) {
    int n = (int)pts.size();
    if (n < 3)
        return;
    // Normalize to counter-clockwise. With screen coordinates (Y down) a positive shoelace means
    // clockwise, so the order is reversed.
    float area = 0;
    for (int i = 0; i < n; i++) {
        const auto& a = pts[i];
        const auto& b = pts[(i + 1) % n];
        area += (b.x - a.x) * (b.y + a.y);
    }
    if (area > 0)
        std::reverse(pts.begin(), pts.end());
    // A fan from the centroid.
    float cx = 0, cy = 0;
    for (const auto& p : pts) {
        cx += p.x;
        cy += p.y;
    }
    cx /= n;
    cy /= n;
    Vector2 hub = {cx, cy};
    for (int i = 0; i < n; i++)
        DrawTriangle(hub, pts[(i + 1) % n], pts[i], color);
}

static std::vector<Vector2> parse_points(const Value& v, const char* fn) {
    std::vector<Vector2> pts;
    if (!v.is_array())
        return pts;
    const auto& items = v.aptr->items;
    if (items.empty())
        return pts;
    auto req = [&](const Value& c) -> float {
        if (!c.is_number())
            throw std::runtime_error(std::string(fn) + ": point coordinates must be numbers");
        return (float)c.as_num();
    };
    if (items[0].is_array()) {
        for (const auto& p : items) {
            if (!p.is_array() || p.aptr->items.size() < 2)
                continue;
            pts.push_back({req(p.aptr->items[0]), req(p.aptr->items[1])});
        }
    } else {
        for (size_t i = 0; i + 1 < items.size(); i += 2)
            pts.push_back({req(items[i]), req(items[i + 1])});
    }
    return pts;
}

// Draws a thick polyline with ROUND JOINS and CAPS. At high thickness, independent DrawLineEx calls
// leave notches at the vertices — unjoined corners, a cogwheel look. A disc of radius thickness/2 at
// each vertex fills the outer gap and gives a round join, and round caps at the ends of an open
// polyline. Below about 2 px it is imperceptible and skipped, for performance and with no visible
// effect.
static void draw_thick_path(const std::vector<Vector2>& pts, bool closed, float w, Color c) {
    int n = (int)pts.size();
    if (n < 2)
        return;
    int segs = closed ? n : n - 1;
    for (int i = 0; i < segs; i++)
        DrawLineEx(pts[i], pts[(i + 1) % n], w, c);
    if (w > 2.0f) {
        float r = w * 0.5f;
        for (int i = 0; i < n; i++)
            DrawCircleV(pts[i], r, c);
    }
}

static int gfx_polygon(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "gfx.polygon";
    if (argc < 1 || !args[0].is_array())
        throw std::runtime_error(std::string(FN) + ": expected array of points");
    auto pts = parse_points(args[0], FN);
    if ((int)pts.size() < 3)
        return ctx.ret(Value{});
    if (gfx_ctx.style.has_fill)
        poly_fill(pts, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke) {
        StrokeWC s = stroke_params();
        draw_thick_path(pts, true, s.w, s.c);
    }
    return ctx.ret(Value{});
}

static int gfx_polyline(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "gfx.polyline";
    if (argc < 1 || !args[0].is_array())
        throw std::runtime_error(std::string(FN) + ": expected array of points");
    if (!gfx_ctx.style.has_stroke)
        return ctx.ret(Value{});
    auto pts = parse_points(args[0], FN);
    StrokeWC s = stroke_params();
    draw_thick_path(pts, false, s.w, s.c);
    return ctx.ret(Value{});
}

// A thick ellipse outline is a triangulated ring between an INNER contour (r - thickness/2) and an
// OUTER one (r + thickness/2), the thickness being centred on the path, as in p5.js. We used to draw
// `segs` thick segments with DrawLineEx: at high thickness their unjoined corners stuck out and gave a
// cogwheel look. The ring stays smooth.
static void draw_ellipse_stroke(float cx, float cy, float rx, float ry, float thick, Color color, int segs) {
    float h = thick * 0.5f;
    float rxi = rx - h;
    float ryi = ry - h;
    if (rxi < 0.0f) {
        rxi = 0.0f;
    }
    if (ryi < 0.0f) {
        ryi = 0.0f;
    }
    float rxo = rx + h;
    float ryo = ry + h;
    for (int i = 0; i < segs; i++) {
        float a0 = (float)i / segs * 2.0f * PI;
        float a1 = (float)(i + 1) / segs * 2.0f * PI;
        float c0 = cosf(a0);
        float s0 = sinf(a0);
        float c1 = cosf(a1);
        float s1 = sinf(a1);
        Vector2 o0 = {cx + rxo * c0, cy + ryo * s0};
        Vector2 o1 = {cx + rxo * c1, cy + ryo * s1};
        Vector2 i0 = {cx + rxi * c0, cy + ryi * s0};
        Vector2 i1 = {cx + rxi * c1, cy + ryi * s1};
        draw_band_quad(o0, o1, i0, i1, color);
    }
}

static void draw_ellipse_fill(float cx, float cy, float rx, float ry, Color color, int segs) {
    for (int i = 0; i < segs; i++) {
        float a0 = (float)i / segs * 2.0f * PI;
        float a1 = (float)(i + 1) / segs * 2.0f * PI;
        DrawTriangle({cx, cy}, {cx + rx * cosf(a1), cy + ry * sinf(a1)}, {cx + rx * cosf(a0), cy + ry * sinf(a0)},
                     color);
    }
}

static void draw_oval(float cx, float cy, float rx, float ry, int segs) {
    anchor_oval(&cx, &cy, rx, ry);
    if (gfx_ctx.style.has_fill)
        draw_ellipse_fill(cx, cy, rx, ry, gfx_ctx.style.fill, segs);
    if (gfx_ctx.style.has_stroke) {
        StrokeWC s = stroke_params();
        if (rx == ry) {
            // A circle uses raylib's native ring: a smooth outline, thickness centred on r.
            float inner = rx - s.w * 0.5f;
            if (inner < 0.0f) {
                inner = 0.0f;
            }
            DrawRing({cx, cy}, inner, rx + s.w * 0.5f, 0.0f, 360.0f, segs, s.c);
        } else {
            draw_ellipse_stroke(cx, cy, rx, ry, s.w, s.c, segs);
        }
    }
}

static int gfx_ellipse(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 4)
        throw std::runtime_error("gfx.ellipse: expected x, y, width, height");
    int segs = (argc > 4 && args[4].is_number()) ? std::max(3, (int)args[4].as_num()) : gfx_ctx.style.segments;
    draw_oval((float)num_arg(args, 0, "gfx.ellipse"), (float)num_arg(args, 1, "gfx.ellipse"),
             (float)num_arg(args, 2, "gfx.ellipse") * 0.5f, (float)num_arg(args, 3, "gfx.ellipse") * 0.5f, segs);
    return ctx.ret(Value{});
}

static int gfx_circle(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 3)
        throw std::runtime_error("gfx.circle: expected x, y, radius");
    int segs = (argc > 3 && args[3].is_number()) ? std::max(3, (int)args[3].as_num()) : gfx_ctx.style.segments;
    float r = (float)num_arg(args, 2, "gfx.circle");
    draw_oval((float)num_arg(args, 0, "gfx.circle"), (float)num_arg(args, 1, "gfx.circle"), r, r, segs);
    return ctx.ret(Value{});
}

// A sector, or pie slice: triangles from the centre over the arc [start;stop].
static void draw_arc_fill(float cx, float cy, float rx, float ry, float start, float stop, Color color, int segs) {
    for (int i = 0; i < segs; i++) {
        float a0 = start + (stop - start) * (float)i / segs;
        float a1 = start + (stop - start) * (float)(i + 1) / segs;
        DrawTriangle({cx, cy}, {cx + rx * cosf(a1), cy + ry * sinf(a1)}, {cx + rx * cosf(a0), cy + ry * sinf(a0)},
                     color);
    }
}

// The arc's outline ALONE — the curve, without the radii: a ring triangulated over [start;stop] with
// the thickness centred on the path, built exactly like draw_ellipse_stroke.
static void draw_arc_stroke(float cx, float cy, float rx, float ry, float start, float stop, float thick, Color color,
                          int segs) {
    float h = thick * 0.5f;
    float rxi = rx - h;
    float ryi = ry - h;
    if (rxi < 0.0f) {
        rxi = 0.0f;
    }
    if (ryi < 0.0f) {
        ryi = 0.0f;
    }
    float rxo = rx + h;
    float ryo = ry + h;
    for (int i = 0; i < segs; i++) {
        float a0 = start + (stop - start) * (float)i / segs;
        float a1 = start + (stop - start) * (float)(i + 1) / segs;
        float c0 = cosf(a0);
        float s0 = sinf(a0);
        float c1 = cosf(a1);
        float s1 = sinf(a1);
        Vector2 o0 = {cx + rxo * c0, cy + ryo * s0};
        Vector2 o1 = {cx + rxo * c1, cy + ryo * s1};
        Vector2 i0 = {cx + rxi * c0, cy + ryi * s0};
        Vector2 i1 = {cx + rxi * c1, cy + ryi * s1};
        draw_band_quad(o0, o1, i0, i1, color);
    }
}

// arc(x, y, w, h, start, stop) draws an elliptical arc. w and h are full sizes, as for ellipse, and
// start and stop are in radians, clockwise — with y pointing down, an increasing angle turns clockwise.
// A fill gives a solid sector, a stroke the arc's curve alone, and segs is proportional to the
// angle.
static int gfx_arc(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    static constexpr const char* FN = "gfx.arc";
    if (argc < 6)
        throw std::runtime_error(std::string(FN) + ": expected x, y, w, h, start, stop");
    float cx = (float)num_arg(args, 0, FN);
    float cy = (float)num_arg(args, 1, FN);
    float rx = (float)num_arg(args, 2, FN) * 0.5f;
    float ry = (float)num_arg(args, 3, FN) * 0.5f;
    float start = (float)num_arg(args, 4, FN);
    float stop = (float)num_arg(args, 5, FN);
    anchor_oval(&cx, &cy, rx, ry);
    while (stop < start) {
        stop += 2.0f * PI;
    }
    float span = stop - start;
    if (span > 2.0f * PI) {
        span = 2.0f * PI;
        stop = start + span;
    }
    int segs = (int)ceilf((float)gfx_ctx.style.segments * span / (2.0f * PI));
    if (segs < 2) {
        segs = 2;
    }
    if (gfx_ctx.style.has_fill)
        draw_arc_fill(cx, cy, rx, ry, start, stop, gfx_ctx.style.fill, segs);
    if (gfx_ctx.style.has_stroke) {
        StrokeWC s = stroke_params();
        draw_arc_stroke(cx, cy, rx, ry, start, stop, s.w, s.c, segs);
    }
    return ctx.ret(Value{});
}

static int gfx_point(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 2)
        throw std::runtime_error("gfx.point: expected x, y");
    if (!gfx_ctx.style.has_stroke)
        return ctx.ret(Value{});
    float x = (float)num_arg(args, 0, "gfx.point");
    float y = (float)num_arg(args, 1, "gfx.point");
    DrawCircleV({x, y}, gfx_ctx.style.stroke_size, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

void register_shapes(Value& m) {
    m.map_set(Value(std::string("line")), Value::make_builtin(with_area_text_safe<gfx_line>));
    m.map_set(Value(std::string("rect")), Value::make_builtin(with_area_text_safe<gfx_rect>));
    m.map_set(Value(std::string("polygon")), Value::make_builtin(with_area_text_safe<gfx_polygon>));
    m.map_set(Value(std::string("polyline")), Value::make_builtin(with_area_text_safe<gfx_polyline>));
    m.map_set(Value(std::string("ellipse")), Value::make_builtin(with_area_text_safe<gfx_ellipse>));
    m.map_set(Value(std::string("circle")), Value::make_builtin(with_area_text_safe<gfx_circle>));
    m.map_set(Value(std::string("arc")), Value::make_builtin(with_area_text_safe<gfx_arc>));
    m.map_set(Value(std::string("point")), Value::make_builtin(with_area_text_safe<gfx_point>));
}
