// How things are drawn: the colours, the sizes, the anchors, the text, the transforms, and what gfx.push saves of them.
#include "graphics_internal.h"
#include "module_utils.h"
#include "image_module.h"
#include <stdexcept>
#include <string>
#include <algorithm>

Rgba gfx_to_color(const Value& v) {
    if (!v.is_map() && !v.is_class())
        throw std::runtime_error("expected a Color object");
    auto get_comp = [&](const char* k, double def) -> uint8_t {
        Value f = v.map_get(Value(std::string(k)));
        return f.is_number() ? (uint8_t)(f.as_num() * 255.0 + 0.5) : (uint8_t)(def * 255.0 + 0.5);
    };
    return {get_comp("r", 0), get_comp("g", 0), get_comp("b", 0), get_comp("a", 1)};
}

// A [0,1] component to a clamped [0,255] byte.
static uint8_t comp01(double v) {
    if (v < 0.0)
        v = 0.0;
    if (v > 1.0)
        v = 1.0;
    return (uint8_t)(v * 255.0 + 0.5);
}

static Rgba rgba_color(double r, double g, double b, double a) {
    return {comp01(r), comp01(g), comp01(b), comp01(a)};
}

static int gfx_clear(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Rgba c = k_black;
    if (argc > 0) {
        ColorRGBA k = parse_color(args, argc, "clear");
        c = rgba_color(k.r, k.g, k.b, k.a);
    }
    const View3D& scene = gfx_ctx.view3d;
    if (scene.open)
        flush3d_buckets();   // the solids wait for the end of the block, and would come over the clear
    if (c.a < 255) {
        // A semi-transparent colour means a FADE, as in p5.js background(r,g,b,a<255), and NOT a clean
        // erase: we paint a translucent full-screen rectangle in ALPHA blending, which fades the
        // persistent content towards `c`. Ideal for trails. Like the erase, it covers the whole surface whatever the
        // transform, and mixes the same whatever gfx.blendMode set.
        if (scene.open)
            draw_flat();
        draw_blend(Blend::ALPHA);
        draw_placed(Mat4{});
        draw_rect({0.0f, 0.0f, (float)gfx_ctx.width, (float)gfx_ctx.height}, c);
        if (scene.open)
            draw_scene(scene.view, scene.projection);
        draw_placed(gfx_ctx.transform);
        gfx_apply_blend_mode();
    } else {
        draw_clear(c);
    }
    return ctx.ret(Value{});
}

// Blend mode for the drawing that follows. Accepts a string ("alpha", "add", "multiply", "subtract",
// "add_colors", "premultiply") or a constant from the `blend` module. Reset to "alpha" at the start of
// every frame, in reset_styles.
static int gfx_blend_mode(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Blend mode = Blend::ALPHA;
    if (argc > 0 && args[0].is_string()) {
        const std::string& s = args[0].as_string();
        if (s == "alpha") {
            mode = Blend::ALPHA;
        } else if (s == "add" || s == "additive") {
            mode = Blend::ADD;
        } else if (s == "multiply" || s == "multiplied") {
            mode = Blend::MULTIPLY;
        } else if (s == "add_colors") {
            mode = Blend::ADD_COLORS;
        } else if (s == "subtract") {
            mode = Blend::SUBTRACT;
        } else if (s == "premultiply") {
            mode = Blend::PREMULTIPLY;
        } else {
            throw std::runtime_error("gfx.blendMode: unknown mode '" + s + "'");
        }
    } else if (argc > 0 && args[0].is_number()) {
        // A constant of the `blend` module.
        const double number = args[0].as_num();
        if (!(number >= (int)Blend::ALPHA && number <= (int)Blend::PREMULTIPLY) || number != (int)number)
            throw std::runtime_error("gfx.blendMode: unknown mode " + value_to_string(args[0]));
        mode = (Blend)(int)number;
    } else if (argc > 0) {
        // A mode is an IDENTIFIER, so a wrong type is refused: it used to fall back to ALPHA in
        // silence, and the drawing then simply ignored the mode asked for.
        throw std::runtime_error("gfx.blendMode: expected a mode name or a blend constant");
    }
    gfx_ctx.style.blend = mode;
    gfx_apply_blend_mode();
    return ctx.ret(Value{});
}

static void restore_style(const Style& style) {
    gfx_ctx.style = style;
    gfx_apply_blend_mode();
}

static void push_style() {
    gfx_ctx.pushed.push_back(gfx_ctx.style);
}

static void pop_style() {
    if (!gfx_ctx.pushed.empty()) {
        restore_style(gfx_ctx.pushed.back());
        gfx_ctx.pushed.pop_back();
    }
}

// Every frame starts from the default style and the identity, whatever the last one left: push and pop are balanced
// within draw, unless it failed.
void reset_styles() {
    gfx_ctx.pushed.clear();
    restore_style(Style{});
    reset3d_frame_state();
    gfx_transform_reset();
}

static int gfx_stroke_size(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_number())
        gfx_ctx.style.stroke_size = (float)args[0].as_num();
    return ctx.ret(Value{});
}

// gfx.fontSize([height]) sets the font height and ALWAYS returns the current one, so with no
// argument it is simply an accessor.
static int gfx_font_size(CallCtx& ctx) {
    Value* args = ctx.args;
    int argc = ctx.argc;
    if (argc > 0 && args[0].is_number())
        gfx_ctx.style.font_size = (float)args[0].as_num();
    return ctx.ret(Value((double)gfx_ctx.style.font_size));
}

// gfx.font([name]) picks the current font among the engine's and ALWAYS returns its name. An
// unknown name is an error that lists the available fonts: better to report it than to silently draw
// with a different one.
static int gfx_font(CallCtx& ctx) {
    Value* args = ctx.args;
    int argc = ctx.argc;
    if (argc > 0 && !args[0].is_nil()) {
        if (!args[0].is_string())
            throw std::runtime_error("gfx.font: expected a font name");
        std::string name = args[0].as_string();
        int idx = font_index(name.c_str());
        if (idx < 0) {
            std::string known;
            for (int i = 0; i < font_count(); ++i) {
                if (i > 0)
                    known += ", ";
                known += font_name(i);
            }
            throw std::runtime_error("gfx.font: unknown font '" + name + "' (available: " + known + ")");
        }
        gfx_ctx.style.font = idx;
    }
    return ctx.ret(Value(std::string(font_name(gfx_ctx.style.font))));
}

// What the text PRIMITIVES draw is converted, never refused: `gfx.text(score, x, y)` writes
// the number, and an instance goes through its `__str`, exactly as `print` would. Only these two
// convert — everywhere else a string argument is mandatory, since a title or a diagnostic message
// is written by the author and a number there is a mistake, not a shortcut.
//
// ⚠ The conversion may run Ollin code (an instance's `__str`), which can resize the register file:
// read every OTHER argument before calling this, or `args` will dangle.
static std::string drawn_text(const Value* args, int argc, int i) {
    if (i >= argc)
        return std::string();
    return value_to_string(args[i]);
}

// gfx.measureText(text) gives the width and height of the text WITH the current font and size — two
// values, so centring or aligning needs no reimplementation of the measurement.
static int gfx_measure_text(CallCtx& ctx) {
    Value* args = ctx.args;
    int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.measureText: expected a text");
    if (!font_usable(gfx_ctx.style.font)) {
        // With no drawing area no font is loaded, so we return 0 rather than divide by the native
        // height — the same choice as gfx.text, which draws nothing.
        ctx.set_result(0, Value(0.0));
        ctx.set_result(1, Value(0.0));
        return 2;
    }
    // Same conversion as gfx.text, and for the same reason: measuring must agree with
    // drawing, or a number could be written but never centred.
    std::string text = drawn_text(args, argc, 0);
    Vec2 size = text_size(gfx_ctx.style.font, text.c_str(), gfx_ctx.style.font_size);
    ctx.set_result(0, Value((double)size.x));
    ctx.set_result(1, Value((double)size.y));
    return 2;
}

// mode_arg lives in module_utils.h: the mouse reads its button names through the same list.

// The CORNER value is 0 in each of these families, and CENTER is 1, so a mode reads straight out of
// its position in the list.
static const char* const CORNER_CENTER[] = {"corner", "center"};

static int gfx_rect_mode(CallCtx& ctx) {
    gfx_ctx.style.rect_mode = mode_arg(ctx, 0, "gfx.rectMode", CORNER_CENTER, RECT_CORNER);
    return ctx.ret(Value{});
}

static int gfx_ellipse_mode(CallCtx& ctx) {
    gfx_ctx.style.ellipse_mode = mode_arg(ctx, 0, "gfx.ellipseMode", CORNER_CENTER, ELLIPSE_CENTER);
    return ctx.ret(Value{});
}

static int gfx_sprite_mode(CallCtx& ctx) {
    gfx_ctx.style.sprite_mode = mode_arg(ctx, 0, "gfx.spriteMode", CORNER_CENTER, SPRITE_CORNER);
    return ctx.ret(Value{});
}

// Two lists rather than one, because "corner" and "left" are the SAME anchor: the word rect and
// sprite use keeps its meaning here. The default is therefore the first name, as for every other
// family.
static const char* const TEXT_H_NAMES[] = {"left", "corner", "center", "right"};
static const int TEXT_H_VALUES[] = {TEXT_LEFT, TEXT_LEFT, TEXT_CENTER, TEXT_RIGHT};
// Named in the reading order a user expects, hence a table of values as on the other axis.
static const char* const TEXT_V_NAMES[] = {"top", "center", "bottom", "baseline"};
static const int TEXT_V_VALUES[] = {TEXT_TOP, TEXT_MIDDLE, TEXT_BOTTOM, TEXT_BASELINE};

static int gfx_text_mode(CallCtx& ctx) {
    // Both axes are read BEFORE either is written: writing as the arguments were parsed left an
    // invalid call having already wiped the mode in force, so a script catching the error found
    // itself back at left/top without asking. A refused call must change nothing.
    int horizontal = TEXT_H_VALUES[mode_arg(ctx, 0, "gfx.textMode", TEXT_H_NAMES, 0)];
    int vertical = TEXT_V_VALUES[mode_arg(ctx, 1, "gfx.textMode", TEXT_V_NAMES, 0)];
    gfx_ctx.style.text_align = horizontal;
    gfx_ctx.style.text_valign = vertical;
    return ctx.ret(Value{});
}

static int gfx_segments(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_number())
        gfx_ctx.style.segments = std::max(3, (int)args[0].as_num());
    return ctx.ret(Value{});
}

static int gfx_stroke(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 0) {
        gfx_ctx.style.has_stroke = true;                   // with no argument it (re)enables with the current colour
        return ctx.ret(Value{});
    }
    ColorRGBA k = parse_color(args, argc, "stroke");
    gfx_ctx.style.has_stroke = true;
    gfx_ctx.style.stroke = rgba_color(k.r, k.g, k.b, k.a);
    // The optional size is accepted only with a Color object as first argument — stroke(Color, size).
    // For the numeric forms use gfx.strokeSize, since there the numbers are the colour.
    if ((args[0].is_map() || args[0].is_class()) && argc > 1 && args[1].is_number())
        gfx_ctx.style.stroke_size = (float)args[1].as_num();
    return ctx.ret(Value{});
}

static int gfx_no_stroke(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_ctx.style.has_stroke = false;                       // stop drawing an outline, the colour being kept
    return ctx.ret(Value{});
}

static int gfx_fill(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 0) {
        gfx_ctx.style.has_fill = true;                   // with no argument it (re)enables with the current colour
        return ctx.ret(Value{});
    }
    ColorRGBA k = parse_color(args, argc, "fill");
    gfx_ctx.style.has_fill = true;
    gfx_ctx.style.fill = rgba_color(k.r, k.g, k.b, k.a);
    return ctx.ret(Value{});
}

static int gfx_no_fill(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_ctx.style.has_fill = false;                       // stop filling, the colour being kept
    return ctx.ret(Value{});
}

// Global image tint for gfx.sprite and image.draw: a Color object, or r,g,b[,a].
static int gfx_tint(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 0)
        return ctx.ret(Value{});   // with no argument: changes nothing
    ColorRGBA k = parse_color(args, argc, "tint");   // the same signature as clear, fill and stroke
    gfx_ctx.style.tint = rgba_color(k.r, k.g, k.b, k.a);
    return ctx.ret(Value{});
}

static int gfx_no_tint(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_ctx.style.tint = k_white;
    return ctx.ret(Value{});
}

static int gfx_text(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 3)
        throw std::runtime_error("gfx.text: expected text, x, y");
    // ANY value is drawn, converted exactly as `print` converts it — an instance's `__str`
    // included. A non-string used to become the empty string, so `gfx.text(score, x, y)`
    // drew nothing at all, in silence: neither a result nor a diagnosis.
    //
    // The geometry is read BEFORE the conversion, because `__str` is Ollin code: calling it can
    // resize the register file, and `args` would then dangle.
    int tx = gfx_to_int(args[1]);
    int ty = gfx_to_int(args[2]);
    // The style comes from the current STATE, like every other primitive: the stroke colour — writing
    // is drawing with a pen — and the font size through fontSize(). Only the geometry is passed as an
    // argument.
    //
    if (!font_usable(gfx_ctx.style.font))
        return ctx.ret(Value{});
    // Converted only once the canvas is known to exist: with no drawing area nothing is drawn, so
    // an `__str` must not run either.
    std::string text = drawn_text(args, argc, 0);
    Vec2 pos = {(float)tx, (float)ty};
    // Only the anchors that need the text MEASURED pay for it: measuring walks the whole string,
    // and a baseline needs the font's ascent alone. Guarding both axes at once made "left" plus
    // "baseline" — what the Primitives sample uses — measure for nothing.
    if (gfx_ctx.style.text_align != TEXT_LEFT || gfx_ctx.style.text_valign == TEXT_BOTTOM || gfx_ctx.style.text_valign == TEXT_MIDDLE) {
        Vec2 size = text_size(gfx_ctx.style.font, text.c_str(), gfx_ctx.style.font_size);
        if (gfx_ctx.style.text_align == TEXT_CENTER)
            pos.x -= size.x / 2.0f;
        else if (gfx_ctx.style.text_align == TEXT_RIGHT)
            pos.x -= size.x;
        if (gfx_ctx.style.text_valign == TEXT_BOTTOM)
            pos.y -= size.y;
        else if (gfx_ctx.style.text_valign == TEXT_MIDDLE)
            pos.y -= size.y / 2.0f;
    }
    if (gfx_ctx.style.text_valign == TEXT_BASELINE)
        pos.y -= font_ascent(gfx_ctx.style.font, gfx_ctx.style.font_size);
    draw_text(gfx_ctx.style.font, text.c_str(), pos, gfx_ctx.style.font_size, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// Matrix transformations and style contexts.
// push and pop save and restore BOTH the matrix AND the style, as in Processing and p5.
// pushMatrix and popMatrix cover the matrix alone; pushStyle and popStyle the style alone.
static int gfx_push(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_matrix_push("gfx.push");
    push_style();
    return ctx.ret(Value{});
}

static int gfx_pop(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    pop_style();
    gfx_matrix_pop();
    return ctx.ret(Value{});
}

static int gfx_push_matrix(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_matrix_push("gfx.pushMatrix");
    return ctx.ret(Value{});
}

static int gfx_pop_matrix(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_matrix_pop();
    return ctx.ret(Value{});
}

static int gfx_push_style(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    push_style();
    return ctx.ret(Value{});
}

static int gfx_pop_style(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    pop_style();
    return ctx.ret(Value{});
}

// gfx.translate(x, y [, z]): z is optional and defaults to 0, so this serves 2D and 3D alike.
static int gfx_translate(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 2)
        throw std::runtime_error("gfx.translate: expected x, y [, z]");
    float x = (float)num_arg(args, 0, "gfx.translate");
    float y = (float)num_arg(args, 1, "gfx.translate");
    float z = argc > 2 ? (float)num_arg(args, 2, "gfx.translate") : 0.0f;
    gfx_transform(mat_translation(x, y, z));
    return ctx.ret(Value{});
}

// A rotation of deg degrees (argument 0) about the axis (ax,ay,az) — the common factor of rotate,
// whose default axis is Z, and of rotateX, rotateY and rotateZ.
//
// About X or Y a 2D shape leaves its plane: the shape's own extent becomes DEPTH (20 degrees about
// X sends a y of 25 to a z of 8.5). That works — the depth window of a flat drawing straddles its plane
// by the surface's own size, see draw_on — and it gives an ORTHOGRAPHIC turn: a
// square narrows to a sliver at 90 degrees, with no perspective, since a flat projection has no
// vanishing point. It used to clip the drawing away but for a thin band.
static void rotate_about(float degrees, Vec3 axis) {
    gfx_transform(mat_rotation(k_degree * degrees, axis));
}

static void rotate_axis(Value* args, int argc, float ax, float ay, float az, const char* fn) {
    rotate_about((float)num_arg(args, argc, 0, fn), {ax, ay, az});
}

// gfx.rotate(deg [, ax, ay, az]): with no axis it turns about Z, with all three components it is
// a 3D rotation about (ax,ay,az). A PARTIAL axis, two or three arguments, is an ERROR — we do not
// silently fall back to Z.
static int gfx_rotate(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 1) {
        rotate_axis(args, argc, 0.0f, 0.0f, 1.0f, "gfx.rotate");   // the Z axis by default
    } else if (argc >= 4) {
        rotate_about((float)num_arg(args, argc, 0, "gfx.rotate"),
                     {(float)num_arg(args, argc, 1, "gfx.rotate"), (float)num_arg(args, argc, 2, "gfx.rotate"),
                      (float)num_arg(args, argc, 3, "gfx.rotate")});
    } else {
        throw std::runtime_error("gfx.rotate: expected deg [, ax, ay, az] (a whole axis, or none)");
    }
    return ctx.ret(Value{});
}

static int gfx_rotate_x(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    rotate_axis(args, argc, 1.0f, 0.0f, 0.0f, "gfx.rotateX");
    return ctx.ret(Value{});
}
static int gfx_rotate_y(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    rotate_axis(args, argc, 0.0f, 1.0f, 0.0f, "gfx.rotateY");
    return ctx.ret(Value{});
}
static int gfx_rotate_z(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    rotate_axis(args, argc, 0.0f, 0.0f, 1.0f, "gfx.rotateZ");
    return ctx.ret(Value{});
}

// gfx.scale(s | sx,sy | sx,sy,sz): one argument is uniform, two give (sx,sy,1) for 2D, and
// three give (sx,sy,sz).
//
// A single argument scales Z only in a 3D block: in a flat drawing z is no more than the order of the layers, and scaling
// it would push the whole drawing out of the depth a surface keeps (gfx.scale(40) once drew nothing at all).
static int gfx_scale(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.scale: expected s | sx, sy | sx, sy, sz");
    float sx = (float)num_arg(args, 0, "gfx.scale");
    float sy, sz;
    if (argc >= 3) {
        sy = (float)num_arg(args, 1, "gfx.scale");
        sz = (float)num_arg(args, 2, "gfx.scale");
    } else if (argc == 2) {
        sy = (float)num_arg(args, 1, "gfx.scale");
        sz = 1.0f;
    } else {
        sy = sx;
        sz = gfx_in_3d() ? sx : 1.0f;   // uniform, but Z is left alone in a 2D drawing
    }
    gfx_transform(mat_scaling(sx, sy, sz));
    return ctx.ret(Value{});
}

static int gfx_reset_transform(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_transform_reset();
    return ctx.ret(Value{});
}

static int gfx_sprite(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 3)
        throw std::runtime_error("gfx.sprite: expected img, x, y");
    if (!args[0].is_map())
        throw std::runtime_error("gfx.sprite: expected image handle");
    Value idv = args[0].map_get(Value(std::string("id")));
    if (!idv.is_integer())
        throw std::runtime_error("gfx.sprite: invalid image handle");
    int id = (int)idv.as_int();

    float x = (float)num_arg(args, 1, "gfx.sprite");
    float y = (float)num_arg(args, 2, "gfx.sprite");
    float dw = argc > 3 ? (float)num_arg(args, 3, "gfx.sprite") : 0.0f;
    float dh = argc > 4 ? (float)num_arg(args, 4, "gfx.sprite") : 0.0f;

    image_draw_sprite(id, x, y, dw, dh);
    return ctx.ret(Value{});
}

// The `blend` module: the numbers of Blend. Defined here rather than in modules.cpp, because that file also compiles
// without a screen.
Value make_blend_module() {
    return MapBuilder()
        .int_num("ALPHA", (int)Blend::ALPHA)
        .int_num("ADD", (int)Blend::ADD)
        .int_num("MULTIPLY", (int)Blend::MULTIPLY)
        .int_num("ADD_COLORS", (int)Blend::ADD_COLORS)
        .int_num("SUBTRACT", (int)Blend::SUBTRACT)
        .int_num("PREMULTIPLY", (int)Blend::PREMULTIPLY)
        .done();
}

void register_style(Value& m) {
    m.map_set(Value(std::string("clear")), Value::make_builtin(with_area<gfx_clear>));
    m.map_set(Value(std::string("blendMode")), Value::make_builtin(with_area<gfx_blend_mode>));
    m.map_set(Value(std::string("strokeSize")), Value::make_builtin(gfx_stroke_size));
    m.map_set(Value(std::string("segments")), Value::make_builtin(gfx_segments));
    m.map_set(Value(std::string("stroke")), Value::make_builtin(gfx_stroke));
    m.map_set(Value(std::string("noStroke")), Value::make_builtin(gfx_no_stroke));
    m.map_set(Value(std::string("fill")), Value::make_builtin(gfx_fill));
    m.map_set(Value(std::string("noFill")), Value::make_builtin(gfx_no_fill));
    m.map_set(Value(std::string("tint")), Value::make_builtin(gfx_tint));
    m.map_set(Value(std::string("noTint")), Value::make_builtin(gfx_no_tint));
    m.map_set(Value(std::string("text")), Value::make_builtin(with_area<gfx_text>));
    m.map_set(Value(std::string("fontSize")), Value::make_builtin(gfx_font_size));
    m.map_set(Value(std::string("font")), Value::make_builtin(gfx_font));
    m.map_set(Value(std::string("measureText")), Value::make_builtin(with_area<gfx_measure_text>));
    m.map_set(Value(std::string("rectMode")), Value::make_builtin(gfx_rect_mode));
    m.map_set(Value(std::string("ellipseMode")), Value::make_builtin(gfx_ellipse_mode));
    m.map_set(Value(std::string("spriteMode")), Value::make_builtin(gfx_sprite_mode));
    m.map_set(Value(std::string("textMode")), Value::make_builtin(gfx_text_mode));
    m.map_set(Value(std::string("push")), Value::make_builtin(with_area<gfx_push>));
    m.map_set(Value(std::string("pop")), Value::make_builtin(with_area<gfx_pop>));
    m.map_set(Value(std::string("pushMatrix")), Value::make_builtin(with_area<gfx_push_matrix>));
    m.map_set(Value(std::string("popMatrix")), Value::make_builtin(with_area<gfx_pop_matrix>));
    m.map_set(Value(std::string("pushStyle")), Value::make_builtin(gfx_push_style));
    m.map_set(Value(std::string("popStyle")), Value::make_builtin(with_area<gfx_pop_style>));
    m.map_set(Value(std::string("translate")), Value::make_builtin(with_area<gfx_translate>));
    m.map_set(Value(std::string("rotate")), Value::make_builtin(with_area<gfx_rotate>));
    m.map_set(Value(std::string("rotateX")), Value::make_builtin(with_area<gfx_rotate_x>));
    m.map_set(Value(std::string("rotateY")), Value::make_builtin(with_area<gfx_rotate_y>));
    m.map_set(Value(std::string("rotateZ")), Value::make_builtin(with_area<gfx_rotate_z>));
    m.map_set(Value(std::string("scale")), Value::make_builtin(with_area<gfx_scale>));
    m.map_set(Value(std::string("resetTransform")), Value::make_builtin(with_area<gfx_reset_transform>));
    m.map_set(Value(std::string("sprite")), Value::make_builtin(with_area<gfx_sprite>));
}
