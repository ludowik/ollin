#include "platform/solids.h"
#include "draw_state.h"
#include "raylib_types.h"
#include "shader_sources.h"
#include <cstring>
#include <map>

// Blinn-Phong, with a texture, and the place and the colour of each copy.
struct LitShader {
    Shader shader{};
    int place = -1, vert_color = -1, inst_color = -1, inst_tile = -1;   // attributes
    int view_pos = -1, ambient = -1, specular = -1, bump = -1, flip_v = -1;   // uniforms, from here on
    int atlas_grid = -1, time = -1, anim_tile = -1, anim_params = -1;
    int light_on = -1, light_type = -1, light_pos = -1, light_target = -1, light_color = -1;
};
static LitShader s_lit;

static void load_lit_shader() {
    if (s_lit.shader.id != 0)
        return;
    s_lit.shader = load_shader(k_lit_vertex_src, k_lit_fragment_src);
    const Shader& sh = s_lit.shader;
    s_lit.place = GetShaderLocationAttrib(sh, "instanceTransform");
    s_lit.vert_color = GetShaderLocationAttrib(sh, "vertexColor");
    s_lit.inst_color = GetShaderLocationAttrib(sh, "instanceColor");
    s_lit.inst_tile = GetShaderLocationAttrib(sh, "instanceTile");
    s_lit.atlas_grid = GetShaderLocation(sh, "atlasGrid");
    s_lit.time = GetShaderLocation(sh, "uTime");
    s_lit.anim_tile = GetShaderLocation(sh, "animTile");
    s_lit.anim_params = GetShaderLocation(sh, "animParams");
    s_lit.flip_v = GetShaderLocation(sh, "uFlipV");
    s_lit.view_pos = GetShaderLocation(sh, "viewPos");
    s_lit.ambient = GetShaderLocation(sh, "ambient");
    s_lit.specular = GetShaderLocation(sh, "specular");
    s_lit.bump = GetShaderLocation(sh, "bump");
    s_lit.light_on = GetShaderLocation(sh, "light0.enabled");
    s_lit.light_type = GetShaderLocation(sh, "light0.type");
    s_lit.light_pos = GetShaderLocation(sh, "light0.position");
    s_lit.light_target = GetShaderLocation(sh, "light0.target");
    s_lit.light_color = GetShaderLocation(sh, "light0.color");
}

struct StoredMesh {
    Mesh mesh{};
    bool alone = false;   // the buffers of the single copy are bound into it
};
static std::map<unsigned int, StoredMesh> s_meshes;   // by the number of their vertex array

static GpuMesh store(const Mesh& mesh) {
    s_meshes[mesh.vaoId] = StoredMesh{mesh};
    return GpuMesh{mesh.vaoId};
}

template <class To, class From> static To* lent(const std::vector<From>& from) {
    return from.empty() ? nullptr : reinterpret_cast<To*>(const_cast<From*>(from.data()));
}

GpuMesh mesh_create(const MeshData& data) {
    Mesh mesh{};
    mesh.vertexCount = (int)data.positions.size() / 3;
    mesh.triangleCount = data.indices.empty() ? mesh.vertexCount / 3 : (int)data.indices.size() / 3;
    mesh.vertices = lent<float>(data.positions);
    mesh.normals = lent<float>(data.normals);
    mesh.texcoords = lent<float>(data.texcoords);
    mesh.colors = lent<unsigned char>(data.colors);
    mesh.indices = lent<unsigned short>(data.indices);
    UploadMesh(&mesh, false);
    // The arrays belong to `data`; what is drawn is on the graphics card.
    mesh.vertices = mesh.normals = mesh.texcoords = nullptr;
    mesh.colors = nullptr;
    mesh.indices = nullptr;
    return store(mesh);
}

GpuMesh mesh_solid(Solid solid, int segments) {
    switch (solid) {
    case Solid::CUBE:
        return store(GenMeshCube(1.0f, 1.0f, 1.0f));
    case Solid::SPHERE:
        return store(GenMeshSphere(0.5f, segments, segments));
    case Solid::CYLINDER:
        return store(GenMeshCylinder(1.0f, 1.0f, segments));
    case Solid::CONE:
        return store(GenMeshCone(1.0f, 1.0f, segments));
    case Solid::TORUS:
        return store(GenMeshTorus(k_torus_tube, 2.0f, segments, segments));   // 2 is the diameter of the ring
    case Solid::PLANE:
        break;
    }
    return store(GenMeshPlane(1.0f, 1.0f, 1, 1));
}

void mesh_free(GpuMesh mesh) {
    auto it = s_meshes.find(mesh.id);
    if (it == s_meshes.end())
        return;
    UnloadMesh(it->second.mesh);
    s_meshes.erase(it);
}

GpuCopies copies_create(const Copies& copies) {
    const int n = (int)copies.places.size();
    return GpuCopies{rlLoadVertexBuffer(copies.places.data(), n * (int)sizeof(Mat4), false),
                     rlLoadVertexBuffer(copies.colors.data(), n * 4 * (int)sizeof(float), false),
                     rlLoadVertexBuffer(copies.tiles.data(), n * 3 * (int)sizeof(float), false), n};
}

void copies_free(const GpuCopies& copies) {
    rlUnloadVertexBuffer(copies.places);
    rlUnloadVertexBuffer(copies.colors);
    rlUnloadVertexBuffer(copies.tiles);
}

// The buffers of the copies given at each frame, written again instead of being made and freed for every mesh.
struct FrameBuffer {
    unsigned int vbo = 0;
    int capacity = 0;   // in bytes, and it only grows
};
static FrameBuffer s_places, s_colors, s_tiles;

static void free_buffer(FrameBuffer& b) {
    if (b.vbo != 0)
        rlUnloadVertexBuffer(b.vbo);
    b = FrameBuffer{};
}

static void fill_buffer(FrameBuffer& b, const void* data, int bytes) {
    if (b.vbo == 0 || bytes > b.capacity) {
        free_buffer(b);
        b.vbo = rlLoadVertexBuffer(data, bytes, true);
        b.capacity = bytes;
    } else {
        rlEnableVertexBuffer(b.vbo);
        rlUpdateVertexBuffer(b.vbo, data, bytes, 0);
    }
}

// The one copy of a mesh drawn where it is, shared by all of them.
static GpuCopies s_alone;

static void set_floats(int location, const float* values, int type) {
    if (location >= 0)
        rlSetUniform(location, values, type, 1);
}

static void set_vec3(int location, Vec3 v) {
    const float values[3] = {v.x, v.y, v.z};
    set_floats(location, values, RL_SHADER_UNIFORM_VEC3);
}

// What the shader was last told, which it keeps: a world draws its chunks one by one, under the same camera and light.
struct Told {
    Mat4 seen;
    Vec3 eye;
    Lighting lighting;
    TileSheet sheet;
    float time;
};
static Told s_told;
static bool s_told_any = false;

// Compared as bytes: a difference that is none, in the padding, only tells it again.
static bool told_already(const Told& now) {
    if (s_told_any && std::memcmp(&s_told, &now, sizeof(Told)) == 0)
        return true;
    std::memcpy(&s_told, &now, sizeof(Told));
    s_told_any = true;
    return false;
}

void solids_begin(const Mat4& seen, Vec3 eye, const Lighting& lighting, const TileSheet& sheet, float time) {
    text_run_end();
    batch_flush();   // the lines drawn before the solids
    load_lit_shader();
    rlEnableShader(s_lit.shader.id);
    // A mesh WITHOUT colours leaves that attribute unfed, and OpenGL then serves (0, 0, 0, 1): every model would come out
    // black. A mesh that has them overrides this from its own vertex array.
    if (s_lit.vert_color >= 0) {
        const float white[4] = {1.0f, 1.0f, 1.0f, 1.0f};
        rlSetVertexAttributeDefault(s_lit.vert_color, white, SHADER_ATTRIB_VEC4, 4);
    }
    if (told_already(Told{seen, eye, lighting, sheet, time}))
        return;
    rlSetUniformMatrix(s_lit.shader.locs[SHADER_LOC_MATRIX_MVP], matrix_of(seen));
    set_vec3(s_lit.view_pos, eye);
    const float flat[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    const int lamp = lighting.used && lighting.on ? 1 : 0;
    set_floats(s_lit.ambient, lighting.used ? lighting.ambient : flat, RL_SHADER_UNIFORM_VEC4);
    set_floats(s_lit.specular, lighting.specular, RL_SHADER_UNIFORM_VEC2);
    set_floats(s_lit.bump, lighting.bump, RL_SHADER_UNIFORM_VEC2);
    rlSetUniform(s_lit.light_on, &lamp, RL_SHADER_UNIFORM_INT, 1);
    rlSetUniform(s_lit.light_type, &lighting.type, RL_SHADER_UNIFORM_INT, 1);
    set_vec3(s_lit.light_pos, lighting.position);
    set_vec3(s_lit.light_target, lighting.target);
    set_floats(s_lit.light_color, lighting.color, RL_SHADER_UNIFORM_VEC4);
    set_floats(s_lit.atlas_grid, sheet.grid, RL_SHADER_UNIFORM_VEC2);
    set_floats(s_lit.time, &time, RL_SHADER_UNIFORM_FLOAT);
    set_floats(s_lit.anim_tile, &sheet.animated, RL_SHADER_UNIFORM_FLOAT);
    set_floats(s_lit.anim_params, sheet.ripple, RL_SHADER_UNIFORM_VEC4);
    const int slot = 0;
    rlSetUniform(s_lit.shader.locs[SHADER_LOC_MAP_DIFFUSE], &slot, RL_SHADER_UNIFORM_INT, 1);
}

static void bind_floats(int location, int count, int stride, int offset) {
    if (location < 0)
        return;
    rlEnableVertexAttribute(location);
    rlSetVertexAttribute(location, count, RL_FLOAT, false, stride, offset);
    rlSetVertexAttributeDivisor(location, 1);
}

// Into the vertex array in force.
static void bind_copies(unsigned int places, unsigned int colors, unsigned int tiles) {
    rlEnableVertexBuffer(places);
    for (int i = 0; i < 4; i++)
        bind_floats(s_lit.place + i, 4, sizeof(Mat4), i * 4 * (int)sizeof(float));
    rlEnableVertexBuffer(colors);
    bind_floats(s_lit.inst_color, 4, 0, 0);
    rlEnableVertexBuffer(tiles);
    bind_floats(s_lit.inst_tile, 3, 0, 0);
    rlDisableVertexBuffer();
}

// The vertex array of the mesh is in force, with its copies.
static void draw_copies(const Mesh& mesh, SolidTexture texture, int count) {
    rlActiveTextureSlot(0);
    rlEnableTexture(texture.id != 0 ? texture.id : rlGetTextureIdDefault());   // that one is a single white texel
    const float flip = texture.bottom_up ? 1.0f : 0.0f;
    set_floats(s_lit.flip_v, &flip, RL_SHADER_UNIFORM_FLOAT);
    if (mesh.vboId[RL_DEFAULT_SHADER_ATTRIB_LOCATION_INDICES] != 0) {
        rlDrawVertexArrayElementsInstanced(0, mesh.triangleCount * 3, 0, count);
    } else {
        rlDrawVertexArrayInstanced(0, mesh.vertexCount, count);
    }
    rlDisableVertexArray();
    rlDisableTexture();
}

static StoredMesh* mesh_in_force(GpuMesh mesh) {
    auto it = s_meshes.find(mesh.id);
    if (it == s_meshes.end())
        return nullptr;
    rlEnableVertexArray(mesh.id);
    return &it->second;
}

void solids_draw(GpuMesh mesh, SolidTexture texture, const Copies& copies) {
    const int n = (int)copies.places.size();
    StoredMesh* stored = n > 0 ? mesh_in_force(mesh) : nullptr;
    if (stored == nullptr)
        return;
    fill_buffer(s_places, copies.places.data(), n * (int)sizeof(Mat4));
    fill_buffer(s_colors, copies.colors.data(), n * 4 * (int)sizeof(float));
    fill_buffer(s_tiles, copies.tiles.data(), n * 3 * (int)sizeof(float));
    bind_copies(s_places.vbo, s_colors.vbo, s_tiles.vbo);
    stored->alone = false;
    draw_copies(stored->mesh, texture, n);
}

void solids_draw(GpuMesh mesh, SolidTexture texture, const GpuCopies& copies) {
    StoredMesh* stored = mesh_in_force(mesh);
    if (stored == nullptr)
        return;
    bind_copies(copies.places, copies.colors, copies.tiles);
    stored->alone = false;
    draw_copies(stored->mesh, texture, copies.count);
}

void solids_draw(GpuMesh mesh, SolidTexture texture) {
    if (s_alone.count == 0)
        s_alone = copies_create(Copies{{Mat4{}}, {1.0f, 1.0f, 1.0f, 1.0f}, {-1.0f, -1.0f, -1.0f}});
    StoredMesh* stored = mesh_in_force(mesh);
    if (stored == nullptr)
        return;
    if (!stored->alone)
        bind_copies(s_alone.places, s_alone.colors, s_alone.tiles);
    stored->alone = true;
    draw_copies(stored->mesh, texture, 1);
}

void solids_end() {
    rlDisableShader();
}

// The meshes are freed before: what is bound into them is of the shader that goes here.
void solids_release() {
    if (s_lit.shader.id != 0)
        UnloadShader(s_lit.shader);
    s_lit = LitShader{};
    s_told_any = false;
    free_buffer(s_places);
    free_buffer(s_colors);
    free_buffer(s_tiles);
    if (s_alone.count != 0)
        copies_free(s_alone);
    s_alone = GpuCopies{};
}
