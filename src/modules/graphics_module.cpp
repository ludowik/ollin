#include "graphics_internal.h"
#include "audio_module.h"
#include "sound_module.h"
#include "touch_module.h"
#include "motion_module.h"
#include "ui_module.h"
#include "tween_module.h"
#include "https_module.h"
#include "engine_font.h"
#include "../frame_rate.h"
#include "image_module.h"
#include "module_utils.h"
#include "value.h"
#include "vm.h"
#include "keyboard_module.h"
#include "mouse_module.h"
#include "shader_sources.h"
#include <raylib.h>
#include <rlgl.h>
#include <raymath.h>
#include <cmath>
#include <stdexcept>
#include <cstring>
#include <vector>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#endif
#ifdef OLLIN_DEBUGGER
#include "../debugger.h"
#endif

// gfx_to_int is provided inline by graphics_internal.h, shared between 2D and 3D.
// gfx_to_color is declared in graphics_internal.h and defined here; graphics3d.cpp reads it too.
Color gfx_to_color(const Value& v) {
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

static Color rgba_color(double r, double g, double b, double a) {
    return {comp01(r), comp01(g), comp01(b), comp01(a)};
}

static int s_physW = 0, s_physH = 0;
static int s_logicalW = 0; // the area's logical width, used by the memory and FPS overlay
static int s_logicalH = 0; // the area's logical height
// PERSISTENT drawing context: draw() renders into this RenderTexture, which is NOT cleared between
// frames — it is up to draw() to call gfx.clear() when it wants a fresh background. It is
// blitted to the screen every frame with the FPS overlay ON TOP, so the overlay stays crisp and does
// not smear.
static RenderTexture2D s_target{};
// The viewport: a fixed drawing space, scaled and centred in the area. 0 means none, and then every
// coordinate is the area's own.
static int s_view_w = 0;
static int s_view_h = 0;
// Defined further down, next to the logical-size accessors it reads; used by gfx_canvas above them.
static void publish_draw_size();
static bool s_target_ready = false;
static int s_targetW = 0, s_targetH = 0;   // the render texture's real size, always == the physical
                                            // size (see gfx_canvas) — never a separate density
// Current blend mode, set by gfx.blendMode and tracked so it can be restored after a fade — a
// clear with alpha — and reset to ALPHA every frame.
static int s_blend_mode = BLEND_ALPHA;

// FXAA post-process, applied on the final composite draw only — draw() itself is untouched. The
// RenderTexture has no MSAA (see the density comment above), and a thin animated stroke rasterises
// with a hard edge that pops between pixel rows frame to frame; FXAA smooths that edge after the
// fact from the composed image's own luma, cheaply, without a second render target.
static Shader s_fxaa{};
static bool s_fxaa_ready = false;
static int s_fxaa_loc_texel = -1;
static int s_fxaa_loc_span = -1;
// Script-level state (gfx.antialias), independent of s_fxaa_ready: the shader still loads
// either way, so toggling it costs no reload. Reset to these defaults on every gfx.canvas —
// a preference of the RUNNING PROGRAM, not of the host, like the 3D lighting state.
static bool s_fxaa_enabled = true;
static float s_fxaa_span = 8.0f;   // edge-search reach in texels — see fxaa.frag's spanMax
// Whether the readout is drawn takes TWO switches, and both must be on: the program's (gfx.stats)
// and the host's (gfx_set_stats_visible). They are separate because they are reset at different
// moments — the program's goes back on at every program start, whereas the host's must survive it, or
// a host that hid the readout before launching a program would find it back on.
static bool s_stats_program = true;
static bool s_stats_host = true;
static void upload_fxaa_texel() {
    float texel[2] = {1.0f / (float)s_targetW, 1.0f / (float)s_targetH};
    SetShaderValue(s_fxaa, s_fxaa_loc_texel, texel, SHADER_UNIFORM_VEC2);
}
static void load_fxaa_shader() {
    if (s_fxaa_ready) {
        upload_fxaa_texel();   // already loaded: only the render target's size may have changed
        return;
    }
    std::string fs = std::string(k_shader_header) + k_fxaa_fragment_src;
    s_fxaa = LoadShaderFromMemory(nullptr, fs.c_str());   // nullptr = raylib's default 2D vertex shader
    s_fxaa_loc_texel = GetShaderLocation(s_fxaa, "texelSize");
    s_fxaa_loc_span = GetShaderLocation(s_fxaa, "spanMax");
    s_fxaa_ready = true;
    // texelSize only changes with the render target's size (load_fxaa_shader re-uploads it when the area
    // follows the host) and spanMax only on a gfx.antialias(_, size) call (which re-uploads it
    // itself, see gfx_antialias) — so both are uploaded here rather than every frame in render_frame.
    upload_fxaa_texel();
    SetShaderValue(s_fxaa, s_fxaa_loc_span, &s_fxaa_span, SHADER_UNIFORM_FLOAT);
}
// Freed alongside the 3D shader (reset3d_graphics_state, called from gfx_canvas): same GL context
// lifetime, so a stale shader id would either leak (context reused on WASM) or dangle (context torn
// down on native).
static void reset_fxaa_shader() {
    if (s_fxaa_ready) {
        UnloadShader(s_fxaa);
        s_fxaa_ready = false;
    }
}
// gfx.antialias([enabled[, size]]): toggles FXAA on the composite, and optionally sets how
// far (in texels) the edge search may slide — see fxaa.frag's spanMax. Pure style state, so
// unlike gfx.blendMode it needs no window and is never wrapped in with_area.
static int gfx_antialias(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    s_fxaa_enabled = flag_arg(args, argc, 0, "gfx.antialias", true);
    if (argc > 1) {
        double span = num_arg(args, argc, 1, "gfx.antialias");
        if (span < 0.0)
            throw std::runtime_error("gfx.antialias: size must not be negative");
        s_fxaa_span = (float)span;
        if (s_fxaa_ready)   // the shader is already loaded: push the new value now, not next canvas()
            SetShaderValue(s_fxaa, s_fxaa_loc_span, &s_fxaa_span, SHADER_UNIFORM_FLOAT);
    }
    return ctx.ret(Value{});
}
// Screenshot DEFERRED to the end of the frame: draw() renders into the RT, while the capture must read
// the composed screen. Cleared on every gfx_canvas, so a request from a previous program does not leak
// through the shared WASM instance.
static std::string s_shot_path;
static bool s_shot_pending = false;
static void flush_pending_screenshot();   // defined below; used by gfx_end_draw
static void gfx_reset_capture();          // likewise; used by gfx_canvas
// reset_3d_lighting_state, reset_3d_graphics_state and end_3d_internal are declared in graphics_internal.h and defined in graphics3d.cpp.
// ONE gfx.run per program. The engine (run_entry_hooks) calls gfx.run(draw) automatically
// when a draw() exists; if the script ALSO calls it explicitly we would get two loops, hence a double
// CloseWindow (a native crash) or a double emscripten_set_main_loop on WASM. This guard ignores the
// second call, and is reset to false in gfx_canvas — the start of a program — so a playground re-run
// works.
static bool s_run_active = false;

void gfx_need_area() {
    if (!IsWindowReady())
        throw std::runtime_error("gfx: no drawing area — call gfx.canvas(w, h) first, or "
                                 "define draw() and the engine opens one");
}

// The physical resolution of a w x h area: the logical size times the device's pixel ratio in the
// browser, the size itself natively.
static void set_phys_size(int w, int h) {
#ifdef __EMSCRIPTEN__
    double dpr = EM_ASM_DOUBLE({ return window.devicePixelRatio || 1.0; });
    s_physW = (int)(w * dpr + 0.5);
    s_physH = (int)(h * dpr + 0.5);
#else
    s_physW = w;
    s_physH = h;
#endif
}

#ifdef __EMSCRIPTEN__
// Override the canvas bitmap to the physical resolution and its CSS display to the logical size;
// rlViewport in emscripten_frame renders to the full physical bitmap.
static void size_canvas_element(int w, int h) {
    EM_ASM(
        {
            var c = document.getElementById('canvas');
            if (c) {
                c.width = $0;
                c.height = $1;
                c.style.width = $2 + 'px';
                c.style.height = $3 + 'px';
                c.style.display = 'block';
            }
        },
        s_physW, s_physH, w, h);
}
#endif

// gfx.noLoop / loop / redraw: whether the engine calls draw() on every frame. Everything else about a frame
// goes on as it did — update(), the input, the tweens, the composition, the interface — and the render
// target is persistent, so the picture draw() left is what stays on the screen. A program starts with ONE draw
// owed (s_redraw_pending), so that a noLoop() written in setup() still gets its picture drawn once.
// Settings of THIS program, reset by gfx_program_reset (the implicit canvas is created after setup()).
static bool s_looping = true;
static bool s_redraw_pending = true;

// The persistent render target, ALWAYS at the physical (device-pixel) resolution — the same density
// as the screen canvas, systematically, whatever devicePixelRatio is. A fixed supersampling
// floor (independent of density) was tried here and REMOVED: it kept the final composite a 2:1
// downsample on any screen with devicePixelRatio < 2 (most desktop monitors), and that lossy,
// non-mipmapped bilinear reduction of thin noise-animated strokes is what produced a visible
// shimmer frame to frame — never seen on a Retina/iPhone screen, where devicePixelRatio already
// made that floor a no-op. Capped: a very large logical canvas at high density could still ask
// for more than the GPU allows.
static void create_render_target() {
    const int MAX_RT = 4096;   // a safe bound, at most GL_MAX_TEXTURE_SIZE on most GPUs
    s_targetW = s_physW;
    s_targetH = s_physH;
    if (s_targetW > MAX_RT) {
        s_targetW = MAX_RT;
    }
    if (s_targetH > MAX_RT) {
        s_targetH = MAX_RT;
    }
    s_target = LoadRenderTexture(s_targetW, s_targetH);
    // Check the allocation: when the FBO or the texture could not be created — too large, not enough
    // VRAM — we stay in DIRECT rendering (render_frame falls back) rather than sample an invalid
    // texture and show a black screen.
    s_target_ready = (s_target.id != 0 && s_target.texture.id != 0);
    if (s_target_ready) {
        SetTextureFilter(s_target.texture, TEXTURE_FILTER_BILINEAR);   // smoothing when scaled down
        BeginTextureMode(s_target);
        ClearBackground(BLACK);
        EndTextureMode();
        load_fxaa_shader();
    }
    s_redraw_pending = true;   // a new target is blank
}

// The size a script reads back as window.width and window.height, with the margins the device may cut off.
static void publish_window_size(int w, int h) {
    Value win = VM::current()->get_global("window");
    if (win.is_map()) {
        win.map_set(Value(std::string("width")), Value((int64_t)w));
        win.map_set(Value(std::string("height")), Value((int64_t)h));
        window_set_safe(win);
    }
}

// gfx.fitArea: the canvas follows the host's drawing area — rotation, window resize, a moved
// divider. A setting of THIS program, reset when a program starts (gfx_program_reset) and NOT by
// gfx.canvas: the implicit canvas is created AFTER setup(), where a script has already turned it on.
static bool s_fit_area = false;

// A program that did not ask to follow the area keeps the shape it started in, in two steps. The engine
// first asks the browser to lock the current orientation. The browser decides — Android Chrome grants it
// only in full screen or an installed app, iOS Safari has no lock() — so where it refuses the page still turns, and
// the engine keeps the canvas upright and whole instead: scaled down to fit the turned pane and centred in
// it, with bands on the sides. The canvas is never rotated. Both end when the program asks to follow
// (fitArea) or ends.
//
// The scale is a CSS transform, and needs no help for the input: Emscripten reads the pointer and the
// contacts against the canvas's on-screen box, so they arrive in the canvas's own pixels.
static void lock_orientation(bool lock) {
#ifdef __EMSCRIPTEN__
    EM_ASM({
        var o = screen.orientation;
        if (o) {
            if ($0) {
                if (o.lock)
                    o.lock(o.type).catch(function() {});
            } else if (o.unlock) {
                try { o.unlock(); } catch (e) {}
            }
        }
        if (window.__ollinHoldStop)
            window.__ollinHoldStop();
        var canvas = document.getElementById('canvas');
        if (!$0 || !canvas)
            return;
        var update = function() {
            var pane = canvas.parentElement;
            if (!pane)
                return;
            var scale = 1;
            canvas.style.transform = '';
            // Measured with no transform on it, which gives the layout box wherever the pane puts it.
            var box = pane.getBoundingClientRect();
            var at = canvas.getBoundingClientRect();
            if (box.width > 0 && box.height > 0 && at.width > 0 && at.height > 0) {
                // A pane short by a fraction of a pixel is no reason to resample the whole canvas.
                if (at.width - box.width > 1 || at.height - box.height > 1)
                    scale = Math.min(1, box.width / at.width, box.height / at.height);
                if (scale < 1) {
                    var tx = (box.width - at.width) / 2 - (at.left - box.left);
                    var ty = (box.height - at.height) / 2 - (at.top - box.top);
                    canvas.style.transform = 'translate(' + tx + 'px, ' + ty + 'px) scale(' + scale + ')';
                }
            }
        };
        var observer = new ResizeObserver(update);
        observer.observe(canvas.parentElement);
        window.__ollinHoldStop = function() {
            observer.disconnect();
            canvas.style.transform = '';
            window.__ollinHoldStop = null;
        };
    }, lock ? 1 : 0);
#else
    (void)lock;
#endif
}

void gfx_program_reset() {
    s_fit_area = false;
    s_looping = true;
    s_redraw_pending = true;
    lock_orientation(false);
}

#ifdef __EMSCRIPTEN__
// The drawing area changes size: the same sizing steps as gfx.canvas, without what makes that one
// a NEW program (styles, lighting and the 3D resources are untouched). The render target is the only
// thing that must be rebuilt, and render_frame calls this BEFORE binding it.
static void resize_area(int w, int h) {
    if (s_target_ready) {
        UnloadRenderTexture(s_target);
        s_target_ready = false;
    }
    set_phys_size(w, h);
    SetWindowSize(w, h);
    size_canvas_element(w, h);
    s_logicalW = w;
    s_logicalH = h;
    publish_draw_size();
    create_render_target();
    publish_window_size(w, h);
}

// The host's drawing area as it is NOW. The views keep window.__ollinRenderW/H up to date
// (watchRenderArea, lib/pg-run.js); the same pair is what the `window` module read at start-up.
static bool host_area(int* w, int* h) {
    static int s_area[2];
    bool known = EM_ASM_INT({
        var w = window.__ollinRenderW;
        var h = window.__ollinRenderH;
        if (typeof w !== 'number' || typeof h !== 'number' || w <= 0 || h <= 0)
            return 0;
        HEAP32[$0 >> 2] = Math.round(w);
        HEAP32[($0 >> 2) + 1] = Math.round(h);
        return 1;
    }, s_area);
    *w = s_area[0];
    *h = s_area[1];
    return known;
}
#endif

// Calls window.<name> if the program defined it.
static void call_window(const char* name, Value* args, int argc) {
    VM* vm = VM::current();
    Value win = vm->get_global("window");
    if (!win.is_map())
        return;
    Value cb = win.map_get(Value(std::string(name)));
    if (cb.is_callable())
        vm->call_value(cb, args, argc);
}

// Follows the host's area when the program asked for it, then tells the script through
// window.resized(w, h) — once per change, after W, H and the rest already hold the new size.
static void follow_area() {
#ifdef __EMSCRIPTEN__
    static int s_area_seen_w = 0;   // the host's size as the previous frame saw it
    static int s_area_seen_h = 0;
    if (!s_fit_area || !IsWindowReady())
        return;
    int w = 0;
    int h = 0;
    if (!host_area(&w, &h) || (w == s_logicalW && h == s_logicalH))
        return;
    // Only a size that holds for a frame is followed: dragging a divider changes it on nearly every
    // frame, and each change would rebuild the render target at device resolution.
    if (w != s_area_seen_w || h != s_area_seen_h) {
        s_area_seen_w = w;
        s_area_seen_h = h;
        return;
    }
    resize_area(w, h);
    Value args[2] = {Value((int64_t)w), Value((int64_t)h)};
    call_window("resized", args, 2);
#endif
}

// gfx.fitArea([enabled]): with no argument, turns it on.
static int gfx_fit_area(CallCtx& ctx) {
    s_fit_area = flag_arg(ctx.args, ctx.argc, 0, "gfx.fitArea", true);
    if (IsWindowReady())   // before the canvas exists, gfx.canvas decides
        lock_orientation(!s_fit_area);
    return ctx.ret(Value{});
}

// gfx.noLoop(): draw() is no longer called on every frame, until gfx.loop() or gfx.redraw().
static int gfx_no_loop(CallCtx& ctx) {
    s_looping = false;
    return ctx.ret(Value{});
}

// gfx.loop(): draw() is called on every frame again.
static int gfx_loop(CallCtx& ctx) {
    s_looping = true;
    return ctx.ret(Value{});
}

// gfx.redraw(): draw() is called once, in the frame that comes next — this one when it is asked before draw()
// runs (from update() or an input callback). With the loop on, draw() is called anyway.
static int gfx_redraw(CallCtx& ctx) {
    s_redraw_pending = true;
    return ctx.ret(Value{});
}

#ifdef __EMSCRIPTEN__
// GLFW listens to the keyboard of the whole WINDOW for as long as the page lives, and takes Backspace and Tab from the browser
// on every key press: they no longer did anything in the editor, in a field or on another view once a program had opened a
// canvas. They are the program's only while it runs, and while one is not typing in the page.
static void give_page_its_keys() {
    EM_ASM({
        window.removeEventListener('keydown', GLFW.onKeydown, true);
        GLFW.onKeydown = function(event) {
            GLFW.onKeyChanged(event.keyCode, 1);
            var typing = window.__ollinKbdBlocked || event.target.closest('input, textarea');
            if ((event.key == 'Backspace' || event.key == 'Tab') && MainLoop.scheduler && !typing)
                event.preventDefault();
        };
        window.addEventListener('keydown', GLFW.onKeydown, true);
    });
}
#endif

static int gfx_canvas(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    // The size is CHECKED, as gfx.viewport's is: a window of zero pixels is a mistake, and so
    // is a non-number, which the permissive conversion used to turn into 0 in silence — the third
    // behaviour this engine does not keep, next to converting and refusing. The consequences ran
    // deep: InitWindow(0, 0), a render texture of nothing, and W and H published as 0 to the script.
    int w = argc > 0 ? (int)num_arg(args, argc, 0, "gfx.canvas") : 800;
    int h = argc > 1 ? (int)num_arg(args, argc, 1, "gfx.canvas") : 600;
    if (w <= 0 || h <= 0)
        throw std::runtime_error("gfx.canvas: the width and the height must be positive");
    // The title is written by the author, so a string is MANDATORY: a number there is a mistake,
    // and it used to become "Ollin" in silence. A value is inserted the ordinary way, through an
    // interpolation — gfx.canvas(W, H, "level {n}").
    if (argc > 2 && !args[2].is_string())
        throw std::runtime_error("gfx.canvas: the title must be a string");
    std::string title = argc > 2 ? args[2].as_string() : std::string("Ollin");
    s_shot_pending = false;   // a new program: forget any pending screenshot
    gfx_reset_capture();      // likewise for the capture the host asked for
    s_blend_mode = BLEND_ALPHA;
    // The 3D lighting is reset HERE, before setup() or the top level set ambient and light — and not
    // in gfx_run, which runs AFTER and would wipe the configuration.
    reset3d_lighting_state();
    s_fxaa_enabled = true;   // gfx.antialias: a setting of THIS program, not of the host
    s_fxaa_span = 8.0f;
    s_stats_program = true;  // gfx.stats likewise; the HOST's switch (s_stats_host) is left alone
    s_run_active = false;   // a new program, hence ONE gfx.run allowed again
#ifdef __EMSCRIPTEN__
    // REUSE the WebGL context between two playground runs instead of CloseWindow followed by
    // InitWindow. Every InitWindow (re)creates a WebGL context on the same canvas and recompiles
    // raylib's default shader; with enough churn iOS LOSES the contexts and loading that shader fails
    // from the very next run on ("detachShader must be an instance of WebGLProgram", even in 2D — it
    // is the default shader, not ours). So we keep ONE context for the whole session and merely
    // resize it.
    bool reuse = IsWindowReady();
    if (reuse) {
        if (s_target_ready) {                 // free the old target: the context is reused, so the ids are valid
            UnloadRenderTexture(s_target);
            s_target_ready = false;
        }
        reset3d_graphics_state();               // free the 3D shader, meshes, textures and VBOs in THIS context
        reset_fxaa_shader();
    }
    set_phys_size(w, h);
    // InitWindow with logical dimensions — sets projection [0,w]×[0,h]
    EM_ASM({
        var o = document.getElementById('output');
        if (o)
            o.style.display = 'none';
    });
    if (reuse) {
        SetWindowSize(w, h);                   // the same WebGL context, a new logical size
        SetWindowTitle(title.c_str());
    } else {
        SetConfigFlags(FLAG_MSAA_4X_HINT);
        InitWindow(w, h, title.c_str());
        SetTargetFPS(0);
        give_page_its_keys();
    }
    size_canvas_element(w, h);
#else
    if (IsWindowReady()) {
        if (s_target_ready) {
            UnloadRenderTexture(s_target);
            s_target_ready = false;
        }
        reset3d_graphics_state();   // free the 3D GL resources before any reinitialisation
        reset_fxaa_shader();
        engine_font_reset();        // InitWindow below makes a new context: the font atlases and their shader are gone
    }
    set_phys_size(w, h);
    SetConfigFlags(FLAG_MSAA_4X_HINT);
    InitWindow(w, h, title.c_str());
    SetTargetFPS(60);
#endif
    s_logicalW = w;
    s_logicalH = h;
    // Repositions the engine globals on the canvas's real size: W and H to the logical dimensions, CX
    // and CY to the centre as floats. gfx.canvas(w, h) therefore recomputes them even when w and h
    // differ from the initial window values.
    // A new canvas drops any viewport: it belongs to the program that asked for it.
    s_view_w = 0;
    s_view_h = 0;
    publish_draw_size();
    create_render_target();
    publish_window_size(w, h);
    lock_orientation(!s_fit_area);
    if (VM* vm = VM::current())
        vm->mark_gfx_canvas();   // an explicit canvas, so no implicit one (run_entry_hooks)
    return ctx.ret(Value{});
}

static int gfx_is_open(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
#ifdef __EMSCRIPTEN__
    // raylib's answer sleeps, which a page cannot do: the engine would abort. A page has no window to close either.
    return ctx.ret(Value::make_bool(IsWindowReady()));
#else
    return ctx.ret(Value::make_bool(!WindowShouldClose()));
#endif
}

static int gfx_begin_draw(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    BeginDrawing();
    return ctx.ret(Value{});
}

static int gfx_end_draw(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    flush_pending_screenshot();   // the manual beginDraw/endDraw path: the capture happens here
    EndDrawing();
    return ctx.ret(Value{});
}

Matrix gfx_matrix_in_force() {
    return rlGetMatrixModelview();
}

void gfx_matrix_changed(const Matrix& before) {
    Matrix now = rlGetMatrixModelview();
    if (std::memcmp(&before, &now, sizeof(Matrix)) == 0) {
        return;
    }
    rlSetMatrixModelview(before);
    rlDrawRenderBatchActive();
    rlSetMatrixModelview(now);
}

static void set_modelview(const Matrix& modelview) {
    Matrix before = rlGetMatrixModelview();
    rlSetMatrixModelview(modelview);
    gfx_matrix_changed(before);
}

static int gfx_clear(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Color c = BLACK;
    if (argc > 0) {
        ColorRGBA k = parse_color(args, argc, "clear");
        c = rgba_color(k.r, k.g, k.b, k.a);
    }
    if (c.a < 255) {
        // A semi-transparent colour means a FADE, as in p5.js background(r,g,b,a<255), and NOT a clean
        // erase: we paint a translucent full-screen rectangle in ALPHA blending, which fades the
        // persistent content towards `c`. Ideal for trails. ALPHA is forced for the duration of the
        // rectangle, then the current blend mode — the one gfx.blendMode set in draw() — is
        // restored.
        BeginBlendMode(BLEND_ALPHA);
        // The fade is independent of the current transform and, like ClearBackground, covers the whole canvas:
        // the push sets aside what a gfx.push opened, and the modelview what was applied outside of one.
        Matrix modelview = rlGetMatrixModelview();
        set_modelview(MatrixIdentity());
        rlPushMatrix();
        rlLoadIdentity();
        DrawRectangle(0, 0, s_logicalW, s_logicalH, c);
        rlPopMatrix();
        set_modelview(modelview);
        gfx_apply_blend_mode();
    } else {
        ClearBackground(c);   // opaque → effacement net (glClear)
    }
    return ctx.ret(Value{});
}

void gfx_apply_blend_mode() {
    BeginBlendMode(s_blend_mode);
}

// Blend mode for the drawing that follows. Accepts a string ("alpha", "add", "multiply", "subtract",
// "add_colors", "premultiply") or a constant from the `blend` module. Reset to "alpha" at the start of
// every frame, in reset_styles.
static int gfx_blend_mode(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    int mode = BLEND_ALPHA;
    if (argc > 0 && args[0].is_string()) {
        const std::string& s = args[0].as_string();
        if (s == "alpha") {
            mode = BLEND_ALPHA;
        } else if (s == "add" || s == "additive") {
            mode = BLEND_ADDITIVE;
        } else if (s == "multiply" || s == "multiplied") {
            mode = BLEND_MULTIPLIED;
        } else if (s == "add_colors") {
            mode = BLEND_ADD_COLORS;
        } else if (s == "subtract") {
            mode = BLEND_SUBTRACT_COLORS;
        } else if (s == "premultiply") {
            mode = BLEND_ALPHA_PREMULTIPLY;
        } else {
            throw std::runtime_error("gfx.blendMode: unknown mode '" + s + "'");
        }
    } else if (argc > 0 && args[0].is_number()) {
        mode = (int)args[0].as_num();   // a constant of the `blend` module
    } else if (argc > 0) {
        // A mode is an IDENTIFIER, so a wrong type is refused: it used to fall back to ALPHA in
        // silence, and the drawing then simply ignored the mode asked for.
        throw std::runtime_error("gfx.blendMode: expected a mode name or a blend constant");
    }
    s_blend_mode = mode;
    BeginBlendMode(mode);
    return ctx.ret(Value{});
}

static float s_stroke_size = 2.0f;
static float s_font_size = 18.0f;   // the font size, a piece of state like s_stroke_size
// Current font, an index into the engine registry (engine_font.h). It is a style STATE like the size,
// so push and pushStyle save it and every frame resets it to the default.
static int s_font_idx = engine_font_default();
// Anchoring for rect: x,y is the top-left corner by default, or the centre. It is a STATE like
// blendMode — it does not change the geometry but how it is read.
static const int RECT_CORNER = 0;
static const int RECT_CENTER = 1;
static int s_rect_mode = RECT_CORNER;
// Anchoring for text, on the two axes separately: x is the left edge, the middle or the right edge;
// y is the top of the line, its middle, its bottom, or the BASELINE — the line the letters sit on,
// which is what one aligns text to when mixing sizes. "corner" is accepted as a synonym of "left",
// so the word used by rect and sprite keeps its meaning here. The vertical middle is named
// TEXT_MIDDLE and not TEXT_V_CENTER: the two axes both expose it as "center", and one internal name
// per anchor keeps the offsets below unambiguous.
static const int TEXT_LEFT = 0;
static const int TEXT_CENTER = 1;
static const int TEXT_RIGHT = 2;
static int s_text_mode = TEXT_LEFT;
static const int TEXT_TOP = 0;
static const int TEXT_BOTTOM = 1;
static const int TEXT_BASELINE = 2;
static const int TEXT_MIDDLE = 3;
static int s_text_valign = TEXT_TOP;
// Anchoring for circle and ellipse. Those primitives have always been centred, so the default stays
// "center", unlike rect.
static const int ELLIPSE_CORNER = 0;
static const int ELLIPSE_CENTER = 1;
static int s_ellipse_mode = ELLIPSE_CENTER;

// In corner mode the caller passed the top-left corner of the bounding box, so we bring it back to the
// centre, the only form the drawing routines understand.
static void anchor_oval(float* cx, float* cy, float rx, float ry) {
    if (s_ellipse_mode == ELLIPSE_CORNER) {
        *cx += rx;
        *cy += ry;
    }
}
static bool s_has_stroke = true;
static Color s_stroke_color = WHITE;
static bool s_has_fill = false;
static Color s_fill_color = WHITE;
static int s_segments = 64;

static void apply_stroke_size(float sz) {
    s_stroke_size = sz;
}

static void apply_font_size(float sz) {
    s_font_size = sz;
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
    float w = s_stroke_size;
    Color c = s_stroke_color;
    subpixel_stroke(w, c);
    return {w, c};
}
static void apply_stroke(bool en, Color c = WHITE) {
    s_has_stroke = en;
    s_stroke_color = c;
}
static void apply_fill(bool en, Color c = WHITE) {
    s_has_fill = en;
    s_fill_color = c;
}

// Style-state accessors, declared in graphics_internal.h and read by graphics3d.cpp.
int gfx_logical_width() {
    return s_logicalW;
}

int gfx_logical_height() {
    return s_logicalH;
}

// The viewport's placement in the area: the largest scale that fits, and the letterbox that centres
// it. Recomputed on demand rather than stored, so it follows a canvas that changes size.
static bool view_geometry(float* scale, float* off_x, float* off_y) {
    if (s_view_w <= 0 || s_view_h <= 0 || s_logicalW <= 0 || s_logicalH <= 0)
        return false;
    float sx = (float)s_logicalW / (float)s_view_w;
    float sy = (float)s_logicalH / (float)s_view_h;
    *scale = sx < sy ? sx : sy;
    *off_x = ((float)s_logicalW - (float)s_view_w * *scale) / 2.0f;
    *off_y = ((float)s_logicalH - (float)s_view_h * *scale) / 2.0f;
    return true;
}

bool gfx_view_map(float* x, float* y) {
    float scale = 1.0f, off_x = 0.0f, off_y = 0.0f;
    if (!view_geometry(&scale, &off_x, &off_y))
        return false;
    *x = (*x - off_x) / scale;
    *y = (*y - off_y) / scale;
    return true;
}

// W, H, CX, CY and SIZE name the space the script DRAWS in, so they follow the viewport — that is
// the whole point of one: a single frame of reference for the drawing and for the input.
static void publish_draw_size() {
    VM* vm = VM::current();
    if (!vm)
        return;
    int w = s_view_w > 0 ? s_view_w : s_logicalW;
    int h = s_view_h > 0 ? s_view_h : s_logicalH;
    vm->set_global("W", Value((int64_t)w));
    vm->set_global("H", Value((int64_t)h));
    vm->set_global("CX", Value((double)w / 2.0));
    vm->set_global("CY", Value((double)h / 2.0));
    vm->set_global("SIZE", Value((int64_t)std::min(w, h)));
}

bool gfx_has_fill() {
    return s_has_fill;
}
Color gfx_fill_color() {
    return s_fill_color;
}
bool gfx_has_stroke() {
    return s_has_stroke;
}
Color gfx_stroke_color() {
    return s_stroke_color;
}
float gfx_stroke_size() {
    return s_stroke_size;
}
int gfx_segments() {
    return s_segments;
}

// Style contexts, kept on a stack.
// Saves and restores the WHOLE drawing state: stroke, fill, blend mode, image tint (image_module) and
// the current 3D texture (graphics3d). Used by push/pop, which cover the matrix and the style, and by
// pushStyle/popStyle, which cover the style alone.
struct StyleState {
    float stroke_size;
    float font_size;
    int font_idx;
    int rect_mode;
    int ellipse_mode;
    int sprite_mode;
    int   text_mode;
    int   text_valign;
    bool  has_stroke;
    Color stroke_color;
    bool  has_fill;
    Color fill_color;
    int   blendMode;
    bool  has_tint;
    Color tint;
    unsigned int tex3d;
    int   segments;
};
static std::vector<StyleState> s_style_stack;

static StyleState capture_style() {
    StyleState s;
    s.stroke_size = s_stroke_size;
    s.font_size = s_font_size;
    s.font_idx = s_font_idx;
    s.rect_mode = s_rect_mode;
    s.ellipse_mode = s_ellipse_mode;
    s.sprite_mode = image_get_sprite_mode();
    s.text_mode = s_text_mode;
    s.text_valign = s_text_valign;
    s.has_stroke = s_has_stroke;
    s.stroke_color = s_stroke_color;
    s.has_fill = s_has_fill;
    s.fill_color = s_fill_color;
    s.blendMode = s_blend_mode;
    image_get_tint(&s.has_tint, &s.tint.r, &s.tint.g, &s.tint.b, &s.tint.a);
    s.tex3d = gfx3d_get_texture();
    s.segments = s_segments;
    return s;
}

static void restore_style(const StyleState& s) {
    s_stroke_size = s.stroke_size;
    s_font_size = s.font_size;
    s_font_idx = s.font_idx;
    s_rect_mode = s.rect_mode;
    s_ellipse_mode = s.ellipse_mode;
    image_set_sprite_mode(s.sprite_mode);
    s_text_mode = s.text_mode;
    s_text_valign = s.text_valign;
    s_has_stroke = s.has_stroke;
    s_stroke_color = s.stroke_color;
    s_has_fill = s.has_fill;
    s_fill_color = s.fill_color;
    s_blend_mode = s.blendMode;
    BeginBlendMode(s.blendMode);
    image_set_tint(s.has_tint, s.tint.r, s.tint.g, s.tint.b, s.tint.a);
    gfx3d_set_texture(s.tex3d);
    s_segments = s.segments;
}

// Undoes every push still open. rlgl does not say how many there are, and a pop too many changes nothing. A push
// forgotten inside begin3d leaves the matrices one step off, so the transform is not to be trusted at the bottom of the
// stack: it is made the identity, and rlMatrixMode has the last pop write into the modelview instead of over it.
static void empty_matrix_stack() {
    const Matrix modelview = rlGetMatrixModelview();
    for (int i = 0; i < RL_MAX_MATRIX_STACK_SIZE; i++) {
        rlPopMatrix();
    }
    rlPushMatrix();
    rlLoadIdentity();
    rlMatrixMode(RL_MODELVIEW);
    rlPopMatrix();
    rlSetMatrixModelview(modelview);
}

static void reset_styles() {
    apply_stroke_size(2.0f);
    apply_font_size(18.0f);   // the most common size, so it need not be written out
    s_font_idx = engine_font_default();
    s_rect_mode = RECT_CORNER;
    s_ellipse_mode = ELLIPSE_CENTER;
    image_set_sprite_mode(SPRITE_CORNER);
    s_text_mode = TEXT_LEFT;
    s_text_valign = TEXT_TOP;
    apply_stroke(true, WHITE);
    apply_fill(false);
    image_set_tint(false, 255, 255, 255, 255);   // no tint by default; like fill and stroke, it is reset every frame
    s_blend_mode = BLEND_ALPHA;                   // the blend mode returns to its default every frame
    reset3d_frame_state();                          // the 3D texture returns to "none", hence white, every frame
    s_style_stack.clear();                        // the style stack starts afresh every frame; push and pop are balanced within draw
    BeginBlendMode(BLEND_ALPHA);
    empty_matrix_stack();                         // likewise for the matrices: the last frame may have failed inside a push
    rlLoadIdentity();
}

static int gfx_stroke_size(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_number())
        apply_stroke_size((float)args[0].as_num());
    return ctx.ret(Value{});
}

// gfx.fontSize([height]) sets the font height and ALWAYS returns the current one, so with no
// argument it is simply an accessor.
static int gfx_font_size(CallCtx& ctx) {
    Value* args = ctx.args;
    int argc = ctx.argc;
    if (argc > 0 && args[0].is_number())
        apply_font_size((float)args[0].as_num());
    return ctx.ret(Value((double)s_font_size));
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
        int idx = engine_font_index(name.c_str());
        if (idx < 0) {
            std::string known;
            for (int i = 0; i < engine_font_count(); ++i) {
                if (i > 0)
                    known += ", ";
                known += engine_font_name(i);
            }
            throw std::runtime_error("gfx.font: unknown font '" + name + "' (available: " + known + ")");
        }
        s_font_idx = idx;
    }
    return ctx.ret(Value(std::string(engine_font_name(s_font_idx))));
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
    if (!engine_font_usable(s_font_idx)) {
        // With no drawing area no font is loaded, so we return 0 rather than divide by the native
        // height — the same choice as gfx.text, which draws nothing.
        ctx.set_result(0, Value(0.0));
        ctx.set_result(1, Value(0.0));
        return 2;
    }
    // Same conversion as gfx.text, and for the same reason: measuring must agree with
    // drawing, or a number could be written but never centred.
    std::string text = drawn_text(args, argc, 0);
    Vector2 size = engine_text_size(s_font_idx, text.c_str(), s_font_size);
    ctx.set_result(0, Value((double)size.x));
    ctx.set_result(1, Value((double)size.y));
    return 2;
}

// mode_arg lives in module_utils.h: the mouse reads its button names through the same list.

// The CORNER value is 0 in each of these families, and CENTER is 1, so a mode reads straight out of
// its position in the list.
static const char* const CORNER_CENTER[] = {"corner", "center"};

static int gfx_rect_mode(CallCtx& ctx) {
    s_rect_mode = mode_arg(ctx, 0, "gfx.rectMode", CORNER_CENTER, RECT_CORNER);
    return ctx.ret(Value{});
}

static int gfx_ellipse_mode(CallCtx& ctx) {
    s_ellipse_mode = mode_arg(ctx, 0, "gfx.ellipseMode", CORNER_CENTER, ELLIPSE_CENTER);
    return ctx.ret(Value{});
}

static int gfx_sprite_mode(CallCtx& ctx) {
    image_set_sprite_mode(mode_arg(ctx, 0, "gfx.spriteMode", CORNER_CENTER, SPRITE_CORNER));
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
    s_text_mode = horizontal;
    s_text_valign = vertical;
    return ctx.ret(Value{});
}

// gfx.viewport(w, h): draw in a fixed w×h space, whatever the area's real size — the engine
// scales it up, centres it, and letterboxes what is left. With no argument the viewport is dropped
// and the area's own coordinates come back.
// It exists because a game with a fixed field otherwise has to compute its own scale, push its own
// transform, AND invert that transform for every pointer position — the last part being work only
// the engine can do right, since it is the one holding the transform.
static int gfx_viewport(CallCtx& ctx) {
    if (ctx.argc == 0) {
        s_view_w = 0;
        s_view_h = 0;
        publish_draw_size();
        return ctx.ret(Value{});
    }
    if (ctx.argc < 2)
        throw std::runtime_error("gfx.viewport: expected a width and a height");
    int w = gfx_to_int(ctx.args[0]);
    int h = gfx_to_int(ctx.args[1]);
    if (w <= 0 || h <= 0)
        throw std::runtime_error("gfx.viewport: the width and the height must be positive");
    s_view_w = w;
    s_view_h = h;
    publish_draw_size();
    return ctx.ret(Value{});
}

static int gfx_segments(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_number())
        s_segments = std::max(3, (int)args[0].as_num());
    return ctx.ret(Value{});
}

static int gfx_stroke(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 0) {
        s_has_stroke = true;                   // with no argument it (re)enables with the current colour
        return ctx.ret(Value{});
    }
    ColorRGBA k = parse_color(args, argc, "stroke");
    apply_stroke(true, rgba_color(k.r, k.g, k.b, k.a));
    // The optional size is accepted only with a Color object as first argument — stroke(Color, size).
    // For the numeric forms use gfx.strokeSize, since there the numbers are the colour.
    if ((args[0].is_map() || args[0].is_class()) && argc > 1 && args[1].is_number())
        apply_stroke_size((float)args[1].as_num());
    return ctx.ret(Value{});
}

static int gfx_no_stroke(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    s_has_stroke = false;                       // stop drawing an outline, the colour being kept
    return ctx.ret(Value{});
}

static int gfx_fill(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 0) {
        s_has_fill = true;                   // with no argument it (re)enables with the current colour
        return ctx.ret(Value{});
    }
    ColorRGBA k = parse_color(args, argc, "fill");
    apply_fill(true, rgba_color(k.r, k.g, k.b, k.a));
    return ctx.ret(Value{});
}

static int gfx_no_fill(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    s_has_fill = false;                       // stop filling, the colour being kept
    return ctx.ret(Value{});
}

// Global image tint for gfx.sprite and image.draw: a Color object, or r,g,b[,a].
static int gfx_tint(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 0)
        return ctx.ret(Value{});   // with no argument: changes nothing
    ColorRGBA k = parse_color(args, argc, "tint");   // the same signature as clear, fill and stroke
    Color c = rgba_color(k.r, k.g, k.b, k.a);
    image_set_tint(true, c.r, c.g, c.b, c.a);
    return ctx.ret(Value{});
}

static int gfx_no_tint(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    image_set_tint(false, 255, 255, 255, 255);
    return ctx.ret(Value{});
}

static int gfx_line(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 4)
        throw std::runtime_error("gfx.line: expected x1, y1, x2, y2");
    if (!s_has_stroke)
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
    if (s_rect_mode == RECT_CENTER) {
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
        if (s_has_fill)
            DrawRectangleRounded(rec, roundness, s_segments, s_fill_color);
        if (s_has_stroke) {
            StrokeWC s = stroke_params();
            if ((float)side > 2.0f * s.w) {
                draw_round_rect_stroke(rec, std::min((float)r, (float)side * 0.5f), s.w, s.c, s_segments);
            } else {
                // A stroke thicker than half the shorter side covers the whole shape. The
                // square-cornered path then fills it — measured: a 20x20 square with a 12 stroke lights
                // all 400 pixels — so we degrade the same way here rather than draw nothing.
                DrawRectangleRounded(rec, roundness, s_segments, s.c);
            }
        }
        return ctx.ret(Value{});
    }
    if (s_has_fill)
        DrawRectangle(x, y, w, h, s_fill_color);
    if (s_has_stroke) {
        StrokeWC s = stroke_params();
        DrawRectangleLinesEx(rec, s.w, s.c);
    }
    return ctx.ret(Value{});
}

static int gfx_fps(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    return ctx.ret(Value((int64_t)GetFPS()));
}

// Captures the DISPLAYED framebuffer into a PNG. Since draw() renders into the persistent
// RenderTexture, which is bound during draw, the composed screen cannot be captured here: the capture
// is DEFERRED to the end of the frame, after composition, in render_frame — or in gfx_end_draw on the
// manual path. ⚠ On WASM the file lands in the page's in-memory filesystem and no download is started
// (verified in the browser: no download event, and the file is unreachable) — there, the host capture
// below is the only way out. See s_shot_path and s_shot_pending above.
static int gfx_screenshot(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_string())
        throw std::runtime_error("gfx.screenshot: expected a file path");
    s_shot_path = args[0].as_string();
    s_shot_pending = true;
    return ctx.ret(Value{});
}

// A capture requested by the HOST — the fullscreen button, see wasm_main — rather than by the script:
// the PNG is produced IN MEMORY, encoded as base64, then collected by gfx_take_capture. Like
// gfx.screenshot it is DEFERRED to the end of the frame, the only moment when the default
// framebuffer holds the composed screen: without preserveDrawingBuffer the browser clears it after
// compositing.
static bool s_capture_pending = false;
static std::string s_capture_b64;

void gfx_request_capture() {
    s_capture_pending = true;
    s_capture_b64.clear();
}

// Forgets any request and any image not collected: a new program must not honour a capture asked for
// the previous one, after a timeout followed by "Run again".
static void gfx_reset_capture() {
    s_capture_pending = false;
    s_capture_b64.clear();
}

std::string gfx_take_capture() {
    std::string out = s_capture_b64;   // taken away: a capture is delivered once only
    s_capture_b64.clear();
    return out;
}

// Performs the pending captures, the script's (gfx.screenshot, a file) and the host's (gfx_take_capture,
// base64): ONE read of the screen serves both, so they cannot disagree on what a capture is. Called at the
// end of the frame by render_frame, when the default framebuffer holds the composed image — what is actually
// on screen.
static void flush_pending_screenshot() {
    if (!s_shot_pending && !s_capture_pending)
        return;
    // The rlgl batch must be FLUSHED before any pixel read: the render texture's composition is still
    // only a pending quad, and reading the screen here gave an entirely black image (observed in the
    // browser).
    rlDrawRenderBatchActive();
    // Read at the PHYSICAL size of the canvas: LoadImageFromScreen and TakeScreenshot use raylib's render
    // size, which is the logical one, so on a dense screen (devicePixelRatio 2 or 3) they returned only the
    // bottom-left 1/4 or 1/9 of the picture.
    Image img = {rlReadScreenPixels(s_physW, s_physH), s_physW, s_physH, 1, PIXELFORMAT_UNCOMPRESSED_R8G8B8A8};
    int size = 0;
    unsigned char* png = ExportImageToMemory(img, ".png", &size);
    UnloadImage(img);
    if (png != nullptr && size > 0) {
        if (s_capture_pending)
            s_capture_b64 = image_b64_encode(png, (size_t)size);
        if (s_shot_pending)
            SaveFileData(s_shot_path.c_str(), png, size);
    }
    if (png != nullptr)
        MemFree(png);
    s_capture_pending = false;
    s_shot_pending = false;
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
    // DrawTextEx rather than DrawText: the latter takes an int, so it would truncate the size (a
    // systematic downward bias on a scaled size) and raises anything below 10 to 10. Here the floating
    // size is passed through untouched, with no floor.
    // DrawText's spacing is fontSize/baseSize in INTEGER division, so it advances in steps — 1 from 10
    // to 19, 2 from 20 to 29 — and we keep the same intent continuously, which is the scale factor
    // itself.
    // A guard DrawText applied and that calling DrawTextEx directly lost: with no canvas the default
    // font is not loaded (null glyphs, baseSize at 0), which means a division by zero and then a null
    // dereference. Draw nothing, as before.
    if (!engine_font_usable(s_font_idx))
        return ctx.ret(Value{});
    // Converted only once the canvas is known to exist: with no drawing area nothing is drawn, so
    // an `__str` must not run either.
    std::string text = drawn_text(args, argc, 0);
    Vector2 pos = {(float)tx, (float)ty};
    // Only the anchors that need the text MEASURED pay for it: measuring walks the whole string,
    // and a baseline needs the font's ascent alone. Guarding both axes at once made "left" plus
    // "baseline" — what the Primitives sample uses — measure for nothing.
    if (s_text_mode != TEXT_LEFT || s_text_valign == TEXT_BOTTOM || s_text_valign == TEXT_MIDDLE) {
        Vector2 size = engine_text_size(s_font_idx, text.c_str(), s_font_size);
        if (s_text_mode == TEXT_CENTER)
            pos.x -= size.x / 2.0f;
        else if (s_text_mode == TEXT_RIGHT)
            pos.x -= size.x;
        if (s_text_valign == TEXT_BOTTOM)
            pos.y -= size.y;
        else if (s_text_valign == TEXT_MIDDLE)
            pos.y -= size.y / 2.0f;
    }
    if (s_text_valign == TEXT_BASELINE)
        pos.y -= engine_font_ascent(s_font_idx, s_font_size);
    engine_draw_text(s_font_idx, text.c_str(), pos, s_font_size, s_stroke_color);
    return ctx.ret(Value{});
}

static int gfx_close(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    CloseWindow();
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
    if (s_has_fill)
        poly_fill(pts, s_fill_color);
    if (s_has_stroke) {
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
    if (!s_has_stroke)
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
    if (s_has_fill)
        draw_ellipse_fill(cx, cy, rx, ry, s_fill_color, segs);
    if (s_has_stroke) {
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
    int segs = (argc > 4 && args[4].is_number()) ? std::max(3, (int)args[4].as_num()) : s_segments;
    draw_oval((float)num_arg(args, 0, "gfx.ellipse"), (float)num_arg(args, 1, "gfx.ellipse"),
             (float)num_arg(args, 2, "gfx.ellipse") * 0.5f, (float)num_arg(args, 3, "gfx.ellipse") * 0.5f, segs);
    return ctx.ret(Value{});
}

static int gfx_circle(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 3)
        throw std::runtime_error("gfx.circle: expected x, y, radius");
    int segs = (argc > 3 && args[3].is_number()) ? std::max(3, (int)args[3].as_num()) : s_segments;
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
    int segs = (int)ceilf((float)s_segments * span / (2.0f * PI));
    if (segs < 2) {
        segs = 2;
    }
    if (s_has_fill)
        draw_arc_fill(cx, cy, rx, ry, start, stop, s_fill_color, segs);
    if (s_has_stroke) {
        StrokeWC s = stroke_params();
        draw_arc_stroke(cx, cy, rx, ry, start, stop, s.w, s.c, segs);
    }
    return ctx.ret(Value{});
}

static int gfx_point(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 2)
        throw std::runtime_error("gfx.point: expected x, y");
    if (!s_has_stroke)
        return ctx.ret(Value{});
    float x = (float)num_arg(args, 0, "gfx.point");
    float y = (float)num_arg(args, 1, "gfx.point");
    DrawCircleV({x, y}, s_stroke_size, s_stroke_color);
    return ctx.ret(Value{});
}

#ifndef __EMSCRIPTEN__
static bool s_quit = false; // the native loop only (WASM: emscripten_cancel_main_loop)
#endif

// The frame delta is measured BY US: a wall clock (GetTime()) read at a SINGLE point per frame, on
// entry to render_frame. raylib's GetFrameTime() and GetFPS() are NOT used: in our web loop — one
// requestAnimationFrame per frame, drawing into a persistent RenderTexture — their notion of a frame,
// update plus draw, leaves out the rAF wait BETWEEN two frames, so dt comes out too small. The
// consequences were a deltaTime too small, hence a simulation in slow motion, and an overestimated FPS
// (76 displayed for a real 60). The wall gap between two frame entries, by contrast, is exact.
//
// A frame the loop did not RUN is not time the program spent, and that interruption is DECLARED,
// never guessed. Whoever stops the loop — the playground's pause button, a hidden tab, a window
// losing focus — arms gfx_clock_break(), and the first frame back counts ZERO instead of the wall
// gap. Capping the gap instead was tried and rejected: it still credited the bound itself (0.25 s
// of animation appearing out of nowhere on every resume) and it punished a frame that was merely
// slow. Measured before any of this: a 5 s pause produced a deltaTime of 5.126 s, with elapsedTime
// jumping from 4.88 to 12.25, sending every tween straight to its end.
static double s_frame_dt = 0.0;          // the last frame's duration, in seconds
static double s_break_seconds = -1.0;    // what the next gap counts when it covers an interruption, else negative
static double s_last_frame_time = -1.0;  // the previous frame's timestamp
static double s_fps_ema = 0.0;           // the smoothed FPS, an exponential average
static MemoryWatch s_memory_watch;      // has the memory grown a lot (frame_rate.h)
static RateWatch s_rate_watch;           // the best of it over the last seconds: what the screen gives (frame_rate.h)

// Whether the program's loop runs, or can be resumed: not before gfx.run, nor after gfx.quit or an error.
static bool s_loop_alive = false;

// window.hidden(): the program goes out of sight and may never run again, so what it wants to keep is kept now.
static void call_hidden_if_any() {
    if (s_loop_alive)
        call_window("hidden", nullptr, 0);
}

// Declares that the loop stopped: the next frame's gap covers the interruption, not running time.
// Called by the host (the playground's pause and its capture, which resumes the loop for one frame)
// and by the engine itself when the window comes back.
void gfx_clock_break(double seconds) {
    // The buttons of a debugger take the focus and give it back: that break must not undo the debugger's own.
    s_break_seconds = std::max(s_break_seconds, seconds);
}

#ifndef __EMSCRIPTEN__
// Desktop: losing focus or being minimised may stop the loop, depending on the platform and the
// window manager. The transition is what matters — coming BACK is where a gap would otherwise be
// credited — so one frame is written off at that point. When the loop kept running throughout, that
// costs one frame's worth of time, which no animation can show.
static bool s_window_active = true;

static bool s_window_minimized = false;

static void check_window_activity() {
    bool minimized = IsWindowMinimized();
    if (minimized && !s_window_minimized)
        call_hidden_if_any();
    s_window_minimized = minimized;
    bool active = IsWindowFocused() && !minimized;
    if (active && !s_window_active)
        gfx_clock_break();
    s_window_active = active;
}
#else
// The web signals it properly: the browser stops calling requestAnimationFrame for a hidden tab and
// fires visibilitychange, blur and focus. The listeners are installed ONCE and only raise a flag,
// which the frame reads — a call back into C would mean an export to keep in step with this file.
static void install_clock_watch() {
    static bool installed = false;
    if (installed)
        return;
    installed = true;
    EM_ASM({
        if (window.__ollinClockWatch)
            return;
        window.__ollinClockWatch = 1;
        window.__ollinClockBreak = 0;
        var mark = function() { window.__ollinClockBreak = 1; };
        document.addEventListener('visibilitychange', mark);
        window.addEventListener('focus', mark);
        window.addEventListener('blur', mark);
        window.addEventListener('pageshow', mark);
    });
}

static void check_window_activity() {
    install_clock_watch();
    if (EM_ASM_INT({
            var b = window.__ollinClockBreak;
            window.__ollinClockBreak = 0;
            return b ? 1 : 0;
        }))
        gfx_clock_break();
}
#endif

// Memory and FPS overlay drawn by the engine after each frame, in the BOTTOM right corner — the top is
// left to the `ui` interface. A bright colour plus a drop shadow keeps it readable whatever the scene's
// background.
static const int OVERLAY_SIZE = 16;
static const int OVERLAY_MARGIN = 8;

void gfx_set_stats_visible(bool visible) {
    s_stats_host = visible;
}

// gfx.stats([enabled]): shows or hides the memory and frame-rate readout. With no argument it
// shows it, as gfx.antialias turns smoothing back on. Pure state, like antialias: no window needed.
static int gfx_stats(CallCtx& ctx) {
    s_stats_program = flag_arg(ctx.args, ctx.argc, 0, "gfx.stats", true);
    return ctx.ret(Value{});
}

static void draw_fps_overlay() {
    // FPS computed from OUR delta, which is reliable, and smoothed to avoid flicker. Kept up to date
    // even while the readout is hidden, so it does not start from a stale value when it comes back.
    if (s_frame_dt > 0.0) {
        double inst = 1.0 / s_frame_dt;
        s_fps_ema = (s_fps_ema <= 0.0) ? inst : (s_fps_ema * 0.9 + inst * 0.1);
        s_rate_watch.feed(s_frame_dt);
        if (s_memory_watch.sample_due(s_frame_dt))
            s_memory_watch.sample((double)ollin_heap_bytes());
    }
    if (!s_stats_program || !s_stats_host)
        return;
    int fps = (int)(s_fps_ema + 0.5);
    // The rate is shown only when it falls more than 5 % under what the screen gives. The browser's loop waits for
    // the screen, so the screen's rate is the best the program reached; natively the loop is held at 60 and the
    // monitor may give less.
    bool slow = false;
    if (s_rate_watch.warm()) {
#ifdef __EMSCRIPTEN__
        double target = display_rate_from_best(s_rate_watch.best());
#else
        int monitor_rate = GetMonitorRefreshRate(GetCurrentMonitor());
        double target = (monitor_rate > 0 && monitor_rate < 60) ? monitor_rate : 60.0;
#endif
        slow = fps_below_target(s_fps_ema, target);
    }
    // The memory when it has grown a lot, KB below 1 MB and MB above, and the rate when it is slow; nothing otherwise.
    bool surging = s_memory_watch.surging();
    if (!slow && !surging)
        return;
    double kb = ollin_heap_bytes() / 1024.0;
    const char* memory = kb >= 1024.0 ? TextFormat("%.1f Mo", kb / 1024.0) : TextFormat("%.0f Ko", kb);
    const char* buf = !surging ? TextFormat("%d fps", fps) : slow ? TextFormat("%s  %d fps", memory, fps) : memory;
    const int size = OVERLAY_SIZE, margin = OVERLAY_MARGIN;
    int tw = MeasureText(buf, size);
    int x = s_logicalW - tw - margin;
    int y = s_logicalH - size - margin;
    DrawText(buf, x + 1, y + 1, size, BLACK);     // a drop shadow, for contrast
    DrawText(buf, x, y, size, {0, 228, 48, 255}); // bright green (lime)
}

static int gfx_quit(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    s_loop_alive = false;
#ifdef __EMSCRIPTEN__
    emscripten_cancel_main_loop();
#else
    s_quit = true;
#endif
    return ctx.ret(Value{});
}

// Time accumulated since the program started, reset to 0 on every gfx_run.
static double s_elapsed_time = 0.0;

// Updates deltaTime and elapsedTime in the VM and calls update(dt) when it is defined.
static Value s_update_callback;
static void call_update_if_any() {
    double dt = s_frame_dt;   // our own reliable measure, not GetFrameTime() (see above)
    s_elapsed_time += dt;
    VM* vm = VM::current();
    vm->set_global("deltaTime", Value(dt));
    vm->set_global("elapsedTime", Value(s_elapsed_time));
    if (s_update_callback.is_callable())
        vm->call_value(s_update_callback, Value(dt));
}

// Renders ONE frame. The context is NOT cleared by default: draw() paints into the persistent target
// s_target — it is up to draw() to call gfx.clear() for a fresh background — then s_target is
// blitted to the screen and the FPS overlay is laid ON TOP, so it stays crisp and never accumulates.
// `tex` and `drawing` report which blocks are open, for a safe cleanup should draw() throw inside the
// web loop.
// The shared prelude of a frame: default styles, input, logic (update), then the user's rendering
// (draw). Shared by both paths of render_frame.
static void run_user_callbacks(const Value& draw_fn) {
    reset_styles();
    keyboard_poll();
    // The widgets see the click BEFORE the script: when they consume it, mouse.pressed is not called,
    // so clicking a button does not also trigger the scene's action. That is the reason for a native
    // module rather than an Ollin class.
    // Contacts first: a `mouse` callback may read touch.count(), since mouse emulation on a single
    // finger delivers the gesture twice and it is up to the script to decide.
    touch_begin_frame();
    motion_begin_frame();
    mouse_poll(ui_poll());
    // Multitouch comes AFTER the mouse and does not replace it: on a single finger the system emulates
    // the mouse, so both families of callbacks fire. A script picks the one it listens to — a deliberate
    // decision: nothing is filtered.
    touch_poll();
    // Sound opens on the first gesture: the browser refuses to sound before an interaction, so the
    // script has nothing to write for its beeps to come out. The keyboard goes through its own module,
    // because keyboard_poll has already CONSUMED raylib's queue and GetKeyPressed would return nothing
    // here.
    if (IsMouseButtonPressed(MOUSE_BUTTON_LEFT) || GetTouchPointCount() > 0 || keyboard_pressed_any())
        audio_wake();
    audio_update();
    sound_update();
    // The tweens are advanced BEFORE the logic and the drawing, so update() and draw() both see this
    // frame's values. Same dt as the deltaTime global.
    tween_update_all(s_frame_dt);
    // The answers that have come in are delivered before update() too, for the same reason: it sees them
    // in the frame they arrived.
    https_poll();
    call_update_if_any();
    // Without a persistent target (render_frame's direct fallback) nothing stays on the screen between two frames: draw every time.
    bool draw_now = s_looping || s_redraw_pending || !s_target_ready;
    s_redraw_pending = false;
    if (draw_now)
        VM::current()->call_value(const_cast<Value&>(draw_fn));
    end3d_internal();   // a no-op outside 3D; otherwise it flushes and closes, should draw() have forgotten end3d
    empty_matrix_stack();   // a push left open would move the composition that follows
    engine_text_run_end();   // likewise for the text shader: the composition and the overlay must not read through it
}

// The interface is drawn with the engine fonts too, and leaves their shader bound like a script does.
static void draw_interface() {
    ui_draw();
    engine_text_run_end();
}

// Binds the frame's render target and installs the projection draw() works in. Also the way back from a nested render texture
// (image.beginDraw inside draw()): raylib's EndTextureMode returns to the SCREEN, not to the target that was bound before.
static bool s_frame_target_bound = false;
static void bind_frame_target() {
    BeginTextureMode(s_target);   // binds the FBO; does NOT clear
    // The RT is at physical resolution, but BeginTextureMode installed a projection in physical
    // pixels. We replace it with the LOGICAL extents, origin at the top left as raylib does, so
    // draw() keeps logical coordinates over [0,w]×[0,h] while rendering at full physical
    // resolution. This goes on the PROJECTION and not the modelview, so it survives
    // gfx.resetTransform.
    rlMatrixMode(RL_PROJECTION);
    rlLoadIdentity();
    // Under a viewport the extents are the VIRTUAL ones, so draw() works in that space while the
    // texture keeps the device's resolution: a scaled-up sprite stays crisp (its texture is
    // sampled NEAREST) and text stays smooth.
    //
    // The DEPTH window is deliberately wide, and raylib's own 2D is not. rlgl gives every 2D
    // vertex the batch's layering depth, which starts at -1, and raylib's near/far of 0..1 puts
    // the drawing flat against the far wall of a window ONE unit deep — so anything that moved
    // a vertex in z fell out of it. A rotation about X or Y turns the shape's own extent into
    // depth (20 degrees about X sends a y of 25 to a z of 8.5), which is why one used to clip a
    // 2D drawing away but for a thin band. Straddling the drawing plane by the area's own size
    // leaves room for any out-of-plane turn of any shape that fits on screen, and a card can be
    // flipped with rotateY. It costs nothing and changes no existing drawing: the 2D pass runs
    // with the depth TEST OFF (EndMode3D disables it), so the layering depth only ever decided
    // clipping, never what covers what — that stays the order things are drawn in.
    int draw_w = (s_view_w > 0 ? s_view_w : s_logicalW);
    int draw_h = (s_view_w > 0 ? s_view_h : s_logicalH);
    // At least 1 deep: gfx.canvas does not refuse a size of zero the way gfx.viewport
    // does, and a span of zero would divide by far - near in the ortho matrix, leaving a NaN
    // projection that draws nothing at all.
    double span = (draw_w + draw_h > 0 ? (double)(draw_w + draw_h) : 1.0);
    rlOrtho(0, draw_w, draw_h, 0, -span, span);
    rlMatrixMode(RL_MODELVIEW);
    rlLoadIdentity();
}

// An image.beginDraw inside draw() is a block nested in the frame's own, which raylib knows nothing of: its
// EndTextureMode goes to the screen, so the rest of draw() would be drawn there and the composed frame would miss it.
static bool s_nested_in_frame = false;
static Matrix s_frame_modelview;
static bool s_transform_aside = false;   // the transform of a gfx.push around the block is set aside

void gfx_begin_nested_target(const RenderTexture2D& target) {
    s_nested_in_frame = s_frame_target_bound;
    if (s_nested_in_frame) {
        s_frame_modelview = rlGetMatrixModelview();
    }
    BeginTextureMode(target);
    // That resets the modelview, and not the transform a gfx.push opened: the drawing would land beside the image.
    const Matrix around = rlGetMatrixTransform();
    const Matrix identity = MatrixIdentity();
    s_transform_aside = std::memcmp(&around, &identity, sizeof(Matrix)) != 0;
    if (s_transform_aside) {
        rlPushMatrix();
        rlLoadIdentity();
    }
}

void gfx_end_nested_target() {
    if (s_transform_aside) {
        s_transform_aside = false;
        rlPopMatrix();
    }
    EndTextureMode();
    if (!s_nested_in_frame) {
        return;
    }
    s_nested_in_frame = false;
    bind_frame_target();
    rlMultMatrixf(MatrixToFloat(s_frame_modelview));
    // rlMatrixMode, which every Begin/EndTextureMode calls, points rlgl's current matrix back at the modelview: inside a gfx.push
    // it should be the transform that translate and pop work on, or the pop restores the wrong one and the translation of the
    // push is left behind, growing a little every frame. A push and a pop put the pointer where it belongs, and change nothing else.
    rlPushMatrix();
    rlPopMatrix();
}

static void render_frame(const Value& draw_fn, bool* tex, bool* drawing) {
    *tex = false;
    *drawing = false;
    // Frame delta: the wall gap since the previous frame's entry, which includes the rAF wait, unlike
    // GetFrameTime. On the first frame dt is 0.
    double now = GetTime();
    follow_area();   // before the render target is bound: a new size replaces it
    check_window_activity();
    if (s_break_seconds >= 0.0)
        s_frame_dt = s_break_seconds;
    else
        s_frame_dt = s_last_frame_time < 0.0 ? 0.0 : now - s_last_frame_time;
    s_break_seconds = -1.0;
    s_last_frame_time = now;
    if (s_target_ready) {
        bind_frame_target();
        s_frame_target_bound = true;
        *tex = true;
        run_user_callbacks(draw_fn);
        *tex = false;
        s_frame_target_bound = false;
        EndTextureMode();

        BeginDrawing();
        *drawing = true;
        if (s_physW != GetScreenWidth() || s_physH != GetScreenHeight())
            rlViewport(0, 0, s_physW, s_physH);
        // OPAQUE composition (src=ONE, dst=ZERO): the RT's RGB is copied as is, ignoring ITS alpha
        // channel — otherwise an RT with low alpha, after a clear(...,a) fade or translucent drawing,
        // would look ghostly. It is also essential not to inherit the blend mode draw() left behind
        // (ADD, say), which would distort both the composition and the overlay.
        rlSetBlendFactors(RL_ONE, RL_ZERO, RL_FUNC_ADD);
        BeginBlendMode(BLEND_CUSTOM);
        // s_target is at the physical resolution and stored bottom-up, so the source is the RT's real
        // size with a negative height to display it upright, and the destination is in logical
        // coordinates, filling the screen through the physical viewport — a 1:1 pixel mapping with no
        // resampling, except when gfx.viewport(w, h) is active, where the bilinear filter is what
        // smooths the scale-up/down to the virtual size.
        float vscale = 1.0f, voff_x = 0.0f, voff_y = 0.0f;
        Rectangle dest{0.0f, 0.0f, (float)s_logicalW, (float)s_logicalH};
        if (view_geometry(&vscale, &voff_x, &voff_y)) {
            // The area is wider or taller than the viewport, so the bands must be painted: without
            // this the previous frame would stay visible either side of the field.
            ClearBackground(BLACK);
            dest = Rectangle{voff_x, voff_y, (float)s_view_w * vscale, (float)s_view_h * vscale};
        }
        // FXAA smooths the RT's hard, unsampled edges on the way out — see load_fxaa_shader, which
        // uploads texelSize and spanMax once (they change only on gfx.canvas/antialias, not
        // per frame). Guarded by s_fxaa_ready (the shader's own load) AND s_fxaa_enabled
        // (gfx.antialias).
        bool use_fxaa = s_fxaa_ready && s_fxaa_enabled;
        if (use_fxaa) {
            BeginShaderMode(s_fxaa);
        }
        DrawTexturePro(s_target.texture,
                       Rectangle{0.0f, 0.0f, (float)s_targetW, -(float)s_targetH},
                       dest, Vector2{0.0f, 0.0f}, 0.0f, WHITE);
        if (use_fxaa) {
            EndShaderMode();
        }
        // The interface is INDEPENDENT of the viewport: it is drawn here, over the composed field
        // and in the area's own coordinates, so widgets keep their size whatever virtual resolution
        // the game chose — and they stay outside the letterbox. Still before the screenshot flush,
        // which is what captures them.
        // Normal blending from here to the end of the frame: the interface, then the FPS overlay.
        // The screenshot in between only READS pixels, so no blend state is restored for it.
        BeginBlendMode(BLEND_ALPHA);
        draw_interface();
        flush_pending_screenshot();      // captures the composed screen, before the FPS overlay
        draw_fps_overlay();
        *drawing = false;
        EndDrawing();
    } else {
        // Fallback: no persistent canvas configured, so render directly, as the engine used to.
        BeginDrawing();
        *drawing = true;
        if (s_physW != GetScreenWidth() || s_physH != GetScreenHeight())
            rlViewport(0, 0, s_physW, s_physH);
        run_user_callbacks(draw_fn);
        draw_interface();                // no composition here, so the interface follows the scene
        flush_pending_screenshot();      // captures the screen, before the FPS overlay
        draw_fps_overlay();
        *drawing = false;
        EndDrawing();
    }
}

#ifdef __EMSCRIPTEN__
static Value s_run_callback;

static void stop_on_error(const std::exception& e) {
    s_loop_alive = false;
    emscripten_cancel_main_loop();
    EM_ASM({
        if (typeof window !== 'undefined' && window.__ollinFrameError)
            window.__ollinFrameError(UTF8ToString($0));
    }, e.what());
}

#ifdef OLLIN_DEBUGGER
// A program stopped inside a frame has drawn into the frame's target, which nobody sees before the frame ends. The page gets
// a COPY to lay over the canvas: composing it here, in the middle of whatever the script is drawing (3D, a shader, a clip,
// a blend mode), would have to put all of that back, and a blit to the multisampled screen is refused.
void gfx_show_unfinished_frame() {
    if (!s_frame_target_bound)
        return;
    rlDrawRenderBatchActive();
    const unsigned int drawing = rlGetActiveFramebuffer();
    rlEnableFramebuffer(s_target.id);
    unsigned char* pixels = rlReadScreenPixels(s_targetW, s_targetH);
    rlEnableFramebuffer(drawing);
    float scale = 1.0f, off_x = 0.0f, off_y = 0.0f;
    const bool viewport = view_geometry(&scale, &off_x, &off_y);
    EM_ASM({ window.__ollinDebug.picture(HEAPU8.slice($0, $0 + $1 * $2 * 4), $1, $2, $3, $4); }, pixels, s_targetW,
           s_targetH, viewport ? s_view_w * scale : s_logicalW, viewport ? s_view_h * scale : s_logicalH);
    MemFree(pixels);
}
#endif

static void emscripten_frame() {
#ifdef OLLIN_DEBUGGER
    debugger().breathed();
#endif
    // A runtime error in update() or draw() surfaces here, outside ollin_run's try/catch, since the loop
    // is asynchronous. Uncaught, the exception would crash the WASM silently and freeze the screen. We
    // catch it, stop the loop, and hand the message to the playground to display in place of the
    // canvas.
    bool tex = false, drawing = false;
    try {
        render_frame(s_run_callback, &tex, &drawing);
    } catch (const std::exception& e) {
        engine_text_run_end();     // and the text shader a failed frame left bound
        s_frame_target_bound = false;
        if (tex)                   // close the blocks left open, without ending twice
            EndTextureMode();
        if (drawing)
            EndDrawing();
        stop_on_error(e);
    }
}

// Between two frames: the browser's events do not interrupt one.
void gfx_program_hidden(bool last) {
    try {
        call_hidden_if_any();
    } catch (const std::exception& e) {
        stop_on_error(e);
    }
    if (last)
        s_loop_alive = false;
}
#endif

static int gfx_run(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.run: expected callback function");
    if (s_run_active)   // already started for this program, so the second call is ignored (see s_run_active)
        return ctx.ret(Value{});
    s_run_active = true;
    s_loop_alive = true;
    Value fn = args[0];
    s_elapsed_time = 0.0;
    s_last_frame_time = -1.0;   // first frame: dt = 0, so there is no initial jump
    s_fps_ema = 0.0;
    s_rate_watch.reset();
    s_memory_watch.reset();
    keyboard_reset();            // a fresh keyboard state: the static s_down survives between WASM runs
    s_update_callback = VM::current()->get_global("update");
#ifdef __EMSCRIPTEN__
    s_run_callback = fn;
    emscripten_set_main_loop(emscripten_frame, 0, 0);
#else
    s_quit = false;
    while (!WindowShouldClose() && !s_quit) {
        bool tex = false, drawing = false;
        render_frame(fn, &tex, &drawing);
    }
    call_hidden_if_any();        // the window was closed; nothing after gfx.quit
    s_loop_alive = false;
    if (s_target_ready) {
        UnloadRenderTexture(s_target);
        s_target_ready = false;
    }
    CloseWindow();
#endif
    return ctx.ret(Value{});
}

// Matrix transformations and style contexts.
// push and pop save and restore BOTH the matrix AND the style, as in Processing and p5.
// pushMatrix and popMatrix cover the matrix alone; pushStyle and popStyle the style alone.
static int gfx_push(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    rlPushMatrix();
    s_style_stack.push_back(capture_style());
    return ctx.ret(Value{});
}

static int gfx_pop(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    if (!s_style_stack.empty()) {
        restore_style(s_style_stack.back());
        s_style_stack.pop_back();
    }
    rlPopMatrix();
    return ctx.ret(Value{});
}

static int gfx_push_matrix(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    rlPushMatrix();
    return ctx.ret(Value{});
}

static int gfx_pop_matrix(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    rlPopMatrix();
    return ctx.ret(Value{});
}

static int gfx_push_style(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    s_style_stack.push_back(capture_style());
    return ctx.ret(Value{});
}

static int gfx_pop_style(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    if (!s_style_stack.empty()) {
        restore_style(s_style_stack.back());
        s_style_stack.pop_back();
    }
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
    rlTranslatef(x, y, z);
    return ctx.ret(Value{});
}

// A rotation of deg degrees (argument 0) about the axis (ax,ay,az) — the common factor of rotate,
// whose default axis is Z, and of rotateX, rotateY and rotateZ.
//
// About X or Y a 2D shape leaves its plane: the shape's own extent becomes DEPTH (20 degrees about
// X sends a y of 25 to a z of 8.5). That works — the 2D projection's depth window straddles the
// drawing plane by the area's own size, see render_frame — and it gives an ORTHOGRAPHIC turn: a
// square narrows to a sliver at 90 degrees, with no perspective, since a flat projection has no
// vanishing point. It used to clip the drawing away but for a thin band.
static void rotate_axis(Value* args, int argc, float ax, float ay, float az, const char* fn) {
    rlRotatef((float)num_arg(args, argc, 0, fn), ax, ay, az);
}

// gfx.rotate(deg [, ax, ay, az]): with no axis it turns about Z, with all three components it is
// a 3D rotation about (ax,ay,az). A PARTIAL axis, two or three arguments, is an ERROR — we do not
// silently fall back to Z.
static int gfx_rotate(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc == 1) {
        rotate_axis(args, argc, 0.0f, 0.0f, 1.0f, "gfx.rotate");   // the Z axis by default
    } else if (argc >= 4) {
        rlRotatef((float)num_arg(args, argc, 0, "gfx.rotate"), (float)num_arg(args, argc, 1, "gfx.rotate"),
                  (float)num_arg(args, argc, 2, "gfx.rotate"), (float)num_arg(args, argc, 3, "gfx.rotate"));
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
// A single argument scales Z only in a 3D block. rlgl gives EVERY 2D vertex a z of its own, the
// batch's layering depth (rlgl.h, currentDepth), and scaling that would slide the whole drawing in
// depth for no reason a 2D script could want — it would then sit at a different depth from
// everything drawn under another scale. It used to be worse than pointless: with raylib's original
// depth window, one unit deep, gfx.scale(40) drew NOTHING AT ALL, a blank screen with no
// error, while two arguments worked — which is what made it so puzzling.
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
    rlScalef(sx, sy, sz);
    return ctx.ret(Value{});
}

static int gfx_reset_transform(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    rlLoadIdentity();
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

    bool has = false;
    unsigned char r = 255, g = 255, b = 255, a = 255;
    image_get_tint(&has, &r, &g, &b, &a);
    image_draw_sprite(id, x, y, dw, dh, r, g, b, a);
    return ctx.ret(Value{});
}


// The `blend` module exposes the blend modes through raylib's enums DIRECTLY, keeping a single source
// of truth with no literals to maintain or check. It is defined here rather than in modules.cpp,
// because that file also compiles without raylib.
Value make_blend_module() {
    return MapBuilder()
        .int_num("ALPHA", BLEND_ALPHA)
        .int_num("ADD", BLEND_ADDITIVE)
        .int_num("MULTIPLY", BLEND_MULTIPLIED)
        .int_num("ADD_COLORS", BLEND_ADD_COLORS)
        .int_num("SUBTRACT", BLEND_SUBTRACT_COLORS)
        .int_num("PREMULTIPLY", BLEND_ALPHA_PREMULTIPLY)
        .done();
}

Value make_graphics_module() {
    Value m = Value::make_map();
    m.map_set(Value(std::string("canvas")), Value::make_builtin(gfx_canvas));
    m.map_set(Value(std::string("isOpen")), Value::make_builtin(gfx_is_open));
    m.map_set(Value(std::string("beginDraw")), Value::make_builtin(with_area<gfx_begin_draw>));
    m.map_set(Value(std::string("endDraw")), Value::make_builtin(with_area<gfx_end_draw>));
    m.map_set(Value(std::string("clear")), Value::make_builtin(with_area<gfx_clear>));
    m.map_set(Value(std::string("blendMode")), Value::make_builtin(with_area<gfx_blend_mode>));
    m.map_set(Value(std::string("antialias")), Value::make_builtin(gfx_antialias));
    m.map_set(Value(std::string("stats")), Value::make_builtin(gfx_stats));
    m.map_set(Value(std::string("fitArea")), Value::make_builtin(gfx_fit_area));
    m.map_set(Value(std::string("noLoop")), Value::make_builtin(gfx_no_loop));
    m.map_set(Value(std::string("loop")), Value::make_builtin(gfx_loop));
    m.map_set(Value(std::string("redraw")), Value::make_builtin(gfx_redraw));
    m.map_set(Value(std::string("strokeSize")), Value::make_builtin(gfx_stroke_size));
    m.map_set(Value(std::string("segments")), Value::make_builtin(gfx_segments));
    m.map_set(Value(std::string("stroke")), Value::make_builtin(gfx_stroke));
    m.map_set(Value(std::string("noStroke")), Value::make_builtin(gfx_no_stroke));
    m.map_set(Value(std::string("fill")), Value::make_builtin(gfx_fill));
    m.map_set(Value(std::string("noFill")), Value::make_builtin(gfx_no_fill));
    m.map_set(Value(std::string("tint")), Value::make_builtin(gfx_tint));
    m.map_set(Value(std::string("noTint")), Value::make_builtin(gfx_no_tint));
    m.map_set(Value(std::string("line")), Value::make_builtin(with_area_text_safe<gfx_line>));
    m.map_set(Value(std::string("rect")), Value::make_builtin(with_area_text_safe<gfx_rect>));
    m.map_set(Value(std::string("fps")), Value::make_builtin(gfx_fps));
    m.map_set(Value(std::string("screenshot")), Value::make_builtin(gfx_screenshot));
    m.map_set(Value(std::string("text")), Value::make_builtin(with_area_text_safe<gfx_text>));
    m.map_set(Value(std::string("fontSize")), Value::make_builtin(gfx_font_size));
    m.map_set(Value(std::string("font")), Value::make_builtin(gfx_font));
    m.map_set(Value(std::string("measureText")), Value::make_builtin(with_area_text_safe<gfx_measure_text>));
    m.map_set(Value(std::string("rectMode")), Value::make_builtin(gfx_rect_mode));
    m.map_set(Value(std::string("ellipseMode")), Value::make_builtin(gfx_ellipse_mode));
    m.map_set(Value(std::string("spriteMode")), Value::make_builtin(gfx_sprite_mode));
    m.map_set(Value(std::string("textMode")), Value::make_builtin(gfx_text_mode));
    m.map_set(Value(std::string("viewport")), Value::make_builtin(gfx_viewport));
    m.map_set(Value(std::string("close")), Value::make_builtin(with_area<gfx_close>));
    m.map_set(Value(std::string("quit")), Value::make_builtin(gfx_quit));
    m.map_set(Value(std::string("run")), Value::make_builtin(with_area<gfx_run>));
    m.map_set(Value(std::string("push")), Value::make_builtin(with_area_text_safe<gfx_push>));
    m.map_set(Value(std::string("pop")), Value::make_builtin(with_area_text_safe<gfx_pop>));
    m.map_set(Value(std::string("pushMatrix")), Value::make_builtin(with_area_text_safe<gfx_push_matrix>));
    m.map_set(Value(std::string("popMatrix")), Value::make_builtin(with_area_text_safe<gfx_pop_matrix>));
    m.map_set(Value(std::string("pushStyle")), Value::make_builtin(gfx_push_style));
    m.map_set(Value(std::string("popStyle")), Value::make_builtin(with_area_text_safe<gfx_pop_style>));
    m.map_set(Value(std::string("translate")), Value::make_builtin(with_matrix<gfx_translate>));
    m.map_set(Value(std::string("rotate")), Value::make_builtin(with_matrix<gfx_rotate>));
    m.map_set(Value(std::string("rotateX")), Value::make_builtin(with_matrix<gfx_rotate_x>));
    m.map_set(Value(std::string("rotateY")), Value::make_builtin(with_matrix<gfx_rotate_y>));
    m.map_set(Value(std::string("rotateZ")), Value::make_builtin(with_matrix<gfx_rotate_z>));
    m.map_set(Value(std::string("scale")), Value::make_builtin(with_matrix<gfx_scale>));
    m.map_set(Value(std::string("resetTransform")), Value::make_builtin(with_matrix<gfx_reset_transform>));
    m.map_set(Value(std::string("polygon")), Value::make_builtin(with_area_text_safe<gfx_polygon>));
    m.map_set(Value(std::string("polyline")), Value::make_builtin(with_area_text_safe<gfx_polyline>));
    m.map_set(Value(std::string("ellipse")), Value::make_builtin(with_area_text_safe<gfx_ellipse>));
    m.map_set(Value(std::string("circle")), Value::make_builtin(with_area_text_safe<gfx_circle>));
    m.map_set(Value(std::string("arc")), Value::make_builtin(with_area_text_safe<gfx_arc>));
    m.map_set(Value(std::string("point")), Value::make_builtin(with_area_text_safe<gfx_point>));
    m.map_set(Value(std::string("sprite")), Value::make_builtin(with_area<gfx_sprite>));
    register3d_graphics(m);   // 3D: the camera, begin3d/end3d, the primitives, the lighting and the texture — graphics3d.cpp
    // The colour constants are NOT here: use the `palette` module.
    return m;
}
