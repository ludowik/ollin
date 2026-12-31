// The drawing area, the frame loop, the captures of the screen, and the registry of the gfx module.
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
#include <stdexcept>
#include <vector>
#include <algorithm>
#include <string>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#endif
#ifdef OLLIN_DEBUGGER
#include "../debugger.h"
#endif

// The drawing area: the window, or the page's canvas.
struct Area {
    int width = 0;    // in logical units, as set by gfx.canvas
    int height = 0;
    int phys_w = 0;   // in the device's pixels
    int phys_h = 0;
    // The viewport: a fixed drawing space, scaled and centred in the area. 0 means none, and then every
    // coordinate is the area's own.
    int view_w = 0;
    int view_h = 0;
    // gfx.fitArea: the canvas follows the host's drawing area — rotation, window resize, a moved
    // divider. A setting of THIS program, reset when a program starts (gfx_program_reset) and NOT by
    // gfx.canvas: the implicit canvas is created AFTER setup(), where a script has already turned it on.
    bool follow_host = false;
};
static Area s_area;

// What draw() renders into. PERSISTENT: it is NOT cleared between frames — it is up to draw() to call gfx.clear() when it
// wants a fresh background. It is blitted to the screen every frame with the FPS overlay ON TOP, so the overlay stays crisp
// and does not smear.
struct FrameTarget {
    RenderTexture2D rt{};
    bool ready = false;
    int width = 0;   // always the area's physical size, never a separate density (see create_render_target)
    int height = 0;
};
static FrameTarget s_frame;

// FXAA post-process, applied on the final composite draw only — draw() itself is untouched. The
// RenderTexture has no MSAA, and a thin animated stroke rasterises
// with a hard edge that pops between pixel rows frame to frame; FXAA smooths that edge after the
// fact from the composed image's own luma, cheaply, without a second render target.
struct Fxaa {
    Shader shader{};
    bool ready = false;
    int loc_texel = -1;
    int loc_span = -1;
    // Script-level state (gfx.antialias), independent of `ready`: the shader still loads
    // either way, so toggling it costs no reload. Reset to these defaults on every gfx.canvas —
    // a preference of the RUNNING PROGRAM, not of the host, like the 3D lighting state.
    bool enabled = true;
    float span = 8.0f;   // edge-search reach in texels — see fxaa.frag's spanMax
};
static Fxaa s_fxaa;

// The memory and frame-rate readout. Whether it is drawn takes TWO switches, and both must be on: the program's (gfx.stats)
// and the host's (gfx_set_stats_visible). They are separate because they are reset at different
// moments — the program's goes back on at every program start, whereas the host's must survive it, or
// a host that hid the readout before launching a program would find it back on.
struct Stats {
    bool program = true;
    bool host = true;
    double fps = 0.0;     // smoothed, an exponential average
    MemoryWatch memory;   // has the memory grown a lot (frame_rate.h)
    RateWatch rate;       // the best of it over the last seconds: what the screen gives (frame_rate.h)
};
static Stats s_stats;

// The captures of the screen, DEFERRED to the end of the frame, the only moment when the default framebuffer holds the composed
// screen: draw() renders into the frame's target, and without preserveDrawingBuffer the browser clears the canvas after
// compositing. Forgotten by gfx.canvas: a new program must not honour one asked for the previous one, after a timeout followed
// by "Run again".
struct Capture {
    bool to_file = false;   // asked by the script, gfx.screenshot
    std::string path;
    bool to_host = false;   // asked by the page's button (see wasm_main): made in memory, taken by gfx_take_capture
    std::string b64;
};
static Capture s_capture;

// The frame loop, and the time it counts.
//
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
struct Loop {
    // ONE gfx.run per program. The engine (run_entry_hooks) calls gfx.run(draw) automatically
    // when a draw() exists; if the script ALSO calls it explicitly we would get two loops, hence a double
    // CloseWindow (a native crash) or a double emscripten_set_main_loop on WASM. This guard ignores the
    // second call, and is reset to false in gfx_canvas — the start of a program — so a playground re-run
    // works.
    bool started = false;
    // Whether the program's loop runs, or can be resumed: not before gfx.run, nor after gfx.quit or an error.
    bool alive = false;
    // gfx.noLoop / loop / redraw: whether the engine calls draw() on every frame. Everything else about a frame
    // goes on as it did — update(), the input, the tweens, the composition, the interface — and the render
    // target is persistent, so the picture draw() left is what stays on the screen. A program starts with ONE draw
    // owed, so that a noLoop() written in setup() still gets its picture drawn once.
    // Settings of THIS program, reset by gfx_program_reset (the implicit canvas is created after setup()).
    bool draws = true;
    bool draw_owed = true;
    double dt = 0.0;              // the last frame's duration, in seconds
    double elapsed = 0.0;         // since gfx.run
    double last_frame = -1.0;     // the previous frame's timestamp
    double break_seconds = -1.0;  // what the next gap counts when it covers an interruption, else negative
    Value update;
#ifdef __EMSCRIPTEN__
    Value draw;
#else
    bool quit = false;            // the native loop only (WASM: emscripten_cancel_main_loop)
    bool window_active = true;
    bool window_minimized = false;
#endif
};
static Loop s_loop;

static void publish_draw_size();
static void bind_frame_target();
static void upload_fxaa_texel() {
    float texel[2] = {1.0f / (float)s_frame.width, 1.0f / (float)s_frame.height};
    SetShaderValue(s_fxaa.shader, s_fxaa.loc_texel, texel, SHADER_UNIFORM_VEC2);
}
static void load_fxaa_shader() {
    if (s_fxaa.ready) {
        upload_fxaa_texel();   // already loaded: only the render target's size may have changed
        return;
    }
    std::string fs = std::string(k_shader_header) + k_fxaa_fragment_src;
    s_fxaa.shader = LoadShaderFromMemory(nullptr, fs.c_str());   // nullptr = raylib's default 2D vertex shader
    s_fxaa.loc_texel = GetShaderLocation(s_fxaa.shader, "texelSize");
    s_fxaa.loc_span = GetShaderLocation(s_fxaa.shader, "spanMax");
    s_fxaa.ready = true;
    // texelSize only changes with the render target's size (load_fxaa_shader re-uploads it when the area
    // follows the host) and spanMax only on a gfx.antialias(_, size) call (which re-uploads it
    // itself, see gfx_antialias) — so both are uploaded here rather than every frame in render_frame.
    upload_fxaa_texel();
    SetShaderValue(s_fxaa.shader, s_fxaa.loc_span, &s_fxaa.span, SHADER_UNIFORM_FLOAT);
}
// Freed alongside the 3D shader (reset3d_graphics_state, called from gfx_canvas): same GL context
// lifetime, so a stale shader id would either leak (context reused on WASM) or dangle (context torn
// down on native).
static void reset_fxaa_shader() {
    if (s_fxaa.ready) {
        UnloadShader(s_fxaa.shader);
        s_fxaa.ready = false;
    }
}
// gfx.antialias([enabled[, size]]): toggles FXAA on the composite, and optionally sets how
// far (in texels) the edge search may slide — see fxaa.frag's spanMax. Pure style state, so
// unlike gfx.blendMode it needs no window and is never wrapped in with_area.
static int gfx_antialias(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    s_fxaa.enabled = flag_arg(args, argc, 0, "gfx.antialias", true);
    if (argc > 1) {
        double span = num_arg(args, argc, 1, "gfx.antialias");
        if (span < 0.0)
            throw std::runtime_error("gfx.antialias: size must not be negative");
        s_fxaa.span = (float)span;
        if (s_fxaa.ready)   // the shader is already loaded: push the new value now, not next canvas()
            SetShaderValue(s_fxaa.shader, s_fxaa.loc_span, &s_fxaa.span, SHADER_UNIFORM_FLOAT);
    }
    return ctx.ret(Value{});
}
static void flush_pending_screenshot();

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
    s_area.phys_w = (int)(w * dpr + 0.5);
    s_area.phys_h = (int)(h * dpr + 0.5);
#else
    s_area.phys_w = w;
    s_area.phys_h = h;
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
        s_area.phys_w, s_area.phys_h, w, h);
}
#endif

static void unload_frame_target() {
    if (s_frame.ready)
        UnloadRenderTexture(s_frame.rt);
    s_frame.ready = false;
}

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
    s_frame.width = s_area.phys_w;
    s_frame.height = s_area.phys_h;
    if (s_frame.width > MAX_RT) {
        s_frame.width = MAX_RT;
    }
    if (s_frame.height > MAX_RT) {
        s_frame.height = MAX_RT;
    }
    s_frame.rt = LoadRenderTexture(s_frame.width, s_frame.height);
    // Check the allocation: when the FBO or the texture could not be created — too large, not enough
    // VRAM — we stay in DIRECT rendering (render_frame falls back) rather than sample an invalid
    // texture and show a black screen.
    s_frame.ready = (s_frame.rt.id != 0 && s_frame.rt.texture.id != 0);
    if (s_frame.ready) {
        SetTextureFilter(s_frame.rt.texture, TEXTURE_FILTER_BILINEAR);   // smoothing when scaled down
        BeginTextureMode(s_frame.rt);
        ClearBackground(BLACK);
        EndTextureMode();
        load_fxaa_shader();
    }
    s_loop.draw_owed = true;   // a new target is blank
    if (gfx_ctx.target.id != 0)
        bind_frame_target();   // gfx.canvas called by draw() itself: the rest of the frame goes into the new one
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
    if (IsWindowReady())
        gfx_close_open_blocks();   // a program that failed left its own open
    gfx_ctx = DrawContext{};
    s_area.follow_host = false;
    s_loop.draws = true;
    s_loop.draw_owed = true;
    lock_orientation(false);
}

#ifdef __EMSCRIPTEN__
// The drawing area changes size: the same sizing steps as gfx.canvas, without what makes that one
// a NEW program (styles, lighting and the 3D resources are untouched). The render target is the only
// thing that must be rebuilt, and render_frame calls this BEFORE binding it.
static void resize_area(int w, int h) {
    unload_frame_target();
    set_phys_size(w, h);
    SetWindowSize(w, h);
    size_canvas_element(w, h);
    s_area.width = w;
    s_area.height = h;
    publish_draw_size();
    create_render_target();
    publish_window_size(w, h);
}

// The host's drawing area as it is NOW. The views keep window.__ollinRenderW/H up to date
// (watchRenderArea, lib/pg-run.js); the same pair is what the `window` module read at start-up.
static bool host_area(int* w, int* h) {
    static int found[2];
    bool known = EM_ASM_INT({
        var w = window.__ollinRenderW;
        var h = window.__ollinRenderH;
        if (typeof w !== 'number' || typeof h !== 'number' || w <= 0 || h <= 0)
            return 0;
        HEAP32[$0 >> 2] = Math.round(w);
        HEAP32[($0 >> 2) + 1] = Math.round(h);
        return 1;
    }, found);
    *w = found[0];
    *h = found[1];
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
    if (!s_area.follow_host || !IsWindowReady())
        return;
    int w = 0;
    int h = 0;
    if (!host_area(&w, &h) || (w == s_area.width && h == s_area.height))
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
    s_area.follow_host = flag_arg(ctx.args, ctx.argc, 0, "gfx.fitArea", true);
    if (IsWindowReady())   // before the canvas exists, gfx.canvas decides
        lock_orientation(!s_area.follow_host);
    return ctx.ret(Value{});
}

// gfx.noLoop(): draw() is no longer called on every frame, until gfx.loop() or gfx.redraw().
static int gfx_no_loop(CallCtx& ctx) {
    s_loop.draws = false;
    return ctx.ret(Value{});
}

// gfx.loop(): draw() is called on every frame again.
static int gfx_loop(CallCtx& ctx) {
    s_loop.draws = true;
    return ctx.ret(Value{});
}

// gfx.redraw(): draw() is called once, in the frame that comes next — this one when it is asked before draw()
// runs (from update() or an input callback). With the loop on, draw() is called anyway.
static int gfx_redraw(CallCtx& ctx) {
    s_loop.draw_owed = true;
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

// What this module keeps in the GL context, freed before the context goes or serves another program.
static void release_gl_resources() {
    unload_frame_target();
    reset3d_graphics_state();
    reset_fxaa_shader();
}

// A later gfx.canvas opens a window with a new context, where the ids of this one mean nothing.
static void close_window() {
    if (IsWindowReady()) {
        gfx_close_open_blocks();
        release_gl_resources();
        engine_font_reset();
    }
    CloseWindow();
}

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
    if (IsWindowReady())
        gfx_close_open_blocks();
    s_capture = Capture{};
    // The 3D lighting is reset HERE, before setup() or the top level set ambient and light — and not
    // in gfx_run, which runs AFTER and would wipe the configuration.
    reset3d_lighting_state();
    s_fxaa.enabled = true;   // gfx.antialias: a setting of THIS program, not of the host
    s_fxaa.span = 8.0f;
    s_stats.program = true;  // gfx.stats likewise; the HOST's switch (s_stats.host) is left alone
    s_loop.started = false;   // a new program, hence ONE gfx.run allowed again
#ifdef __EMSCRIPTEN__
    // REUSE the WebGL context between two playground runs instead of CloseWindow followed by
    // InitWindow. Every InitWindow (re)creates a WebGL context on the same canvas and recompiles
    // raylib's default shader; with enough churn iOS LOSES the contexts and loading that shader fails
    // from the very next run on ("detachShader must be an instance of WebGLProgram", even in 2D — it
    // is the default shader, not ours). So we keep ONE context for the whole session and merely
    // resize it.
    bool reuse = IsWindowReady();
    if (reuse)
        release_gl_resources();   // the context is reused, so the ids are valid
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
        release_gl_resources();
        engine_font_reset();   // InitWindow below makes a new context: the font atlases and their shader are gone
    }
    set_phys_size(w, h);
    SetConfigFlags(FLAG_MSAA_4X_HINT);
    InitWindow(w, h, title.c_str());
    SetTargetFPS(60);
#endif
    s_area.width = w;
    s_area.height = h;
    // Repositions the engine globals on the canvas's real size: W and H to the logical dimensions, CX
    // and CY to the centre as floats. gfx.canvas(w, h) therefore recomputes them even when w and h
    // differ from the initial window values.
    // A new canvas drops any viewport: it belongs to the program that asked for it.
    s_area.view_w = 0;
    s_area.view_h = 0;
    publish_draw_size();
    create_render_target();
    publish_window_size(w, h);
    lock_orientation(!s_area.follow_host);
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
int gfx_logical_width() {
    return s_area.width;
}

int gfx_logical_height() {
    return s_area.height;
}

// The viewport's placement in the area: the largest scale that fits, and the letterbox that centres
// it. Recomputed on demand rather than stored, so it follows a canvas that changes size.
static bool view_geometry(float* scale, float* off_x, float* off_y) {
    if (s_area.view_w <= 0 || s_area.view_h <= 0 || s_area.width <= 0 || s_area.height <= 0)
        return false;
    float sx = (float)s_area.width / (float)s_area.view_w;
    float sy = (float)s_area.height / (float)s_area.view_h;
    *scale = sx < sy ? sx : sy;
    *off_x = ((float)s_area.width - (float)s_area.view_w * *scale) / 2.0f;
    *off_y = ((float)s_area.height - (float)s_area.view_h * *scale) / 2.0f;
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
    int w = s_area.view_w > 0 ? s_area.view_w : s_area.width;
    int h = s_area.view_h > 0 ? s_area.view_h : s_area.height;
    gfx_screen_ctx().width = w;
    gfx_screen_ctx().height = h;
    VM* vm = VM::current();
    if (!vm)
        return;
    vm->set_global("W", Value((int64_t)w));
    vm->set_global("H", Value((int64_t)h));
    vm->set_global("CX", Value((double)w / 2.0));
    vm->set_global("CY", Value((double)h / 2.0));
    vm->set_global("SIZE", Value((int64_t)std::min(w, h)));
}

// gfx.viewport(w, h): draw in a fixed w×h space, whatever the area's real size — the engine
// scales it up, centres it, and letterboxes what is left. With no argument the viewport is dropped
// and the area's own coordinates come back.
// It exists because a game with a fixed field otherwise has to compute its own scale, push its own
// transform, AND invert that transform for every pointer position — the last part being work only
// the engine can do right, since it is the one holding the transform.
static int gfx_viewport(CallCtx& ctx) {
    if (ctx.argc == 0) {
        s_area.view_w = 0;
        s_area.view_h = 0;
        publish_draw_size();
        return ctx.ret(Value{});
    }
    if (ctx.argc < 2)
        throw std::runtime_error("gfx.viewport: expected a width and a height");
    int w = gfx_to_int(ctx.args[0]);
    int h = gfx_to_int(ctx.args[1]);
    if (w <= 0 || h <= 0)
        throw std::runtime_error("gfx.viewport: the width and the height must be positive");
    s_area.view_w = w;
    s_area.view_h = h;
    publish_draw_size();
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
// below is the only way out.
static int gfx_screenshot(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_string())
        throw std::runtime_error("gfx.screenshot: expected a file path");
    s_capture.path = args[0].as_string();
    s_capture.to_file = true;
    return ctx.ret(Value{});
}

void gfx_request_capture() {
    s_capture.to_host = true;
    s_capture.b64.clear();
}

std::string gfx_take_capture() {
    std::string out = s_capture.b64;   // taken away: a capture is delivered once only
    s_capture.b64.clear();
    return out;
}

// Performs the pending captures, the script's (gfx.screenshot, a file) and the host's (gfx_take_capture,
// base64): ONE read of the screen serves both, so they cannot disagree on what a capture is. Called at the
// end of the frame by render_frame, when the default framebuffer holds the composed image — what is actually
// on screen.
static void flush_pending_screenshot() {
    if (!s_capture.to_file && !s_capture.to_host)
        return;
    // The rlgl batch must be FLUSHED before any pixel read: the render texture's composition is still
    // only a pending quad, and reading the screen here gave an entirely black image (observed in the
    // browser).
    rlDrawRenderBatchActive();
    // Read at the PHYSICAL size of the canvas: LoadImageFromScreen and TakeScreenshot use raylib's render
    // size, which is the logical one, so on a dense screen (devicePixelRatio 2 or 3) they returned only the
    // bottom-left 1/4 or 1/9 of the picture.
    Image img = {rlReadScreenPixels(s_area.phys_w, s_area.phys_h), s_area.phys_w, s_area.phys_h, 1, PIXELFORMAT_UNCOMPRESSED_R8G8B8A8};
    int size = 0;
    unsigned char* png = ExportImageToMemory(img, ".png", &size);
    UnloadImage(img);
    if (png != nullptr && size > 0) {
        if (s_capture.to_host)
            s_capture.b64 = image_b64_encode(png, (size_t)size);
        if (s_capture.to_file)
            SaveFileData(s_capture.path.c_str(), png, size);
    }
    if (png != nullptr)
        MemFree(png);
    s_capture.to_host = false;
    s_capture.to_file = false;
}

// window.hidden(): the program goes out of sight and may never run again, so what it wants to keep is kept now.
static void call_hidden_if_any() {
    if (s_loop.alive)
        call_window("hidden", nullptr, 0);
}

// Declares that the loop stopped: the next frame's gap covers the interruption, not running time.
// Called by the host (the playground's pause and its capture, which resumes the loop for one frame)
// and by the engine itself when the window comes back.
void gfx_clock_break(double seconds) {
    // The buttons of a debugger take the focus and give it back: that break must not undo the debugger's own.
    s_loop.break_seconds = std::max(s_loop.break_seconds, seconds);
}

#ifndef __EMSCRIPTEN__
// Desktop: losing focus or being minimised may stop the loop, depending on the platform and the
// window manager. The transition is what matters — coming BACK is where a gap would otherwise be
// credited — so one frame is written off at that point. When the loop kept running throughout, that
// costs one frame's worth of time, which no animation can show.
static void check_window_activity() {
    bool minimized = IsWindowMinimized();
    if (minimized && !s_loop.window_minimized)
        call_hidden_if_any();
    s_loop.window_minimized = minimized;
    bool active = IsWindowFocused() && !minimized;
    if (active && !s_loop.window_active)
        gfx_clock_break();
    s_loop.window_active = active;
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
    s_stats.host = visible;
}

// gfx.stats([enabled]): shows or hides the memory and frame-rate readout. With no argument it
// shows it, as gfx.antialias turns smoothing back on. Pure state, like antialias: no window needed.
static int gfx_stats(CallCtx& ctx) {
    s_stats.program = flag_arg(ctx.args, ctx.argc, 0, "gfx.stats", true);
    return ctx.ret(Value{});
}

static void draw_fps_overlay() {
    // FPS computed from OUR delta, which is reliable, and smoothed to avoid flicker. Kept up to date
    // even while the readout is hidden, so it does not start from a stale value when it comes back.
    if (s_loop.dt > 0.0) {
        double inst = 1.0 / s_loop.dt;
        s_stats.fps = (s_stats.fps <= 0.0) ? inst : (s_stats.fps * 0.9 + inst * 0.1);
        s_stats.rate.feed(s_loop.dt);
        if (s_stats.memory.sample_due(s_loop.dt))
            s_stats.memory.sample((double)ollin_heap_bytes());
    }
    if (!s_stats.program || !s_stats.host)
        return;
    int fps = (int)(s_stats.fps + 0.5);
    // The rate is shown only when it falls more than 5 % under what the screen gives. The browser's loop waits for
    // the screen, so the screen's rate is the best the program reached; natively the loop is held at 60 and the
    // monitor may give less.
    bool slow = false;
    if (s_stats.rate.warm()) {
#ifdef __EMSCRIPTEN__
        double target = display_rate_from_best(s_stats.rate.best());
#else
        int monitor_rate = GetMonitorRefreshRate(GetCurrentMonitor());
        double target = (monitor_rate > 0 && monitor_rate < 60) ? monitor_rate : 60.0;
#endif
        slow = fps_below_target(s_stats.fps, target);
    }
    // The memory when it has grown a lot, KB below 1 MB and MB above, and the rate when it is slow; nothing otherwise.
    bool surging = s_stats.memory.surging();
    if (!slow && !surging)
        return;
    double kb = ollin_heap_bytes() / 1024.0;
    const char* memory = kb >= 1024.0 ? TextFormat("%.1f Mo", kb / 1024.0) : TextFormat("%.0f Ko", kb);
    const char* buf = !surging ? TextFormat("%d fps", fps) : slow ? TextFormat("%s  %d fps", memory, fps) : memory;
    const int size = OVERLAY_SIZE, margin = OVERLAY_MARGIN;
    int tw = MeasureText(buf, size);
    int x = s_area.width - tw - margin;
    int y = s_area.height - size - margin;
    DrawText(buf, x + 1, y + 1, size, BLACK);     // a drop shadow, for contrast
    DrawText(buf, x, y, size, {0, 228, 48, 255}); // bright green (lime)
}

static int gfx_quit(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    s_loop.alive = false;
#ifdef __EMSCRIPTEN__
    emscripten_cancel_main_loop();
#else
    s_loop.quit = true;
#endif
    return ctx.ret(Value{});
}

static int gfx_close(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    if (s_loop.alive)
        return gfx_quit(ctx);   // the frame is still being drawn: the loop closes the window once out of it
    close_window();
    return ctx.ret(Value{});
}

// Updates deltaTime and elapsedTime in the VM and calls update(dt) when it is defined.
static void call_update_if_any() {
    double dt = s_loop.dt;   // our own reliable measure, not GetFrameTime() (see above)
    s_loop.elapsed += dt;
    VM* vm = VM::current();
    vm->set_global("deltaTime", Value(dt));
    vm->set_global("elapsedTime", Value(s_loop.elapsed));
    if (s_loop.update.is_callable())
        vm->call_value(s_loop.update, Value(dt));
}

// Renders ONE frame. The context is NOT cleared by default: draw() paints into the persistent target
// s_frame.rt — it is up to draw() to call gfx.clear() for a fresh background — then s_frame.rt is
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
    tween_update_all(s_loop.dt);
    // The answers that have come in are delivered before update() too, for the same reason: it sees them
    // in the frame they arrived.
    https_poll();
    call_update_if_any();
    // Without a persistent target (render_frame's direct fallback) nothing stays on the screen between two frames: draw every time.
    bool draw_now = s_loop.draws || s_loop.draw_owed || !s_frame.ready;
    s_loop.draw_owed = false;
    if (draw_now)
        VM::current()->call_value(const_cast<Value&>(draw_fn));
    gfx_close_open_blocks();   // what draw() forgot to close would swallow or move the composition that follows
    engine_text_run_end();   // likewise for the text shader: the composition and the overlay must not read through it
}

// The interface is drawn with the engine fonts too, and leaves their shader bound like a script does.
static void draw_interface() {
    ui_draw();
    engine_text_run_end();
}

// Binds the frame's render target and installs the projection draw() works in.
static void bind_frame_target() {
    gfx_ctx.target = s_frame.rt;
    BeginTextureMode(s_frame.rt);   // binds the FBO; does NOT clear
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
    int draw_w = gfx_ctx.width;
    int draw_h = gfx_ctx.height;
    // At least 1 deep: gfx.canvas does not refuse a size of zero the way gfx.viewport
    // does, and a span of zero would divide by far - near in the ortho matrix, leaving a NaN
    // projection that draws nothing at all.
    double span = (draw_w + draw_h > 0 ? (double)(draw_w + draw_h) : 1.0);
    rlOrtho(0, draw_w, draw_h, 0, -span, span);
    rlMatrixMode(RL_MODELVIEW);
    rlLoadIdentity();
}

static void render_frame(const Value& draw_fn, bool* tex, bool* drawing) {
    *tex = false;
    *drawing = false;
    // Frame delta: the wall gap since the previous frame's entry, which includes the rAF wait, unlike
    // GetFrameTime. On the first frame dt is 0.
    double now = GetTime();
    follow_area();   // before the render target is bound: a new size replaces it
    check_window_activity();
    if (s_loop.break_seconds >= 0.0)
        s_loop.dt = s_loop.break_seconds;
    else
        s_loop.dt = s_loop.last_frame < 0.0 ? 0.0 : now - s_loop.last_frame;
    s_loop.break_seconds = -1.0;
    s_loop.last_frame = now;
    gfx_close_open_blocks();   // what setup() or a callback left open, while its own target is still the one bound
    if (s_frame.ready) {
        bind_frame_target();
        *tex = true;
        run_user_callbacks(draw_fn);
        *tex = false;
        gfx_ctx.target = {};
        EndTextureMode();

        BeginDrawing();
        *drawing = true;
        if (s_area.phys_w != GetScreenWidth() || s_area.phys_h != GetScreenHeight())
            rlViewport(0, 0, s_area.phys_w, s_area.phys_h);
        // OPAQUE composition (src=ONE, dst=ZERO): the RT's RGB is copied as is, ignoring ITS alpha
        // channel — otherwise an RT with low alpha, after a clear(...,a) fade or translucent drawing,
        // would look ghostly. It is also essential not to inherit the blend mode draw() left behind
        // (ADD, say), which would distort both the composition and the overlay.
        rlSetBlendFactors(RL_ONE, RL_ZERO, RL_FUNC_ADD);
        BeginBlendMode(BLEND_CUSTOM);
        // s_frame.rt is at the physical resolution and stored bottom-up, so the source is the RT's real
        // size with a negative height to display it upright, and the destination is in logical
        // coordinates, filling the screen through the physical viewport — a 1:1 pixel mapping with no
        // resampling, except when gfx.viewport(w, h) is active, where the bilinear filter is what
        // smooths the scale-up/down to the virtual size.
        float vscale = 1.0f, voff_x = 0.0f, voff_y = 0.0f;
        Rectangle dest{0.0f, 0.0f, (float)s_area.width, (float)s_area.height};
        if (view_geometry(&vscale, &voff_x, &voff_y)) {
            // The area is wider or taller than the viewport, so the bands must be painted: without
            // this the previous frame would stay visible either side of the field.
            ClearBackground(BLACK);
            dest = Rectangle{voff_x, voff_y, (float)s_area.view_w * vscale, (float)s_area.view_h * vscale};
        }
        // FXAA smooths the RT's hard, unsampled edges on the way out — see load_fxaa_shader, which
        // uploads texelSize and spanMax once (they change only on gfx.canvas/antialias, not
        // per frame). Guarded by s_fxaa.ready (the shader's own load) AND s_fxaa.enabled
        // (gfx.antialias).
        bool use_fxaa = s_fxaa.ready && s_fxaa.enabled;
        if (use_fxaa) {
            BeginShaderMode(s_fxaa.shader);
        }
        DrawTexturePro(s_frame.rt.texture,
                       Rectangle{0.0f, 0.0f, (float)s_frame.width, -(float)s_frame.height},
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
        if (s_area.phys_w != GetScreenWidth() || s_area.phys_h != GetScreenHeight())
            rlViewport(0, 0, s_area.phys_w, s_area.phys_h);
        run_user_callbacks(draw_fn);
        draw_interface();                // no composition here, so the interface follows the scene
        flush_pending_screenshot();      // captures the screen, before the FPS overlay
        draw_fps_overlay();
        *drawing = false;
        EndDrawing();
    }
}

#ifdef __EMSCRIPTEN__
static void stop_on_error(const std::exception& e) {
    s_loop.alive = false;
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
    if (gfx_screen_ctx().target.id == 0)
        return;
    rlDrawRenderBatchActive();
    const unsigned int drawing = rlGetActiveFramebuffer();
    rlEnableFramebuffer(s_frame.rt.id);
    unsigned char* pixels = rlReadScreenPixels(s_frame.width, s_frame.height);
    rlEnableFramebuffer(drawing);
    float scale = 1.0f, off_x = 0.0f, off_y = 0.0f;
    const bool viewport = view_geometry(&scale, &off_x, &off_y);
    EM_ASM({ window.__ollinDebug.picture(HEAPU8.slice($0, $0 + $1 * $2 * 4), $1, $2, $3, $4); }, pixels, s_frame.width,
           s_frame.height, viewport ? s_area.view_w * scale : s_area.width, viewport ? s_area.view_h * scale : s_area.height);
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
        render_frame(s_loop.draw, &tex, &drawing);
    } catch (const std::exception& e) {
        engine_text_run_end();     // and the text shader a failed frame left bound
        gfx_close_open_blocks();
        gfx_ctx.target = {};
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
        s_loop.alive = false;
}
#endif

static int gfx_run(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.run: expected callback function");
    if (s_loop.started)   // already started for this program, so the second call is ignored (see s_loop.started)
        return ctx.ret(Value{});
    s_loop.started = true;
    s_loop.alive = true;
    Value fn = args[0];
    s_loop.elapsed = 0.0;
    s_loop.last_frame = -1.0;   // first frame: dt = 0, so there is no initial jump
    s_stats.fps = 0.0;
    s_stats.rate.reset();
    s_stats.memory.reset();
    keyboard_reset();            // a fresh keyboard state: the static s_down survives between WASM runs
    s_loop.update = VM::current()->get_global("update");
#ifdef __EMSCRIPTEN__
    s_loop.draw = fn;
    emscripten_set_main_loop(emscripten_frame, 0, 0);
#else
    s_loop.quit = false;
    while (!WindowShouldClose() && !s_loop.quit) {
        bool tex = false, drawing = false;
        render_frame(fn, &tex, &drawing);
    }
    call_hidden_if_any();        // the window was closed; nothing after gfx.quit
    s_loop.alive = false;
    close_window();
#endif
    return ctx.ret(Value{});
}

Value make_graphics_module() {
    Value m = Value::make_map();
    m.map_set(Value(std::string("canvas")), Value::make_builtin(gfx_canvas));
    m.map_set(Value(std::string("isOpen")), Value::make_builtin(gfx_is_open));
    m.map_set(Value(std::string("beginDraw")), Value::make_builtin(with_area<gfx_begin_draw>));
    m.map_set(Value(std::string("endDraw")), Value::make_builtin(with_area<gfx_end_draw>));
    m.map_set(Value(std::string("antialias")), Value::make_builtin(gfx_antialias));
    m.map_set(Value(std::string("stats")), Value::make_builtin(gfx_stats));
    m.map_set(Value(std::string("fitArea")), Value::make_builtin(gfx_fit_area));
    m.map_set(Value(std::string("noLoop")), Value::make_builtin(gfx_no_loop));
    m.map_set(Value(std::string("loop")), Value::make_builtin(gfx_loop));
    m.map_set(Value(std::string("redraw")), Value::make_builtin(gfx_redraw));
    m.map_set(Value(std::string("fps")), Value::make_builtin(gfx_fps));
    m.map_set(Value(std::string("screenshot")), Value::make_builtin(gfx_screenshot));
    m.map_set(Value(std::string("viewport")), Value::make_builtin(gfx_viewport));
    m.map_set(Value(std::string("close")), Value::make_builtin(with_area<gfx_close>));
    m.map_set(Value(std::string("quit")), Value::make_builtin(gfx_quit));
    m.map_set(Value(std::string("run")), Value::make_builtin(with_area<gfx_run>));
    register_style(m);
    register_shapes(m);
    register3d_graphics(m);   // 3D: the camera, begin3d/end3d, the primitives, the lighting and the texture
    // The colour constants are NOT here: use the `palette` module.
    return m;
}
