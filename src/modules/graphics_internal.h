#pragma once
// Internal boundary of the graphics module:
//   graphics_module.cpp   the drawing area, the frame loop, the captures, the registry
//   graphics_context.cpp  the surfaces drawn into and their matrices
//   graphics_style.cpp    the style, the text, the transforms
//   graphics_shapes.cpp   the 2D shapes
//   graphics3d.cpp        the 3D, with the files around it (graphics3d_internal.h)
// What they share is the state of the drawing (graphics_state.h) and the functions below; the rest is private to each.
#include "engine_font.h"
#include "graphics_state.h"
#include "value.h"
#include <raylib.h>
#include <string>

inline int gfx_to_int(const Value& v) {
    if (v.is_integer())
        return (int)v.as_int();
    if (v.is_float())
        return (int)v.as_float();
    return 0;
}
// As permissive as gfx_to_int — 0 when the value is not a number — but without truncating, for
// computing before rounding, such as an offset of half a size.
inline double gfx_to_num(const Value& v) {
    if (v.is_integer())
        return (double)v.as_int();
    if (v.is_float())
        return v.as_float();
    return 0.0;
}
// A Value (a Color instance or class) to a raylib Color; throws when it is neither.
Color gfx_to_color(const Value& v);

// Screenshot requested by the HOST (the playground's fullscreen mode).
// Deferred to the end of the frame like gfx.screenshot: that is the only moment when the
// default framebuffer holds the composed screen. gfx_take_capture returns the PNG as base64 and
// clears it; an empty string means it is not ready yet.
void gfx_request_capture();
std::string gfx_take_capture();

// The debug engine: shows what a frame has drawn so far. Out of a frame, nothing.
void gfx_show_unfinished_frame();

// Declares that the render loop stopped, so the next frame's wall gap is an interruption and counts
// as zero elapsed time. The host calls it around the playground's pause; the engine calls it itself
// when the window comes back. `seconds` is what it counts instead of zero: for a debugger, which may stop in every
// frame, and under which a program would otherwise not move.
void gfx_clock_break(double seconds = 0.0);
// The host says that the program goes out of sight (window.hidden); `last` when it is not coming back.
void gfx_program_hidden(bool last);

// The HOST's switch for the memory and frame-rate readout (gfx.stats is the program's own). It is
// not reset when a program starts: the readout is drawn only while both are on.
void gfx_set_stats_visible(bool visible);

// A new program starts: its gfx.fitArea setting goes back to off and the orientation lock the previous
// program asked for is released.
void gfx_program_reset();

// Drawing area in LOGICAL units, as set by gfx.canvas.
// A frame's projection is in logical units, so a module drawing inside it (ui_module) must refer to
// these rather than to GetScreenWidth(), which is in physical pixels.
int gfx_logical_width();
int gfx_logical_height();
// A VIEWPORT (gfx.viewport(w, h)): the script draws in a fixed w×h space, scaled and centred
// in the drawing area. Input must arrive in that same space, so the pointer and the contacts are
// mapped through here — the engine holds the transform, and no script should be asked to invert it.
// With no viewport the coordinates pass through unchanged and false is returned, which lets a
// caller keep whatever type it had — a mapped position is fractional, an unmapped one need not be.
bool gfx_view_map(float* x, float* y);

// A drawing call needs a drawing AREA. With no window there is no GL context, and raylib's draw
// and state calls dereference it: `gfx.line(0, 0, 10, 10)` as a whole program used to take the
// engine down with a SEGMENTATION FAULT — one line, no message, no line number, and the same for
// image.endDraw and the matrix stack. The guard is applied by WRAPPING the entry in the module's
// registration table (with_area<F>), which is the one place a primitive is named: a new one is
// therefore protected unless somebody deliberately exempts it. The exemptions are the calls that
// must work before a window exists — gfx.canvas, which opens it, and the pure style state.
// image_module.cpp uses this too.
void gfx_need_area();


// For the functions that can follow a text without closing its run: the text itself, the shapes
// (raylib draws them through a white texel, which the distance-field shader leaves as it is) and the
// save/restore of the stack. A function belongs here only if it never draws a texture that has soft
// alpha AND never changes what the pending vertices will be drawn with (the matrix has with_matrix). The
// default, with_area, is the safe side: the cost of a forgotten one is speed.
template <int (*F)(CallCtx&)> int with_area_text_safe(CallCtx& ctx) {
    gfx_need_area();
    return F(ctx);
}

// The default: needs an area like the above, and first closes the text run (the engine fonts leave their
// shader bound between texts, see engine_text_run_end) so that nothing drawn here goes through it.
template <int (*F)(CallCtx&)> int with_area(CallCtx& ctx) {
    engine_text_run_end();
    return with_area_text_safe<F>(ctx);
}

// For the functions that change the current matrix. Inside a push rlgl transforms each vertex as it comes; outside,
// they edit the modelview, which it applies to the whole batch when it is FLUSHED: what was drawn before would move
// with what follows. gfx_matrix_changed draws the pending vertices with the matrix they were given under.
Matrix gfx_matrix_in_force();
void gfx_matrix_changed(const Matrix& before);
template <int (*F)(CallCtx&)> int with_matrix(CallCtx& ctx) {
    gfx_need_area();
    Matrix before = gfx_matrix_in_force();
    int results = F(ctx);
    gfx_matrix_changed(before);
    return results;
}

// Drawing into an image (image.beginDraw): a context over the one in force, starting from its style and from no
// transform. Its end gives back the one below exactly as it was; an end too many changes nothing.
void gfx_begin_target(const RenderTexture2D& target);
void gfx_end_target();
bool gfx_is_drawn_into(const RenderTexture2D& target);
DrawContext& gfx_screen_ctx();   // the first one, whatever is drawn into

// The script's pushes, counted: a pop too many changes nothing, and a push too many is refused.
void gfx_matrix_push(const char* fn);
void gfx_matrix_pop();
// A block with a matrix of its own (begin3d, beginChunk): closing it undoes the pushes left open inside, and a pop
// inside does not reach the ones around. gfx_need_level throws when there is no room for one, before anything is
// changed.
void gfx_need_level(const char* fn);
void gfx_open_level(Block block);
void gfx_close_level();
bool gfx_innermost(Block block);
// Ends what is still open inside `block`, which is open itself.
void gfx_close_inside(Block block);
// Points rlgl's current matrix back at the transform when a push is open: rlMatrixMode, which raylib's Begin/End calls
// go through, leaves it on the modelview, and a pop would then restore the wrong one.
void gfx_resume_transform();

// Ends every image, 3D block and push left open.
void gfx_close_open_blocks();

// Inside a begin3d/end3d block? Defined on the 3D side, read by the 2D side's gfx.scale,
// which must not touch the depth of a 2D drawing (see gfx_scale).
bool gfx_in_3d();

void reset_styles();           // the start of a frame: the default style, no transform, nothing left open
void gfx_apply_blend_mode();   // the script's, after a drawing that needed another
void draw_round_rect_stroke(Rectangle rec, float r, float thick, Color color, int segs);

// The 3D, for the 2D side and the frame.
void flush3d_buckets();         // draws the solids collected so far
void end3d_internal();          // flushes the buckets, then EndMode3D (a no-op outside a 3D block)
void close_recording();         // drops the chunk being recorded (a no-op when there is none)
void reset3d_lighting_state();   // resets the 3D lighting to its default state
void reset3d_graphics_state();   // frees the 3D GL resources, before the context is destroyed
void reset3d_frame_state();      // resets the tile of the 3D shapes; called every frame by reset_styles

// Each adds its builtins to the graphics module.
void register_style(Value& m);
void register_shapes(Value& m);
void register3d_graphics(Value& m);

// External models: the bytes are preloaded, the GPU load deferred.
#include <vector>
void model_preload_bytes(const std::string& name, std::vector<unsigned char> bytes, const std::string& ext);
// Forgets the preloaded bytes, as the host empties them before each run (the models already on the GPU go at
// gfx.canvas).
void model_preload_reset();
