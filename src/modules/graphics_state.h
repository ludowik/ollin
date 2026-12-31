#pragma once
// What the graphics files share: the state of the drawing, by theme. A setting belongs to ONE structure, so that
// saving it,
// giving it back and resetting it are copies of the whole, which cannot forget one.
#include "engine_font.h"
#include <raylib.h>
#include <vector>

enum RectMode { RECT_CORNER = 0, RECT_CENTER = 1 };
// Circles and ellipses have always been centred, so the default stays the centre, unlike a rectangle.
enum EllipseMode { ELLIPSE_CORNER = 0, ELLIPSE_CENTER = 1 };
enum SpriteMode { SPRITE_CORNER = 0, SPRITE_CENTER = 1 };
// The anchors of a text, one for each axis: x is the left edge, the middle or the right edge; y is the top of the
// line, its
// middle, its bottom, or the BASELINE, the line the letters sit on, which is what one aligns text to when mixing sizes.
enum TextAlign { TEXT_LEFT = 0, TEXT_CENTER = 1, TEXT_RIGHT = 2 };
enum TextVAlign { TEXT_TOP = 0, TEXT_BOTTOM = 1, TEXT_BASELINE = 2, TEXT_MIDDLE = 3 };

// How things are drawn. Everything here is saved by gfx.push and gfx.pushStyle, and back to these values on every
// frame.
struct Style {
    float stroke_size = 2.0f;
    bool has_stroke = true;
    Color stroke = WHITE;
    bool has_fill = false;
    Color fill = WHITE;
    float font_size = 18.0f;   // the most common size, so it need not be written out
    int font = engine_font_default();
    int text_align = TEXT_LEFT;
    int text_valign = TEXT_TOP;
    int rect_mode = RECT_CORNER;
    int ellipse_mode = ELLIPSE_CENTER;
    int sprite_mode = SPRITE_CORNER;
    int segments = 64;
    int blend_mode = BLEND_ALPHA;
    Color tint = WHITE;        // of the images: white changes nothing
    unsigned int tex3d = 0;    // the GL texture of the 3D shapes, 0 for none
};

inline constexpr Matrix k_identity{1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1};

// The 3D block of a surface. What begin3d froze is read after end3d too: gfx.inFrustum answers between two blocks,
// where the
// projection in force is the 2D one.
struct View3D {
    bool open = false;
    bool recording = false;           // a chunk, between beginChunk and endChunk
    Camera3D camera{};
    Matrix view = k_identity;   // the view alone, before any transform of the script
    Matrix projection = k_identity;
    // The six planes (unit normal x, y, z and offset) of view · projection, worked out on the first inFrustum of a
    // block
    // instead of at every call: a script culls dozens of blocks a frame.
    float frustum[6][4];
    bool frustum_ready = false;
};

// A surface being drawn into, and all that drawing there depends on. The matrices in force are rlgl's own; theirs are
// kept
// here only while another context is over this one.
struct DrawContext {
    Style style;
    std::vector<Style> pushed;       // by gfx.push and gfx.pushStyle, the last one at the end
    RenderTexture2D target{};        // id 0 for the screen itself
    int width = 0;                   // of the space the coordinates are given in, which is the viewport's when there is one
    int height = 0;
    int pushes = 0;                  // matrices pushed by the script and not popped, at this level
    std::vector<int> outer_pushes;   // and at the levels around it (gfx_open_level)
    View3D view3d;
    Matrix projection{};
    Matrix modelview{};
};

// The current one (graphics_context.cpp has the others). A variable and not an accessor: every shape reads it.
inline DrawContext gfx_ctx;
