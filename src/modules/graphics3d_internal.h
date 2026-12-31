#pragma once
// What the 3D files share: graphics3d.cpp collects the solids and draws them, graphics_camera.cpp, graphics_light.cpp,
// graphics_models.cpp and graphics_chunks.cpp are around it.
#include "graphics_internal.h"
#include <raylib.h>
#include <vector>

// Tile atlas (voxel terrain): one texture as a grid (cols×rows). Each cube carries a
// triple of tiles (top/side/bottom); the shader picks according to the normal and samples
// the atlas.
struct Tiles {
    unsigned int atlas = 0;   // the GL texture
    // Whether the atlas's rows are bottom-up, answered ONCE when the atlas is declared: the two chunk
    // draws asked per call, and image_gl_flipped scans every image — a hundred scans a frame for a
    // texture that cannot change until the next tileset().
    bool flipped = false;
    float grid[2] = {1.0f, 1.0f};
    float current[3] = {-1.0f, -1.0f, -1.0f};   // of the next cube (state, like fill); -1 = no tile (plain colour / texture)
    float animated = -1.0f;                     // the tile whose UV scrolls, water for one; -1 means none
    // Its ripple: {scroll, wave speed, spatial frequency, amplitude}. The defaults give a water look; tunable through
    // gfx.tileAnim(t, ...).
    float ripple[4] = {0.09f, 1.6f, 8.0f, 0.045f};
    void no_tile() {
        current[0] = current[1] = current[2] = -1.0f;
    }
};
inline Tiles gfx_atlas;

// Instanced and lit 3D batcher.
// begin3d opens the collection; cube/sphere/… PUSH an instance {transform, tint} into the
// bucket of their (mesh, texture); end3d resolves each bucket into ONE custom
// DrawMeshInstanced (transform + colour PER INSTANCE, through two instance VBOs) with the
// Blinn-Phong shader. N shapes sharing a (mesh, texture) therefore cost one draw call.

enum Shape3D { SH_CUBE = 0, SH_SPHERE = 1, SH_CYLINDER = 2, SH_PLANE = 3, SH_CONE = 4, SH_TORUS = 5, SH_COUNT = 6 };

struct Bucket3D {
    unsigned int vaoId;          // the mesh key: it identifies the GPU mesh, a primitive OR an external model
    Mesh mesh;                   // the mesh to draw: a unit primitive, or one of a model's meshes
    unsigned int texId;
    bool flip_v;                // the texture's rows are bottom-up (painted by image.beginDraw)
    std::vector<Matrix> xforms;
    std::vector<float> colors;   // 4 floats (rgba 0..1) par instance
    std::vector<float> tiles;    // 3 floats per instance (top/side/bottom, -1 = none)
};

// Lighting: ambient plus one light. Opt-in: as long as no light
// or ambient is set, the render is FLAT (white ambient, light off).
struct Lighting {
    bool used = false;
    float ambient[4] = {0.15f, 0.15f, 0.15f, 1.0f};
    bool on = false;                              // the light, the ambient aside
    int type = 0;                                 // 0 = directional, 1 = point
    Vector3 position = {0.0f, 0.0f, 0.0f};
    Vector3 target = {0.0f, -1.0f, 0.0f};
    float color[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    float specular[2] = {0.3f, 16.0f};            // the highlight: how strong, and how narrow (the exponent of the cosine)
    float bump[2] = {0.0f, 0.0f};                 // relief drawn from the texture: the height of a white texel, then of the grain
};
inline Lighting gfx_lighting;

// The solids. push_instance puts one in the bucket of its mesh and texture, or in the chunk being recorded.
void push_instance(const Mesh& mesh, unsigned int texId, Vector3 pos, Vector3 size, Color col);
Mesh get_shape_mesh(int shape);   // at the smoothness in force
// Drawing with the lit shader: the uniforms of the frame (false when there is no shader), the instance buffers of a mesh, the call.
void load_lit_shader();
bool lit_begin_draw();
void lit_bind_instances(unsigned int vaoId, unsigned int vbo_x, unsigned int vbo_c, unsigned int vbo_t);
void lit_draw_instanced(const Mesh& mesh, unsigned int texId, int n, bool flip_v);

// The chunk being recorded: its solids, the see-through ones apart since they are drawn after all the others.
std::vector<Bucket3D>& recorded_shapes(bool transparent);
void close_recording();
void reset3d_chunks();
void reset3d_models();

Camera3D camera_from_map(const Value& v, const char* fn);   // refuses what is not a camera, in the name of `fn`
double area_aspect();   // width over height of the surface being drawn into

// The arguments and the maps of the 3D classes.
bool is_color_arg(const Value* args, int argc, int i);
Color color_arg_or_white(const Value* args, int argc, int i);
void color_to_floats(Color c, float* out);
double map_number_or(const Value& map, const char* key, double def);
bool map_flag(const Value& map, const char* key);
bool is_null_direction(double x, double y, double z);

void register_camera(Value& m);
void register_light(Value& m);
void register_models(Value& m);
void register_chunks(Value& m);
