#include "compiler.h"
#include "lexer.h"
#include "modules/engine_font.h"
#include "modules/data_module.h"
#include "modules/file_module.h"
#include "modules/graphics_internal.h"
#include "modules/image_module.h"
#include "modules/modules.h"
#include "parser.h"
#include "paths.h"
#include "source_registry.h"
#include "vm.h"
#ifdef OLLIN_DEBUGGER
#include "debugger.h"
#include <raylib.h>
#endif
#include <emscripten.h>
#include <emscripten/bind.h>
#include <iostream>
#include <memory>
#include <sstream>
#include <unordered_set>
#include <vector>

// VM persists across ollin_run() calls so graphics frame callbacks remain valid.
static std::unique_ptr<VM> s_vm;

#ifdef OLLIN_DEBUGGER
// The page's side of the debugger, window.__ollinDebug (docs/lib/pg-debug.js): both return a promise of the next command,
// and Asyncify suspends the C++ until it comes. The page calls nothing else in the engine meanwhile.
EM_JS_DEPS(ollin_debugger, "$stringToNewUTF8,$UTF8ToString");
EM_ASYNC_JS(char*, debug_wait_js, (const char* message), {
    return stringToNewUTF8(await window.__ollinDebug.wait(UTF8ToString(message)));
});
EM_ASYNC_JS(char*, debug_breathe_js, (), {
    return stringToNewUTF8(await window.__ollinDebug.breathe());
});

static std::string taken(char* text) {
    std::string command = text;
    free(text);
    return command;
}

static void debugger_attach(Compiler& compiler, const Chunk& chunk) {
    Debugger& d = debugger();
    d.wait = [](const std::string& message) {
        std::string command = taken(debug_wait_js(message.c_str()));
        gfx_clock_break(1.0 / 60);
        return command;
    };
    d.stopped = gfx_show_unfinished_frame;
    d.breathe = [] { return taken(debug_breathe_js()); };
    SetTraceLogLevel(LOG_WARNING); // the output is shown here, and raylib's start says forty lines
    d.load(compiler.take_debug_info(), chunk, 0);
}

static void debug_command_js(const std::string& text) {
    debugger().command(text);
}
#endif

static std::string ollin_run(const std::string& source, const std::string& filename) {
    modules_reset();   // each module forgets what it kept for the previous program (k_modules, modules.cpp)
    engine_font_reset();   // the atlases belonged to the previous GL context
    // Stop any running graphics loop before destroying the old VM.
    emscripten_cancel_main_loop();
    s_vm = std::make_unique<VM>();

    const std::string fname = filename.empty() ? "<playground>" : filename;
    // An import resolves relative to the DIRECTORY of the importing file, and the entry file is no
    // exception: hard-coding an empty base directory meant an entry kept in a sub-directory looked
    // for its siblings at the root instead — it ran natively and not on the web. path_dir is the
    // single place that rule lives now.
    const std::string base_dir = path_dir(fname);
    program_dir_set(base_dir);   // the resources a script names are looked for beside it
    std::ostringstream out;
    std::streambuf* saved = std::cout.rdbuf();
#ifndef OLLIN_DEBUGGER // which shows each line as it is printed: the program may stop before the end
    std::cout.rdbuf(out.rdbuf());
#endif
    try {
        auto imported = std::make_shared<std::unordered_set<std::string>>();
        auto source_files = std::make_shared<std::vector<std::string>>();
        source_files->push_back(fname);
        Compiler compiler;
        Chunk chunk = compiler.compile(
            Parser(Lexer(source, fname, 0).tokenize(), base_dir, imported, nullptr, source_files).parse());
#ifdef OLLIN_DEBUGGER
        debugger_attach(compiler, chunk);
#endif
        s_vm->execute(std::move(chunk));
        s_vm->run_entry_hooks(); // setup(), then draw() through gfx.run: shared logic, with the is_map guard
    } catch (const std::exception& e) {
        std::cout.rdbuf(saved);
        return std::string("error: ") + e.what();
    }
    std::cout.rdbuf(saved);
    return out.str();
}

// Preload an image from JS so image.load(name) works on WASM.
// ext: extension without dot, e.g. "png", "jpg"
static void preload_image_js(const std::string& name, const std::string& b64, const std::string& ext) {
    image_preload_b64(name, b64, ext);
}

// Preload a 3D model from JS so gfx.model(name) works on WASM.
// ext: extension without dot, e.g. "obj", "glb".
static void preload_model_js(const std::string& name, const std::string& b64, const std::string& ext) {
    model_preload_bytes(name, image_b64_decode(b64), std::string(".") + ext);
}

// Preload the bytes of a data file from JS so file.read(name) works on WASM (a ROM, any binary).
static void preload_file_js(const std::string& name, const std::string& b64) {
    file_preload(name, image_b64_decode(b64));
}

// The host empties what it preloaded, before each run: the pictures, the models and the data files of the previous program.
static void reset_resources_js() {
    image_preload_reset();
    model_preload_reset();
    file_preload_reset();
}

// Preload a .ol source file from JS so `import "path"` resolves against it
// (used to run multi-file projects in the playground). Key = project-relative
// path, e.g. "utils.ol" or "lib/helper.ol".
static void preload_source_js(const std::string& path, const std::string& content) {
    source_preload(path, content);
}

// Screenshot requested by the HOST (the fullscreen button). It takes two steps because a
// capture is only possible at the end of a frame: request_capture records the request, and
// take_capture returns the PNG as base64 once a frame has produced it (empty string until
// then).
static void request_capture_js() {
    gfx_request_capture();
}

static std::string take_capture_js() {
    return gfx_take_capture();
}

// The host declares that it stopped the loop (the Pause button, and the capture, which resumes it
// for a single frame): the interval spent stopped must not be credited to the program.
static void clock_break_js() {
    gfx_clock_break();
}

// The host says that the program goes out of sight: the page is hidden or closed, or (`last`) its view is left for good.
static void program_hidden_js(bool last) {
    gfx_program_hidden(last);
}

// The host hides or shows the memory and frame-rate readout (the icon generator hides it before it
// takes a picture). Independent of the program's own gfx.stats.
static void set_stats_visible_js(bool visible) {
    gfx_set_stats_visible(visible);
}

EMSCRIPTEN_BINDINGS(ollin) {
    emscripten::function("execute", &ollin_run);  // execute(source, filename)
    emscripten::function("preloadImage", &preload_image_js);
    emscripten::function("preloadModel", &preload_model_js);
    emscripten::function("preloadFile", &preload_file_js);
    emscripten::function("resetResources", &reset_resources_js);
    emscripten::function("preloadSource", &preload_source_js);
    emscripten::function("resetSources", &source_reset);
    emscripten::function("dataReset", &data_reset);
    emscripten::function("dataPut", &data_put);
    emscripten::function("requestCapture", &request_capture_js);
    emscripten::function("takeCapture", &take_capture_js);
    emscripten::function("programHidden", &program_hidden_js);
    emscripten::function("clockBreak", &clock_break_js);
#ifdef OLLIN_DEBUGGER
    emscripten::function("debugCommand", &debug_command_js);
#endif
    emscripten::function("setStatsVisible", &set_stats_visible_js);
}
