#pragma once
// What the graphics files share: the state of the drawing, by theme. A setting belongs to ONE structure, so that saving it,
// giving it back and resetting it are copies of the whole, which cannot forget one.
#include "engine_font.h"
#include <raylib.h>
#include <vector>

enum RectMode { RECT_CORNER = 0, RECT_CENTER = 1 };
// Circles and ellipses have always been centred, so the default stays the centre, unlike a rectangle.
enum EllipseMode { ELLIPSE_CORNER = 0, ELLIPSE_CENTER = 1 };
enum SpriteMode { SPRITE_CORNER = 0, SPRITE_CENTER = 1 };
// The anchors of a text, one for each axis: x is the left edge, the middle or the right edge; y is the top of the line, its
// middle, its bottom, or the BASELINE, the line the letters sit on, which is what one aligns text to when mixing sizes.
enum TextAlign { TEXT_LEFT = 0, TEXT_CENTER = 1, TEXT_RIGHT = 2 };
enum TextVAlign { TEXT_TOP = 0, TEXT_BOTTOM = 1, TEXT_BASELINE = 2, TEXT_MIDDLE = 3 };

// How things are drawn. Everything here is saved by gfx.push and gfx.pushStyle, and back to these values on every frame.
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

// What is being drawn into, and how. A variable and not an accessor: every shape reads it.
struct DrawContext {
    Style style;
    std::vector<Style> pushed;   // by gfx.push and gfx.pushStyle, the last one at the end
};
inline DrawContext gfx_ctx;
