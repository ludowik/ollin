#pragma once
// Drawing: where it goes, how it mixes with what is there, and the shapes, flat ones and lines in space. The solids are
// in solids.h, the letters in text.h. The window must be open. What is drawn may wait inside the layer: the order is kept,
// and whatever reads pixels sees everything that was asked before.
#include "platform/geometry.h"
#include "platform/texture.h"

// A picture one can draw into, with a depth of its own. Its texture has its rows from the bottom up.
struct GpuSurface {
    unsigned int id = 0;   // 0 for the screen, or for one the graphics card refused
    GpuTexture texture;
};
// It starts transparent, with nothing in its depth. Both may be called while drawing anywhere.
GpuSurface surface_create(int width, int height);
void surface_free(const GpuSurface& surface);

// What follows is drawn on `surface`, whose top left corner is (0, 0) and the bottom right one (width, height), whatever
// its pixels. No scene is open there and nothing is moved; how colours mix stays.
void draw_on(const GpuSurface& surface, int width, int height);

// From one to the other, what is drawn is in space, seen through `view` then `projection`, and hidden by what is nearer.
void draw_scene(const Mat4& view, const Mat4& projection);
void draw_flat();

// What follows is moved by `place`, until another one.
void draw_placed(const Mat4& place);

// How a colour mixes with the one that is there. The numbers are those of the `blend` module.
enum class Blend { ALPHA = 0, ADD = 1, MULTIPLY = 2, ADD_COLORS = 3, SUBTRACT = 4, PREMULTIPLY = 5 };
void draw_blend(Blend blend);

// Covers everything with a colour, and empties the depth.
void draw_clear(Rgba color);

void draw_line(Vec2 from, Vec2 to, float width, Rgba color);
void draw_triangle(Vec2 a, Vec2 b, Vec2 c, Rgba color);      // counter-clockwise as one sees it, or nothing shows
void draw_quad(Vec2 a, Vec2 b, Vec2 c, Vec2 d, Rgba color);  // likewise
void draw_rect(const Rect& rect, Rgba color);
void draw_rect_outline(const Rect& rect, float width, Rgba color);   // within the rectangle
// `roundness` goes from 0 to 1, where half the shorter side is round; `segments` is for a corner.
void draw_round_rect(const Rect& rect, float roundness, int segments, Rgba color);
void draw_disc(Vec2 center, float radius, Rgba color);
void draw_ring(Vec2 center, float inner, float outer, int segments, Rgba color);
void draw_thin_circle(Vec2 center, float radius, Rgba color);   // a line of one pixel

// The whole texture, stretched over `at`. `bottom_up` when its rows are in that order.
void draw_texture(const GpuTexture& texture, const Rect& at, bool bottom_up, Rgba tint);
// A surface as it is, covering what is there, its transparency aside. `smooth_reach`, in pixels, is how far the edges are
// followed to soften them, 0 to leave them.
void draw_surface(const GpuSurface& surface, const Rect& at, float smooth_reach);

// In space.
void draw_ground_grid(int slices, float spacing);
void draw_box_wires(Vec3 center, Vec3 size, Rgba color);
void draw_sphere_wires(Vec3 center, float radius, Rgba color);
void draw_cone_wires(Vec3 base, float radius_top, float radius_base, float height, Rgba color);
void draw_circle_wire(Vec3 center, float radius, Rgba color);   // standing in the plane x, z
void draw_rod(Vec3 from, Vec3 to, float radius, Rgba color);

// The pixels of the screen, from the top down, opaque.
Picture screen_pixels();

// Gives back what the layer keeps on the graphics card for its own use, the fonts and the solids' included, before the
// window closes or serves another program.
void draw_release();
