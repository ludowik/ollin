#include "platform/window.h"
#include <raylib.h>
#include <rlgl.h>
#ifdef __EMSCRIPTEN__
#include <emscripten.h>
#endif

static PixelSize s_pixels{};

#ifdef __EMSCRIPTEN__
static void size_pixels(int w, int h) {
    double dpr = EM_ASM_DOUBLE({ return window.devicePixelRatio || 1.0; });
    s_pixels = {(int)(w * dpr + 0.5), (int)(h * dpr + 0.5)};
}

// Override the canvas bitmap to the physical resolution and its CSS display to the logical size;
// rlViewport in window_begin_frame renders to the full physical bitmap.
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
        s_pixels.width, s_pixels.height, w, h);
}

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

// REUSE the WebGL context between two playground runs instead of CloseWindow followed by
// InitWindow. Every InitWindow (re)creates a WebGL context on the same canvas and recompiles
// raylib's default shader; with enough churn iOS LOSES the contexts and loading that shader fails
// from the very next run on ("detachShader must be an instance of WebGLProgram", even in 2D — it
// is the default shader, not ours). So we keep ONE context for the whole session and merely
// resize it.
void window_open(int width, int height, const std::string& title) {
    size_pixels(width, height);
    if (IsWindowReady()) {
        SetWindowSize(width, height);
        SetWindowTitle(title.c_str());
    } else {
        SetTraceLogLevel(LOG_WARNING);   // raylib's start says forty lines
        SetConfigFlags(FLAG_MSAA_4X_HINT);
        InitWindow(width, height, title.c_str());
        SetTargetFPS(0);
        give_page_its_keys();
    }
    size_canvas_element(width, height);
}

void window_resize(int width, int height) {
    size_pixels(width, height);
    SetWindowSize(width, height);
    size_canvas_element(width, height);
}

bool window_run(void (*frame)()) {
    emscripten_set_main_loop(frame, 0, 0);
    return false;
}

void window_stop() {
    emscripten_cancel_main_loop();
}

bool window_closing() {
    return !IsWindowReady();   // raylib's own answer sleeps, which a page cannot do: the engine would abort
}

// The browser stops calling requestAnimationFrame for a hidden tab and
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

bool window_came_back() {
    install_clock_watch();
    return EM_ASM_INT({
        var b = window.__ollinClockBreak;
        window.__ollinClockBreak = 0;
        return b ? 1 : 0;
    }) != 0;
}

bool window_is_minimized() {
    return false;
}

int window_frame_rate() {
    return 0;
}
#else
static bool s_stop = false;
static constexpr int k_frame_rate = 60;

void window_open(int width, int height, const std::string& title) {
    SetTraceLogLevel(LOG_WARNING);   // raylib's start says forty lines
    SetConfigFlags(FLAG_MSAA_4X_HINT);
    InitWindow(width, height, title.c_str());
    SetTargetFPS(k_frame_rate);
    s_pixels = {width, height};
}

void window_resize(int width, int height) {
    SetWindowSize(width, height);
    s_pixels = {width, height};
}

bool window_run(void (*frame)()) {
    s_stop = false;
    while (!WindowShouldClose() && !s_stop)
        frame();
    return true;
}

void window_stop() {
    s_stop = true;
}

bool window_closing() {
    return WindowShouldClose();
}

// Losing focus or being minimised may stop the loop, depending on the platform and the window manager.
bool window_came_back() {
    static bool was_active = true;
    const bool active = IsWindowFocused() && !IsWindowMinimized();
    const bool back = active && !was_active;
    was_active = active;
    return back;
}

bool window_is_minimized() {
    return IsWindowMinimized();
}

int window_frame_rate() {
    const int screen = GetMonitorRefreshRate(GetCurrentMonitor());
    return screen > 0 && screen < k_frame_rate ? screen : k_frame_rate;
}
#endif

bool window_is_open() {
    return IsWindowReady();
}

void window_close() {
    CloseWindow();
}

PixelSize window_pixels() {
    return s_pixels;
}

void window_begin_frame() {
    BeginDrawing();
    if (s_pixels.width != GetScreenWidth() || s_pixels.height != GetScreenHeight())
        rlViewport(0, 0, s_pixels.width, s_pixels.height);
}

void window_end_frame() {
    EndDrawing();
}

double window_time() {
    return GetTime();
}
