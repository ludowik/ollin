#pragma once
// The solids of a scene (draw_scene), lit, many copies of a mesh at a time.
#include "platform/geometry.h"
#include "platform/model_file.h"
#include <vector>

struct GpuMesh {
    unsigned int id = 0;
    float radius = 0.0f; // how far from its origin it goes
};
GpuMesh mesh_create(const MeshData& data);
// The cube of side 1, the sphere of diameter 1 and the square plane of side 1 are centred on the origin; the cylinder and
// the cone, of radius 1 and height 1, stand on it; the torus lies in the plane x, y, of radius 1, its tube of radius k_torus_tube.
inline constexpr float k_torus_tube = 0.3f;
enum class Solid { CUBE, SPHERE, CYLINDER, PLANE, CONE, TORUS };
GpuMesh mesh_solid(Solid solid, int segments);
void mesh_free(GpuMesh mesh);

// The copies of a mesh.
struct Copies {
    std::vector<Mat4> places;
    std::vector<float> colors;   // 4 for each, from 0 to 1
    std::vector<float> tiles;    // 3 for each: the tile of the top, the sides and the bottom, -1 for none
};
// The same, kept on the graphics card.
struct GpuCopies {
    unsigned int places = 0;
    unsigned int colors = 0;
    unsigned int tiles = 0;
    int count = 0;
};
GpuCopies copies_create(const Copies& copies);
void copies_free(const GpuCopies& copies);

// An ambient light and one lamp. Until something is set, the colours are shown as they are.
struct Lighting {
    bool used = false;
    float ambient[4] = {0.15f, 0.15f, 0.15f, 1.0f};
    bool on = false;                              // the lamp, the ambient aside
    int type = 0;                                 // 0 = directional, 1 = point
    Vec3 position;
    Vec3 target{0.0f, -1.0f, 0.0f};
    float color[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    float specular[2] = {0.3f, 16.0f};            // the highlight: how strong, and how narrow (the exponent of the cosine)
    float shadows = 0.0f;                         // how far from the eye the lamp throws them if it is directional, 0 for none
    float bump[2] = {0.0f, 0.0f};                 // relief drawn from the texture: the height of a white texel, then of the grain
};

// How the texture of the tiles is cut.
struct TileSheet {
    float grid[2] = {1.0f, 1.0f};   // columns, rows
    float animated = -1.0f;         // the tile whose picture scrolls, water for one; -1 means none
    // Its ripple: {scroll, wave speed, spatial frequency, amplitude}.
    float ripple[4] = {0.09f, 1.6f, 8.0f, 0.045f};
};

struct SolidTexture {
    unsigned int id = 0;      // of a GpuTexture, 0 for plain colours
    bool bottom_up = false;   // the order of its rows
};

// The solids are drawn between solids_begin and solids_end, with nothing else in between. `seen` is view · projection,
// `eye` where the scene is looked at from, `time` what moves the animated tile; `shadows` shows those of the last
// shadows_begin.
void solids_begin(const Mat4& seen, Vec3 eye, const Lighting& lighting, const TileSheet& sheet, float time,
                  bool shadows);
void solids_load(const Copies& copies);                                     // to the graphics card, until the next ones
void solids_draw(GpuMesh mesh, SolidTexture texture, int first, int count); // with a part of the loaded copies
void solids_draw(GpuMesh mesh, SolidTexture texture, const GpuCopies& copies);
void solids_draw(GpuMesh mesh, SolidTexture texture);   // the mesh itself, where it is
void solids_end();

// The shadows of a directional lamp, up to `lighting.shadows` from the eye. The solids are drawn a first time between
// shadows_begin and shadows_end, as the lamp sees them. False, and nothing to end, when the graphics card cannot.
bool shadows_begin(const Mat4& view, const Mat4& projection, Vec3 eye, const Lighting& lighting,
                   const TileSheet& sheet);
bool shadows_take(Vec3 center, float radius); // whether what is in that sphere may throw one that shows
void shadows_end();
