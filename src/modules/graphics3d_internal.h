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
    unsigned int atlas = 0;   // the texture (GpuTexture)
    // Whether the atlas's rows are bottom-up, answered ONCE when the atlas is declared: the two chunk
    // draws asked per call, and image_gl_flipped scans every image — a hundred scans a frame for a
    // texture that cannot change until the next tileset().
    bool flipped = false;
    TileSheet sheet;
    float current[3] = {-1.0f, -1.0f, -1.0f};   // of the next cube (state, like fill); -1 = no tile (plain colour / texture)
    void no_tile() {
        current[0] = current[1] = current[2] = -1.0f;
    }
};
inline Tiles gfx_atlas;

inline Lighting gfx_lighting;

// The solids are collected by mesh and texture, and drawn in one call for each (end3d). push_instance puts one in the bucket
// of its mesh and texture, or in the chunk being recorded.
void push_instance(GpuMesh mesh, unsigned int texture, Vec3 pos, Vec3 size, Rgba color);
GpuMesh get_shape_mesh(Solid shape);   // at the smoothness in force
void gfx_solids_begin();   // solids_begin, with the camera and the light in force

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
