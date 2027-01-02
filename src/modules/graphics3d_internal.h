#pragma once
// What the 3D files share: graphics3d.cpp collects the solids and draws them, graphics_camera.cpp, graphics_light.cpp,
// graphics_models.cpp and graphics_chunks.cpp are around it.
#include "graphics_internal.h"
#include "platform/model_file.h"
#include "platform/solids.h"
#include <vector>

// Tile atlas (voxel terrain): one texture as a grid (cols×rows). Each cube carries a
// triple of tiles (top/side/bottom); the shader picks according to the normal and samples
// the atlas.
struct Tiles {
    int atlas = 0;   // the image, by its id
    TileSheet sheet;
    float current[3] = {-1.0f, -1.0f, -1.0f};   // of the next cube (state, like fill); -1 = no tile (plain colour / texture)
    void no_tile() {
        current[0] = current[1] = current[2] = -1.0f;
    }
};
inline Tiles gfx_atlas;

inline Lighting gfx_lighting;

// A baked group as it was asked: with the light, the tiles and the blend mode in force then. It is drawn at once; with
// shadows it waits for the end of the scene, as the solids do: everything that throws one must be known before anything
// is drawn.
struct BakedGroup {
    int id;
    bool alpha;   // the transparent part of a chunk
    Lighting lighting;
    TileSheet sheet;
    SolidTexture atlas;
    Blend blend;
};
void gfx_draw_group(const BakedGroup& group);
// Draws what waits if this group is part of it. Not otherwise: the solids drawn apart throw no shadow on each other.
void gfx_draw_waiting_group(int id);
void draw_group_parts(const BakedGroup& group); // between solids_begin and solids_end, or as the lamp sees them
bool group_throws(const BakedGroup& group);     // a shadow that shows, from where it is

// The solids are collected by mesh and texture, and drawn in one call for each (end3d). push_instance puts one in the bucket
// of its mesh and texture, or in the chunk being recorded; outside both, nothing is drawn.
void push_instance(GpuMesh mesh, SolidTexture texture, Vec3 pos, Vec3 size, Rgba color);

// The triangles of a grid of cols x rows squares, whose vertices were put row by row. Each square is cut from its first
// corner to the opposite one, which gfx.terrainHeight relies on.
void join_grid(MeshData& mesh, int cols, int rows);

void reset3d_chunks();
void reset3d_models();

Viewpoint camera_from_map(const Value& v, const char* fn);   // refuses what is not a camera, in the name of `fn`
Mat4 camera_view(const Viewpoint& camera);
Mat4 camera_projection(const Viewpoint& camera, double aspect);
double area_aspect();   // width over height of the surface being drawn into

// The arguments and the maps of the 3D classes.
bool is_color_arg(const Value* args, int argc, int i);
Rgba color_arg_or_white(const Value* args, int argc, int i);
void color_to_floats(Rgba c, float* out);
double map_number_or(const Value& map, const char* key, double def);
bool map_flag(const Value& map, const char* key);
bool is_null_direction(double x, double y, double z);

void register_camera(Value& m);
void register_light(Value& m);
void register_models(Value& m);
void register_chunks(Value& m);
