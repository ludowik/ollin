#pragma once
// What the graphics files share: the state of the drawing, by theme. A setting belongs to ONE structure, so that
// saving it, giving it back and resetting it are copies of the whole, which cannot forget one.
#include "platform/draw.h"
#include "platform/solids.h"
#include "platform/text.h"
#include <vector>

enum RectMode { RECT_CORNER = 0, RECT_CENTER = 1 };
// Circles and ellipses have always been centred, so the default stays the centre, unlike a rectangle.
enum EllipseMode { ELLIPSE_CORNER = 0, ELLIPSE_CENTER = 1 };
enum SpriteMode { SPRITE_CORNER = 0, SPRITE_CENTER = 1 };
// The anchors of a text, one for each axis: x is the left edge, the middle or the right edge; y is the top of the
// line, its middle, its bottom, or the BASELINE, the line the letters sit on, which is what one aligns text to when
// mixing sizes.
enum TextAlign { TEXT_LEFT = 0, TEXT_CENTER = 1, TEXT_RIGHT = 2 };
enum TextVAlign { TEXT_TOP = 0, TEXT_BOTTOM = 1, TEXT_BASELINE = 2, TEXT_MIDDLE = 3 };

// How things are drawn. Everything here is saved by gfx.push and gfx.pushStyle, and back to these values on every
// frame.
struct Style {
    float stroke_size = 2.0f;
    bool has_stroke = true;
    Rgba stroke = k_white;
    bool has_fill = false;
    Rgba fill = k_white;
    float font_size = 18.0f;   // the most common size, so it need not be written out
    int font = font_default();
    int text_align = TEXT_LEFT;
    int text_valign = TEXT_TOP;
    int rect_mode = RECT_CORNER;
    int ellipse_mode = ELLIPSE_CENTER;
    int sprite_mode = SPRITE_CORNER;
    int segments = 64;
    Blend blend = Blend::ALPHA;
    Rgba tint = k_white;       // of the images: white changes nothing
    int tex3d = 0;             // the image on the 3D shapes, by its id, 0 for none
};

// Where the scene is looked at from.
struct Viewpoint {
    Vec3 position;
    Vec3 target;
    Vec3 up;
    float fovy = 0.0f;    // in degrees, or the height seen when `ortho`
    bool ortho = false;   // no perspective
};

// The 3D block of a surface. What begin3d froze is read after end3d too: gfx.inFrustum answers between two blocks,
// where the projection in force is the 2D one, by the last camera used, whatever the surface.
struct View3D {
    bool open = false;
    Vec3 eye;
    Mat4 view;   // the view alone, before any transform of the script
    Mat4 projection;
    Mat4 seen;   // view · projection
    float time = 0.0f;   // when it was opened: one for the whole block, whatever it takes to draw
    // The six planes (unit normal x, y, z and offset) of view · projection, worked out on the first inFrustum of a
    // block instead of at every call: a script culls dozens of blocks a frame.
    float frustum[6][4];
    bool frustum_ready = false;
};

// The solids sharing a mesh and a texture, drawn in one call.
struct Bucket3D {
    GpuMesh mesh;            // a solid, or one of a model's meshes
    SolidTexture texture;
    Copies copies;
    bool throws = false;     // a shadow: one of the copies at least is opaque
};

// The chunk being recorded, between beginChunk and endChunk.
struct Recording {
    bool open = false;
    std::vector<Bucket3D> opaque;
    std::vector<Bucket3D> alpha;   // the see-through ones (alpha < 1, water for one), drawn after all the others
};

// A block with a transform of its own: it starts from none, and its end gives back the one around it.
enum class Block { SCENE, CHUNK };   // begin3d and beginChunk
struct Level {
    Block block;
    Mat4 around;          // the transform it covers
    size_t outer_pushes;  // the pushes open around it: a pop inside does not reach them
};

// A surface being drawn into, and all that drawing there depends on.
struct DrawContext {
    Style style;
    std::vector<Style> pushed;       // by gfx.push and gfx.pushStyle, the last one at the end
    GpuSurface target;               // id 0 for the screen itself
    int width = 0;                   // of the space the coordinates are given in, which is the viewport's when there is one
    int height = 0;
    Mat4 transform;
    std::vector<Mat4> pushed_transforms;
    std::vector<Level> levels;       // the blocks open, the innermost one at the end
    View3D view3d;
    Recording chunk;
};

// The current one (graphics_context.cpp has the others). A variable and not an accessor: every shape reads it.
inline DrawContext gfx_ctx;
