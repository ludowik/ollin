#include "platform/solids.h"
#include "draw_state.h"
#include "raylib_types.h"
#include "shader_sources.h"
#include <algorithm>
#include <cmath>
#include <cstring>
#include <map>
#include <string>
#if defined(__EMSCRIPTEN__) || defined(OLLIN_GLES)
#include <GLES3/gl3.h>
#else
#include <external/glad.h>
#endif

// What a shader was last told, which it keeps: a world draws its chunks one by one, under the same camera and light.
struct Told {
    Mat4 seen;
    Vec3 eye;
    Lighting lighting;
    TileSheet sheet;
    float time;
};

// The uniforms of a shader of the solids.
struct SolidShader {
    Shader shader{};
    int view_pos = -1, ambient = -1, specular = -1, bump = -1, flip_v = -1;
    int atlas_grid = -1, time = -1, anim_tile = -1, anim_params = -1;
    int light_on = -1, light_type = -1, light_pos = -1, light_target = -1, light_color = -1;
    int shadow_seen = -1, shadow_info = -1;
    Told told;
    bool told_any = false;
};
// Blinn-Phong with a texture; the same with shadows, apart so that a scene without any pays nothing; and the depth alone.
static SolidShader s_lit, s_lit_shadows, s_depth;
static SolidShader* s_now = &s_lit;   // the one in force

static constexpr int k_place = 9, k_inst_color = 13, k_inst_tile = 14; // the attributes of the copies (solid.vert)
static constexpr int k_shadow_unit = 1;   // never that of the other texture: WebGL refuses two kinds of sampler on one
static constexpr int k_shadow_pixels = 2048; // a side of the map

// A mesh WITHOUT colours leaves that attribute unfed, and OpenGL then serves (0, 0, 0, 1): every model would come out
// black. A mesh that has them overrides this from its own vertex array.
static void white_by_default() {
    const float white[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    rlSetVertexAttributeDefault(RL_DEFAULT_SHADER_ATTRIB_LOCATION_COLOR, white, SHADER_ATTRIB_VEC4, 4);
}

static void use_solid_shader(SolidShader& s, const char* vertex, const char* fragment) {
    s_now = &s;
    white_by_default();
    if (s.shader.id != 0) {
        rlEnableShader(s.shader.id);
        return;
    }
    s.shader = load_shader(vertex, fragment);
    const Shader& sh = s.shader;
    s.atlas_grid = GetShaderLocation(sh, "atlasGrid");
    s.time = GetShaderLocation(sh, "uTime");
    s.anim_tile = GetShaderLocation(sh, "animTile");
    s.anim_params = GetShaderLocation(sh, "animParams");
    s.flip_v = GetShaderLocation(sh, "uFlipV");
    s.view_pos = GetShaderLocation(sh, "viewPos");
    s.ambient = GetShaderLocation(sh, "ambient");
    s.specular = GetShaderLocation(sh, "specular");
    s.bump = GetShaderLocation(sh, "bump");
    s.light_on = GetShaderLocation(sh, "light0.enabled");
    s.light_type = GetShaderLocation(sh, "light0.type");
    s.light_pos = GetShaderLocation(sh, "light0.position");
    s.light_target = GetShaderLocation(sh, "light0.target");
    s.light_color = GetShaderLocation(sh, "light0.color");
    s.shadow_seen = GetShaderLocation(sh, "shadowSeen");
    s.shadow_info = GetShaderLocation(sh, "shadowInfo");
    rlEnableShader(sh.id);
    const int map = GetShaderLocation(sh, "shadowMap");
    if (map >= 0)
        rlSetUniform(map, &k_shadow_unit, RL_SHADER_UNIFORM_INT, 1);
}

struct StoredMesh {
    Mesh mesh{};
    bool alone = false;   // the buffers of the single copy are bound into it
};
static std::map<unsigned int, StoredMesh> s_meshes;   // by the number of their vertex array

static GpuMesh store(const Mesh& mesh) {
    s_meshes[mesh.vaoId] = StoredMesh{mesh};
    rlEnableVertexArray(mesh.vaoId);
    for (int place : {k_place, k_place + 1, k_place + 2, k_place + 3, k_inst_color, k_inst_tile}) {
        rlEnableVertexAttribute(place);
        rlSetVertexAttributeDivisor(place, 1);
    }
    rlDisableVertexArray();
    float farthest = 0.0f;
    for (int i = 0; i < mesh.vertexCount; i++) {
        const Vec3 v{mesh.vertices[3 * i], mesh.vertices[3 * i + 1], mesh.vertices[3 * i + 2]};
        farthest = std::max(farthest, dot(v, v));
    }
    return GpuMesh{mesh.vaoId, std::sqrt(farthest)};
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
    const GpuMesh stored = store(mesh);
    // The arrays belong to `data`; what is drawn is on the graphics card.
    Mesh& kept = s_meshes[stored.id].mesh;
    kept.vertices = kept.normals = kept.texcoords = nullptr;
    kept.colors = nullptr;
    kept.indices = nullptr;
    return stored;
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

// The map of the shadows: how far the solids are from the lamp, over the field it lights.
struct ShadowMap {
    unsigned int surface = 0;
    unsigned int depth = 0;
    bool refused = false;   // by the graphics card
    Mat4 seen;              // view · projection of the lamp
    float info[2] = {0.0f, 0.0f}; // shadowInfo, in lit.frag
    float half = 1.0f;            // half a side of the field
    bool told = false;            // to the shader that shows them
    unsigned int target = 0;   // where the scene is being drawn
};
static ShadowMap s_map;

// Compared as bytes: a difference that is none, in the padding, only tells it again.
static bool told_already(const Told& now) {
    if (s_now->told_any && std::memcmp(&s_now->told, &now, sizeof(Told)) == 0)
        return true;
    std::memcpy(&s_now->told, &now, sizeof(Told));
    s_now->told_any = true;
    return false;
}

void solids_begin(const Mat4& seen, Vec3 eye, const Lighting& lighting, const TileSheet& sheet, float time, bool shadows) {
    text_run_end();
    batch_flush();   // the lines drawn before the solids
    if (shadows) {
        static const std::string fragment = std::string("#define SHADOWS\n") + k_lit_fragment_src;
        use_solid_shader(s_lit_shadows, k_lit_vertex_src, fragment.c_str());
        if (!s_map.told) {
            rlSetUniformMatrix(s_now->shadow_seen, matrix_of(s_map.seen));
            set_floats(s_now->shadow_info, s_map.info, RL_SHADER_UNIFORM_VEC2);
            rlActiveTextureSlot(k_shadow_unit);
            rlEnableTexture(s_map.depth);
            rlActiveTextureSlot(0);
            s_map.told = true;
        }
    } else {
        use_solid_shader(s_lit, k_lit_vertex_src, k_lit_fragment_src);
    }
    if (told_already(Told{seen, eye, lighting, sheet, time}))
        return;
    const SolidShader& s = *s_now;
    rlSetUniformMatrix(s.shader.locs[SHADER_LOC_MATRIX_MVP], matrix_of(seen));
    set_vec3(s.view_pos, eye);
    const float flat[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    const int lamp = lighting.used && lighting.on ? 1 : 0;
    set_floats(s.ambient, lighting.used ? lighting.ambient : flat, RL_SHADER_UNIFORM_VEC4);
    set_floats(s.specular, lighting.specular, RL_SHADER_UNIFORM_VEC2);
    set_floats(s.bump, lighting.bump, RL_SHADER_UNIFORM_VEC2);
    rlSetUniform(s.light_on, &lamp, RL_SHADER_UNIFORM_INT, 1);
    rlSetUniform(s.light_type, &lighting.type, RL_SHADER_UNIFORM_INT, 1);
    set_vec3(s.light_pos, lighting.position);
    set_vec3(s.light_target, lighting.target);
    set_floats(s.light_color, lighting.color, RL_SHADER_UNIFORM_VEC4);
    set_floats(s.atlas_grid, sheet.grid, RL_SHADER_UNIFORM_VEC2);
    set_floats(s.time, &time, RL_SHADER_UNIFORM_FLOAT);
    set_floats(s.anim_tile, &sheet.animated, RL_SHADER_UNIFORM_FLOAT);
    set_floats(s.anim_params, sheet.ripple, RL_SHADER_UNIFORM_VEC4);
    const int slot = 0;
    rlSetUniform(s.shader.locs[SHADER_LOC_MAP_DIFFUSE], &slot, RL_SHADER_UNIFORM_INT, 1);
}

// Into the vertex array in force, from the copy `first` on.
static void bind_copies(unsigned int places, unsigned int colors, unsigned int tiles, int first) {
    rlEnableVertexBuffer(places);
    for (int i = 0; i < 4; i++)
        rlSetVertexAttribute(k_place + i, 4, RL_FLOAT, false, sizeof(Mat4),
                             first * (int)sizeof(Mat4) + i * 4 * (int)sizeof(float));
    rlEnableVertexBuffer(colors);
    rlSetVertexAttribute(k_inst_color, 4, RL_FLOAT, false, 0, first * 4 * (int)sizeof(float));
    rlEnableVertexBuffer(tiles);
    rlSetVertexAttribute(k_inst_tile, 3, RL_FLOAT, false, 0, first * 3 * (int)sizeof(float));
    rlDisableVertexBuffer();
}

// The vertex array of the mesh is in force, with its copies.
static void draw_copies(const Mesh& mesh, SolidTexture texture, int count) {
    rlActiveTextureSlot(0);
    rlEnableTexture(texture.id != 0 ? texture.id : rlGetTextureIdDefault());   // that one is a single white texel
    const float flip = texture.bottom_up ? 1.0f : 0.0f;
    set_floats(s_now->flip_v, &flip, RL_SHADER_UNIFORM_FLOAT);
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

void solids_load(const Copies& copies) {
    const int n = (int)copies.places.size();
    fill_buffer(s_places, copies.places.data(), n * (int)sizeof(Mat4));
    fill_buffer(s_colors, copies.colors.data(), n * 4 * (int)sizeof(float));
    fill_buffer(s_tiles, copies.tiles.data(), n * 3 * (int)sizeof(float));
    rlDisableVertexBuffer();
}

void solids_draw(GpuMesh mesh, SolidTexture texture, int first, int count) {
    StoredMesh* stored = mesh_in_force(mesh);
    if (stored == nullptr)
        return;
    bind_copies(s_places.vbo, s_colors.vbo, s_tiles.vbo, first);
    stored->alone = false;
    draw_copies(stored->mesh, texture, count);
}

void solids_draw(GpuMesh mesh, SolidTexture texture, const GpuCopies& copies) {
    StoredMesh* stored = mesh_in_force(mesh);
    if (stored == nullptr)
        return;
    bind_copies(copies.places, copies.colors, copies.tiles, 0);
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
        bind_copies(s_alone.places, s_alone.colors, s_alone.tiles, 0);
    stored->alone = true;
    draw_copies(stored->mesh, texture, 1);
}

void solids_end() {
    rlDisableShader();
}

// Written with OpenGL itself: raylib makes no texture that the card compares by itself, which smooths the edges for free.
static bool make_shadow_map() {
    if (s_map.surface != 0 || s_map.refused)
        return !s_map.refused;
    KeepTarget target;
    glGenTextures(1, &s_map.depth);
    glBindTexture(GL_TEXTURE_2D, s_map.depth);
    glTexImage2D(GL_TEXTURE_2D, 0, GL_DEPTH_COMPONENT24, k_shadow_pixels, k_shadow_pixels, 0, GL_DEPTH_COMPONENT, GL_UNSIGNED_INT, nullptr);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_MODE, GL_COMPARE_REF_TO_TEXTURE);
    glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_COMPARE_FUNC, GL_LEQUAL);
    glBindTexture(GL_TEXTURE_2D, 0);
    glGenFramebuffers(1, &s_map.surface);
    glBindFramebuffer(GL_FRAMEBUFFER, s_map.surface);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_DEPTH_ATTACHMENT, GL_TEXTURE_2D, s_map.depth, 0);
    const GLenum none = GL_NONE;   // no colour
    glDrawBuffers(1, &none);
    glReadBuffer(GL_NONE);
    s_map.refused = glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE;
    return !s_map.refused;
}

// What the lamp must see, for the shadows of what the camera sees as far as they show: a square field around that part
// of the view.
static void aim_lamp(const Mat4& view, const Mat4& projection, Vec3 eye, const Lighting& lighting) {
    const Vec3 ahead{-view.m[2], -view.m[6], -view.m[10]};
    const float reach = lighting.shadows;
    const float across = 1.0f / projection.m[0];
    const float up = 1.0f / projection.m[5];
    const float spread = across * across + up * up;
    float middle;
    float radius;
    if (projection.m[15] == 1.0f) { // an orthographic camera
        middle = reach * 0.5f;
        radius = std::sqrt(spread + middle * middle);
    } else { // the sphere through the eye and the far corners, or around these when they are wide apart
        middle = std::min(reach * (1.0f + spread) * 0.5f, reach);
        radius = spread < 1.0f ? middle : reach * std::sqrt(spread);
    }
    const Vec3 center = eye + ahead * middle;
    const Vec3 along = normalized(lighting.target - lighting.position);
    const Vec3 upwards = std::fabs(along.y) > 0.99f ? Vec3{0.0f, 0.0f, 1.0f} : Vec3{0.0f, 1.0f, 0.0f};
    const Mat4 lamp = mat_view(Vec3{}, along, upwards);
    // Moved by whole texels only, or the edges would crawl as the camera goes.
    const float texel = 2.0f * radius / (float)k_shadow_pixels;
    const Vec2 at = mat_projected(lamp, center);
    const float x = std::floor(at.x / texel) * texel;
    const float y = std::floor(at.y / texel) * texel;
    const float z = dot(along, center);
    // Seen from far before the field: a solid much wider than it, lit aslant, must be whole there (see shadow.vert).
    s_map.seen =
        mat_combined(lamp, mat_ortho(x - radius, x + radius, y - radius, y + radius, z - 256.0f * radius, z + radius));
    s_map.half = radius;
    s_map.info[0] = reach;
    s_map.info[1] = texel;
    s_map.told = false;
}

bool shadows_take(Vec3 center, float radius) {
    const Vec2 at = mat_projected(s_map.seen, center);
    const float edge = 1.0f + radius / s_map.half;
    return !(std::fabs(at.x) > edge || std::fabs(at.y) > edge); // so that what has no known place (NaN) is taken
}

bool shadows_begin(const Mat4& view, const Mat4& projection, Vec3 eye, const Lighting& lighting,
                   const TileSheet& sheet) {
    text_run_end();
    batch_flush();
    if (!make_shadow_map())
        return false;
    aim_lamp(view, projection, eye, lighting);
    s_map.target = rlGetActiveFramebuffer();
    rlActiveTextureSlot(k_shadow_unit);
    rlDisableTexture();   // the map cannot be read while it is written
    rlActiveTextureSlot(0);
    rlEnableFramebuffer(s_map.surface);
    rlViewport(0, 0, k_shadow_pixels, k_shadow_pixels);
    glClear(GL_DEPTH_BUFFER_BIT);
    use_solid_shader(s_depth, k_shadow_vertex_src, k_shadow_fragment_src);
    rlSetUniformMatrix(s_now->shader.locs[SHADER_LOC_MATRIX_MVP], matrix_of(s_map.seen));
    set_floats(s_now->atlas_grid, sheet.grid, RL_SHADER_UNIFORM_VEC2);
    return true;
}

void shadows_end() {
    rlDisableShader();
    rlEnableFramebuffer(s_map.target);
    port_back();
}

// The meshes are freed before: what is bound into them is of the shader that goes here.
void solids_release() {
    for (SolidShader* s : {&s_lit, &s_lit_shadows, &s_depth}) {
        if (s->shader.id != 0)
            UnloadShader(s->shader);
        *s = SolidShader{};
    }
    if (s_map.surface != 0) {
        glDeleteFramebuffers(1, &s_map.surface);
        glDeleteTextures(1, &s_map.depth);
    }
    s_map = ShadowMap{};
    free_buffer(s_places);
    free_buffer(s_colors);
    free_buffer(s_tiles);
    if (s_alone.count != 0)
        copies_free(s_alone);
    s_alone = GpuCopies{};
}
