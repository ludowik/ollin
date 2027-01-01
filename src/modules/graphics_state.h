#pragma once
// What the graphics files share: the state of the drawing, by theme. A setting belongs to ONE structure, so that
// saving it, giving it back and resetting it are copies of the whole, which cannot forget one.
#include "engine_font.h"
#include "platform/geometry.h"
#include <raylib.h>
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
    Viewpoint camera;
    Mat4 view;   // the view alone, before any transform of the script
    Mat4 projection;
    // The six planes (unit normal x, y, z and offset) of view · projection, worked out on the first inFrustum of a
    // block instead of at every call: a script culls dozens of blocks a frame.
    float frustum[6][4];
    bool frustum_ready = false;
};

// The solids sharing a mesh and a texture, drawn in one call.
struct Bucket3D {
    unsigned int vaoId;          // the mesh key: it identifies the GPU mesh, a primitive OR an external model
    Mesh mesh;                   // the mesh to draw: a unit primitive, or one of a model's meshes
    unsigned int texId;
    bool flip_v;                // the texture's rows are bottom-up (painted by image.beginDraw)
    std::vector<Matrix> xforms;
    std::vector<float> colors;   // 4 floats (rgba 0..1) per instance
    std::vector<float> tiles;    // 3 floats per instance (top/side/bottom, -1 = none)
};

// The chunk being recorded, between beginChunk and endChunk.
struct Recording {
    bool open = false;
    std::vector<Bucket3D> opaque;
    std::vector<Bucket3D> alpha;   // the see-through ones (alpha < 1, water for one), drawn after all the others
};

// A block with a matrix of its own. The pushes of the script are counted inside each.
enum class Block { SCENE, CHUNK, IMAGE };   // begin3d, beginChunk, and an image drawn into under a push
struct Level {
    Block block;
    int outer_pushes;   // the pushes open around it
};

// A surface being drawn into, and all that drawing there depends on. The matrices in force are rlgl's own; theirs are
// kept here only while another context is over this one.
struct DrawContext {
    Style style;
    std::vector<Style> pushed;       // by gfx.push and gfx.pushStyle, the last one at the end
    RenderTexture2D target{};        // id 0 for the screen itself
    int width = 0;                   // of the space the coordinates are given in, which is the viewport's when there is one
    int height = 0;
    std::vector<Level> levels;       // the blocks open, the innermost one at the end
    int pushes = 0;                  // matrices pushed by the script and not popped, in the innermost one
    View3D view3d;
    Recording chunk;
    Matrix projection{};
    Matrix modelview{};
};

// The current one (graphics_context.cpp has the others). A variable and not an accessor: every shape reads it.
inline DrawContext gfx_ctx;
