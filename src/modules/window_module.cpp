#include "module_utils.h"
#include "value.h"

#ifdef __EMSCRIPTEN__
#include <emscripten/em_asm.h>
#include <emscripten/val.h>

static int s_safe[4];

int window_safe_top() {
    return s_safe[0];
}

// The parts of the area that the device may cut off (a notch, rounded corners, the home bar) or the page covers, as the host measured them
// (window.__ollinSafe, docs/lib/pg-run.js): a program keeps what it needs to touch out of them. Zero when the host says nothing.
void window_set_safe(Value& win) {
    EM_ASM({
        var s = window.__ollinSafe || {};
        HEAP32[$0 >> 2] = Math.round(s.top || 0);
        HEAP32[($0 >> 2) + 1] = Math.round(s.right || 0);
        HEAP32[($0 >> 2) + 2] = Math.round(s.bottom || 0);
        HEAP32[($0 >> 2) + 3] = Math.round(s.left || 0);
    }, s_safe);
    win.map_set(Value(std::string("safeTop")), Value((int64_t)s_safe[0]));
    win.map_set(Value(std::string("safeRight")), Value((int64_t)s_safe[1]));
    win.map_set(Value(std::string("safeBottom")), Value((int64_t)s_safe[2]));
    win.map_set(Value(std::string("safeLeft")), Value((int64_t)s_safe[3]));
}

Value make_window_module() {
    // Available drawing area: the playground's #output-pane container when it
    // exists, otherwise the viewport (the standalone run.html, an external page).
    // Without a fallback, getElementById returns null and null.clientWidth throws.
    auto win = emscripten::val::global("window");
    int w = 0, h = 0;
    // 1) Size PROVIDED by the host. In the playground it is the render area measured in JS after
    // layout, which is reliable — unlike reading the DOM at init, where a layout race is possible.
    auto ow = win["__ollinRenderW"];
    auto oh = win["__ollinRenderH"];
    if (ow.isNumber() && oh.isNumber()) {
        w = ow.as<int>();
        h = oh.as<int>();
    }
    // 2) Otherwise #output-pane is read directly (run.html, an external page).
    if (w <= 0 || h <= 0) {
        auto document = emscripten::val::global("document");
        auto pane = document.call<emscripten::val>("getElementById", std::string("output-pane"));
        if (!pane.isNull() && !pane.isUndefined()) {
            w = pane["clientWidth"].as<int>();
            h = pane["clientHeight"].as<int>();
        }
    }
    // 3) Last resort, the viewport, so W and H always hold a REAL size and never 0.
    // (otherwise the canvas would be empty, with no GL context, and crash).
    if (w <= 0 || h <= 0) {
        w = win["innerWidth"].as<int>();
        h = win["innerHeight"].as<int>();
    }
    Value m = Value::make_map();
    m.map_set(Value(std::string("width")), Value((int64_t)w));
    m.map_set(Value(std::string("height")), Value((int64_t)h));
    window_set_safe(m);
    return m;
}

#elif defined(OLLIN_HAS_RAYLIB)

void window_set_safe(Value&) {
}

int window_safe_top() {
    return 0;
}

Value make_window_module() {
    return MapBuilder()
        .int_num("width", 800)
        .int_num("height", 600)
        .int_num("safeTop", 0)
        .int_num("safeRight", 0)
        .int_num("safeBottom", 0)
        .int_num("safeLeft", 0)
        .done();
}

#else

Value make_window_module() {
    return Value();
}

#endif
