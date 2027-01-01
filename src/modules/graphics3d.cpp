// The 3D: the begin3d block, the solids collected by mesh and drawn by the lit shader, the textures and the tiles.
#include "graphics3d_internal.h"
#include "platform/window.h"
#include "shader_sources.h"
#include "graphics_quat.h"
#include "image_module.h"
#include "module_utils.h"
#include "value.h"
#include <raylib.h>
#include <rlgl.h>
#include <raymath.h>
#include <map>
#include <stdexcept>
#include <string>
#include <vector>

bool gfx_in_3d() {
    return gfx_ctx.view3d.open;
}

// Is argument `i` a colour (an instance of the Color class, which is a map)?
bool is_color_arg(const Value* args, int argc, int i) {
    return argc > i && (args[i].is_map() || args[i].is_class());
}

// Argument `i` as a colour, white when it is missing or not a colour.
Color color_arg_or_white(const Value* args, int argc, int i) {
    return is_color_arg(args, argc, i) ? gfx_to_color(args[i]) : WHITE;
}

// A colour as four floats in [0;1], the way every instance and uniform carries it.
void color_to_floats(Color c, float* out) {
    out[0] = c.r / 255.0f;
    out[1] = c.g / 255.0f;
    out[2] = c.b / 255.0f;
    out[3] = c.a / 255.0f;
}

static void push_color(std::vector<float>& out, Color c) {
    float f[4];
    color_to_floats(c, f);
    out.insert(out.end(), f, f + 4);
}

// 3D display rests DIRECTLY on raylib's API (Camera3D / BeginMode3D…).
// The camera is a first-class value (a map) built by gfx.camera; begin3d/end3d
// bracket the 3D drawing inside draw(). The shapes follow the fill/stroke state exactly
// as the 2D primitives do (solid if fill, wireframe if stroke, both if both). Depth is
// cleared by a gfx.clear(opaque colour) at the start of the frame (ClearBackground
// clears the colour buffer AND the depth buffer, through rlClearScreenBuffers).

// A number stored in a map under `key`, or `def` when it is missing or not a number.
double map_number_or(const Value& map, const char* key, double def) {
    Value f = map.map_get(Value(std::string(key)));
    return f.is_number() ? f.as_num() : def;
}

// A numeric flag stored in a map: true when the field is a non-zero number.
bool map_flag(const Value& map, const char* key) {
    return map_number_or(map, key, 0.0) != 0.0;
}

// Tested on the FLOAT values the shader and the view get: 1e-46 is not zero as a double and is as a float.
bool is_null_direction(double x, double y, double z) {
    return (float)x == 0.0f && (float)y == 0.0f && (float)z == 0.0f;
}
static std::vector<Bucket3D> s_buckets;

// Mesh cache keyed by (shape, segments): several resolutions coexist, so a
// push→segments(8)→sphere→pop does not invalidate the 64-segment sphere of the same frame.
static std::map<std::pair<int,int>, Mesh> s_shape_cache;

static void reset3d_shape_cache() {
    for (auto& kv : s_shape_cache)
        UnloadMesh(kv.second);
    s_shape_cache.clear();
}

template <class To, class From> static To* lent(const std::vector<From>& from) {
    return from.empty() ? nullptr : reinterpret_cast<To*>(const_cast<From*>(from.data()));
}

Mesh mesh_from(const MeshData& data) {
    Mesh mesh{};
    mesh.vertexCount = (int)data.positions.size() / 3;
    mesh.triangleCount = data.indices.empty() ? mesh.vertexCount / 3 : (int)data.indices.size() / 3;
    mesh.vertices = lent<float>(data.positions);
    mesh.normals = lent<float>(data.normals);
    mesh.texcoords = lent<float>(data.texcoords);
    mesh.colors = lent<unsigned char>(data.colors);
    mesh.indices = lent<unsigned short>(data.indices);
    UploadMesh(&mesh, false);
    // The arrays belong to `data`; what is drawn is on the GPU.
    mesh.vertices = mesh.normals = mesh.texcoords = nullptr;
    mesh.colors = nullptr;
    mesh.indices = nullptr;
    return mesh;
}

Mesh get_shape_mesh(int shape) {
    int seg = gfx_ctx.style.segments;
    auto key = std::make_pair(shape, seg);
    auto it = s_shape_cache.find(key);
    if (it != s_shape_cache.end())
        return it->second;
    Mesh mesh{};
    switch (shape) {
        case SH_CUBE:
            mesh = GenMeshCube(1.0f, 1.0f, 1.0f);
            break;
        case SH_SPHERE:
            mesh = GenMeshSphere(0.5f, seg, seg);
            break;
        case SH_CYLINDER:
            mesh = GenMeshCylinder(1.0f, 1.0f, seg);
            break;
        case SH_CONE:
            mesh = GenMeshCone(1.0f, 1.0f, seg);
            break;
        case SH_TORUS:
            // major=1, tube=0.3, size=2 → par_shapes_scale×1 → no shrink
            // The ring lies in the XY plane; XY scale = major radius, Z = tube
            mesh = GenMeshTorus(0.3f, 2.0f, seg, seg);
            break;
        default:
            mesh = GenMeshPlane(1.0f, 1.0f, 1, 1);
            break;
    }
    s_shape_cache[key] = mesh;
    return s_shape_cache[key];
}

// White 1×1 texture: "no texture" yields a white sample, so texture × tint = tint.
static Texture2D s_white_tex{};
static bool s_white_ready = false;
static unsigned int white_tex_id() {
    if (!s_white_ready) {
        Image img = GenImageColor(1, 1, WHITE);
        s_white_tex = LoadTextureFromImage(img);
        UnloadImage(img);
        s_white_ready = true;
    }
    return s_white_tex.id;
}

// Instanced Blinn-Phong shader (per-instance transform and colour) plus a texture.
struct LitShader {
    Shader shader{};
    bool ready = false;
    int vert_color = -1, inst_color = -1, inst_tile = -1;                      // attributes
    int view_pos = -1, ambient = -1, specular = -1, bump = -1, flip_v = -1;   // uniforms, from here on
    int atlas_grid = -1, time = -1, anim_tile = -1, anim_params = -1;
    int light_on = -1, light_type = -1, light_pos = -1, light_target = -1, light_color = -1;
};
static LitShader s_lit;

// PERSISTENT instance VBOs (transform + colour): reused from one frame to the next
// (updated by glBufferSubData) instead of being created and destroyed for every
// bucket and frame. Capacities are in bytes, and only ever grow.
struct InstanceBuffer {
    unsigned int vbo = 0;
    int capacity = 0;
};
static InstanceBuffer s_inst_xform, s_inst_color, s_inst_tile;

static void free_instance_buffer(InstanceBuffer& b) {
    if (b.vbo != 0)
        rlUnloadVertexBuffer(b.vbo);
    b = InstanceBuffer{};
}

// Creates (first time, or on growth) or updates an instance VBO, and leaves the VBO
// bound on exit, for the rlSetVertexAttribute that follows.
static void upload_instance_vbo(InstanceBuffer& b, const void* data, int bytes) {
    if (b.vbo == 0 || bytes > b.capacity) {
        free_instance_buffer(b);
        b.vbo = rlLoadVertexBuffer(data, bytes, true);   // GL_DYNAMIC_DRAW, and it leaves the buffer bound
        b.capacity = bytes;
    } else {
        rlEnableVertexBuffer(b.vbo);
        rlUpdateVertexBuffer(b.vbo, data, bytes, 0);
    }
}

void load_lit_shader() {
    if (s_lit.ready) {
        return;
    }
    // The GLSL lives in src/shaders/lit.vert and lit.frag, pasted into a generated header at
    // configure time (see CMakeLists). Only the version line, which depends on the target, is
    // added here.
    std::string vs = std::string(k_shader_header) + k_lit_vertex_src;
    std::string fs = std::string(k_shader_header) + k_lit_fragment_src;
    s_lit.shader = LoadShaderFromMemory(vs.c_str(), fs.c_str());
    if (s_lit.shader.locs[SHADER_LOC_VERTEX_INSTANCETRANSFORM] <= 0) {
        s_lit.shader.locs[SHADER_LOC_VERTEX_INSTANCETRANSFORM] = GetShaderLocationAttrib(s_lit.shader, "instanceTransform");
    }
    s_lit.vert_color = GetShaderLocationAttrib(s_lit.shader, "vertexColor");
    s_lit.inst_color = GetShaderLocationAttrib(s_lit.shader, "instanceColor");
    s_lit.inst_tile = GetShaderLocationAttrib(s_lit.shader, "instanceTile");
    s_lit.atlas_grid = GetShaderLocation(s_lit.shader, "atlasGrid");
    s_lit.time = GetShaderLocation(s_lit.shader, "uTime");
    s_lit.anim_tile = GetShaderLocation(s_lit.shader, "animTile");
    s_lit.anim_params = GetShaderLocation(s_lit.shader, "animParams");
    s_lit.flip_v = GetShaderLocation(s_lit.shader, "uFlipV");
    s_lit.view_pos = GetShaderLocation(s_lit.shader, "viewPos");
    s_lit.ambient = GetShaderLocation(s_lit.shader, "ambient");
    s_lit.specular = GetShaderLocation(s_lit.shader, "specular");
    s_lit.bump = GetShaderLocation(s_lit.shader, "bump");
    s_lit.light_on = GetShaderLocation(s_lit.shader, "light0.enabled");
    s_lit.light_type = GetShaderLocation(s_lit.shader, "light0.type");
    s_lit.light_pos = GetShaderLocation(s_lit.shader, "light0.position");
    s_lit.light_target = GetShaderLocation(s_lit.shader, "light0.target");
    s_lit.light_color = GetShaderLocation(s_lit.shader, "light0.color");
    s_lit.ready = true;
}

// The bucket of (mesh, texture) in `list`, created on demand. Keyed by mesh.vaoId, so
// unit primitives AND the meshes of external models share the same instanced, lit path
// (N shapes of the same (mesh, texture) = one draw call).
static Bucket3D& bucket_for(std::vector<Bucket3D>& list, const Mesh& mesh, unsigned int texId) {
    for (auto& b : list) {
        if (b.vaoId == mesh.vaoId && b.texId == texId) {
            return b;
        }
    }
    list.push_back(Bucket3D{mesh.vaoId, mesh, texId, image_gl_flipped(texId), {}, {}, {}});
    return list.back();
}

// Pushes an instance (its place, the current transform, its colour) into its (mesh, texId) bucket, or into the
// chunk being recorded.
void push_instance(const Mesh& mesh, unsigned int texId, Vector3 pos, Vector3 size, Color col) {
    // Local placement (scale then translate) THEN the current transform, captured HERE, so
    // that each instance freezes its own. begin3d and beginChunk having opened the transform mode,
    // rlGetMatrixTransform() reflects translate/rotate/scale whether they are bracketed by
    // push/pop or left "bare" (accumulated over the block) — the same semantics as the
    // immediate primitives.
    Matrix local = MatrixMultiply(MatrixScale(size.x, size.y, size.z), MatrixTranslate(pos.x, pos.y, pos.z));
    Matrix placed = MatrixMultiply(local, rlGetMatrixTransform());
    std::vector<Bucket3D>& list = !gfx_ctx.chunk.open ? s_buckets : col.a < 250 ? gfx_ctx.chunk.alpha : gfx_ctx.chunk.opaque;
    // A baked group ignores the texture: it is white, or the atlas, plus a per-instance colour.
    Bucket3D& b = bucket_for(list, mesh, gfx_ctx.chunk.open ? 0 : texId);
    b.xforms.push_back(placed);
    push_color(b.colors, col);
    b.tiles.insert(b.tiles.end(), gfx_atlas.current, gfx_atlas.current + 3);
}

// Activates the lit shader and sets the frame's uniforms (MVP = the view·proj frozen at
// begin3d, camera position, lighting). Returns false if the shader is unavailable.
// Shared by flush_bucket (collected instances) AND draw_group (a baked group).
bool lit_begin_draw() {
    load_lit_shader();
    if (s_lit.shader.id == 0) {
        return false;
    }
    rlEnableShader(s_lit.shader.id);
    // A mesh WITHOUT per-vertex colours leaves attribute location 3 unfed, and OpenGL then serves
    // the generic value, (0, 0, 0, 1) by default: every model would come out black. The constant
    // is posted white once per draw; a mesh that HAS the buffer overrides it from its own VAO.
    if (s_lit.vert_color >= 0) {
        float white[4] = {1.0f, 1.0f, 1.0f, 1.0f};
        rlSetVertexAttributeDefault(s_lit.vert_color, white, SHADER_ATTRIB_VEC4, 4);
    }
    Matrix mvp = MatrixMultiply(gfx_ctx.view3d.view, rlGetMatrixProjection());
    rlSetUniformMatrix(s_lit.shader.locs[SHADER_LOC_MATRIX_MVP], mvp);
    float vp[3] = {gfx_ctx.view3d.camera.position.x, gfx_ctx.view3d.camera.position.y, gfx_ctx.view3d.camera.position.z};
    rlSetUniform(s_lit.view_pos, vp, RL_SHADER_UNIFORM_VEC3, 1);
    float amb[4] = {1.0f, 1.0f, 1.0f, 1.0f};
    int en = 0;
    if (gfx_lighting.used) {
        amb[0] = gfx_lighting.ambient[0];
        amb[1] = gfx_lighting.ambient[1];
        amb[2] = gfx_lighting.ambient[2];
        amb[3] = gfx_lighting.ambient[3];
        en = gfx_lighting.on ? 1 : 0;
    }
    rlSetUniform(s_lit.ambient, amb, RL_SHADER_UNIFORM_VEC4, 1);
    rlSetUniform(s_lit.specular, gfx_lighting.specular, RL_SHADER_UNIFORM_VEC2, 1);
    rlSetUniform(s_lit.bump, gfx_lighting.bump, RL_SHADER_UNIFORM_VEC2, 1);
    rlSetUniform(s_lit.light_on, &en, RL_SHADER_UNIFORM_INT, 1);
    rlSetUniform(s_lit.light_type, &gfx_lighting.type, RL_SHADER_UNIFORM_INT, 1);
    float lp[3] = {gfx_lighting.position.x, gfx_lighting.position.y, gfx_lighting.position.z};
    rlSetUniform(s_lit.light_pos, lp, RL_SHADER_UNIFORM_VEC3, 1);
    float lt[3] = {gfx_lighting.target.x, gfx_lighting.target.y, gfx_lighting.target.z};
    rlSetUniform(s_lit.light_target, lt, RL_SHADER_UNIFORM_VEC3, 1);
    rlSetUniform(s_lit.light_color, gfx_lighting.color, RL_SHADER_UNIFORM_VEC4, 1);
    if (s_lit.atlas_grid >= 0) {
        rlSetUniform(s_lit.atlas_grid, gfx_atlas.grid, RL_SHADER_UNIFORM_VEC2, 1);
    }
    if (s_lit.time >= 0) {
        float tm = (float)window_time();
        rlSetUniform(s_lit.time, &tm, RL_SHADER_UNIFORM_FLOAT, 1);
    }
    if (s_lit.anim_tile >= 0) {
        rlSetUniform(s_lit.anim_tile, &gfx_atlas.animated, RL_SHADER_UNIFORM_FLOAT, 1);
    }
    if (s_lit.anim_params >= 0) {
        rlSetUniform(s_lit.anim_params, gfx_atlas.ripple, RL_SHADER_UNIFORM_VEC4, 1);
    }
    return true;
}

// Binds the instance attributes (transform mat4 = 4 vec4, colour vec4, tiles vec3; divisor 1) from
// VBOs ALREADY FILLED. The VAO is assumed to be active. Shared by lit_bind_instances (a baked
// group) and flush_bucket (shared VBOs).
static void bind_instance_vbos(unsigned int vbo_x, unsigned int vbo_c, unsigned int vbo_t) {
    int loc_t = s_lit.shader.locs[SHADER_LOC_VERTEX_INSTANCETRANSFORM];
    rlEnableVertexBuffer(vbo_x);
    for (unsigned int i = 0; i < 4; i++) {
        rlEnableVertexAttribute(loc_t + i);
        rlSetVertexAttribute(loc_t + i, 4, RL_FLOAT, 0, sizeof(Matrix), i * sizeof(Vector4));
        rlSetVertexAttributeDivisor(loc_t + i, 1);
    }
    rlEnableVertexBuffer(vbo_c);
    if (s_lit.inst_color >= 0) {
        rlEnableVertexAttribute(s_lit.inst_color);
        rlSetVertexAttribute(s_lit.inst_color, 4, RL_FLOAT, 0, 0, 0);
        rlSetVertexAttributeDivisor(s_lit.inst_color, 1);
    }
    if (s_lit.inst_tile >= 0 && vbo_t != 0) {
        rlEnableVertexBuffer(vbo_t);
        rlEnableVertexAttribute(s_lit.inst_tile);
        rlSetVertexAttribute(s_lit.inst_tile, 3, RL_FLOAT, 0, 0, 0);
        rlSetVertexAttributeDivisor(s_lit.inst_tile, 1);
    }
}

// Same binding, but on the mesh's VAO, which it activates and releases itself.
void lit_bind_instances(unsigned int vaoId, unsigned int vbo_x, unsigned int vbo_c, unsigned int vbo_t) {
    rlEnableVertexArray(vaoId);
    bind_instance_vbos(vbo_x, vbo_c, vbo_t);
    rlDisableVertexBuffer();
    rlDisableVertexArray();
}

// Instanced draw (shader and attributes already in place). Binds the texture, then draws.
void lit_draw_instanced(const Mesh& mesh, unsigned int texId, int n, bool flip_v) {
    rlActiveTextureSlot(0);
    rlEnableTexture(texId ? texId : white_tex_id());
    int slot = 0;
    rlSetUniform(s_lit.shader.locs[SHADER_LOC_MAP_DIFFUSE], &slot, RL_SHADER_UNIFORM_INT, 1);
    // An image painted by RENDERING has its rows bottom-up (OpenGL's framebuffer origin), and
    // the 3D path samples the texture directly: without this the picture came out upside down.
    // Set per DRAW, the texture being part of a bucket's key.
    if (s_lit.flip_v >= 0) {
        float fv = flip_v ? 1.0f : 0.0f;
        rlSetUniform(s_lit.flip_v, &fv, RL_SHADER_UNIFORM_FLOAT, 1);
    }
    rlEnableVertexArray(mesh.vaoId);
    if (mesh.vboId[RL_DEFAULT_SHADER_ATTRIB_LOCATION_INDICES] != 0) {
        rlDrawVertexArrayElementsInstanced(0, mesh.triangleCount * 3, 0, n);
    } else {
        rlDrawVertexArrayInstanced(0, mesh.vertexCount, n);
    }
    rlDisableVertexArray();
    rlActiveTextureSlot(0);
    rlDisableTexture();
}

// Resolves a bucket (the instances collected THIS frame) into ONE instanced call.
static void flush_bucket(const Bucket3D& b) {
    int n = (int)b.xforms.size();
    if (n == 0) {
        return;
    }
    if (!lit_begin_draw()) {
        return;
    }
    Mesh mesh = b.mesh;
    // A reused scratch buffer (no allocation per bucket or frame) plus SHARED persistent
    // instance VBOs (uploaded per frame, not recreated).
    static std::vector<float16> xf;
    xf.resize(n);
    for (int i = 0; i < n; i++) {
        xf[i] = MatrixToFloatV(b.xforms[i]);
    }
    rlEnableVertexArray(mesh.vaoId);
    upload_instance_vbo(s_inst_xform, xf.data(), n * (int)sizeof(float16));
    upload_instance_vbo(s_inst_color, b.colors.data(), n * 4 * (int)sizeof(float));
    upload_instance_vbo(s_inst_tile, b.tiles.data(), n * 3 * (int)sizeof(float));
    bind_instance_vbos(s_inst_xform.vbo, s_inst_color.vbo, s_inst_tile.vbo);
    rlDisableVertexBuffer();
    rlDisableVertexArray();
    lit_draw_instanced(mesh, b.texId, n, b.flip_v);
    rlDisableShader();
}

// Frees ALL cached 3D GL resources (shader, unit meshes, white texture, instance VBOs)
// and clears the caches. To be called by gfx_canvas BEFORE destroying the GL context
// (CloseWindow): otherwise the GL ids would survive in the caches and point at objects of
// a context destroyed by the next run (playground), giving corrupt 3D or a crash. This is
// the 3D counterpart of image_reset().
// It only makes GL calls when a context is current (the IsWindowReady guard sits in the
// caller); on the first run the *_ready flags are false, so it is a no-op.
void reset3d_graphics_state() {
    if (s_lit.ready) {
        UnloadShader(s_lit.shader);
        s_lit = LitShader{};
    }
    reset3d_shape_cache();
    reset3d_models();
    reset3d_chunks();
    if (s_white_ready) {
        UnloadTexture(s_white_tex);
        s_white_tex = Texture2D{};
        s_white_ready = false;
    }
    free_instance_buffer(s_inst_xform);
    free_instance_buffer(s_inst_color);
    free_instance_buffer(s_inst_tile);
    s_buckets.clear();
    gfx_ctx.view3d.open = false;
    gfx_ctx.style.tex3d = 0;
    gfx_atlas = Tiles{};
}

void flush3d_buckets() {
    // Flush the pending immediate batch (wireframe and grid, drawn during the collection)
    // before our instanced draw calls, so the order stays consistent.
    rlDrawRenderBatchActive();
    for (const auto& b : s_buckets) {
        flush_bucket(b);
    }
    s_buckets.clear();
}

void end3d_internal() {
    if (!gfx_ctx.view3d.open) {
        return;
    }
    gfx_close_inside(Block::SCENE);
    flush3d_buckets();   // still in Mode3D, so the view and projection matrices are available
    gfx_close_level();   // and the transform mode begin3d opened with it
    EndMode3D();
    gfx_resume_transform();
    gfx_ctx.view3d.open = false;
}

static int gfx_begin3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.begin3d: expected a camera (gfx.camera)");
    const Camera3D camera = camera_from_map(args[0], "gfx.begin3d");
    gfx_need_level("gfx.begin3d");
    end3d_internal();
    gfx_ctx.view3d.camera = camera;
    s_buckets.clear();
    BeginMode3D(camera);
    // raylib takes the proportions of the render target, which are not those of the drawing space under a gfx.viewport.
    Matrix projection = rlGetMatrixProjection();
    projection.m0 *= (float)(GetRenderWidth() / (GetRenderHeight() * area_aspect()));
    rlSetMatrixProjection(projection);
    gfx_ctx.view3d.view = rlGetMatrixModelview();   // the view ALONE, before any transform the user applied
    gfx_ctx.view3d.projection = rlGetMatrixProjection();  // the perspective projection is frozen, so inFrustum is right even outside the 3D block
    gfx_ctx.view3d.frustum_ready = false;
    // Enters rlgl's "transform" mode for the WHOLE 3D block, so that translate/rotate/scale
    // — WITH OR WITHOUT push/pop — write into RLGL.State.transform (world space, read by
    // rlGetMatrixTransform) instead of into the modelview. The instanced solids (baked) AND
    // the immediate primitives (transform_required) then receive the same transform, which is
    // consistent without requiring push/pop. Closed again by end3d_internal.
    gfx_open_level(Block::SCENE);
    gfx_ctx.view3d.open = true;
    return ctx.ret(Value{});
}

static int gfx_end3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    if (gfx_ctx.view3d.open && !gfx_innermost(Block::SCENE))
        throw std::runtime_error("gfx.end3d: a chunk is being recorded, call gfx.endChunk first");
    end3d_internal();   // idempotent
    return ctx.ret(Value{});
}

// gfx.grid(slices, spacing): a ground grid (XZ plane) centred on the origin. Its
// grey is raylib's own and fixed (it uses neither fill nor stroke).
static int gfx_grid(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    int slices = argc > 0 ? gfx_to_int(args[0]) : 10;
    float spacing = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.grid") : 1.0f;
    DrawGrid(slices, spacing);
    return ctx.ret(Value{});
}

// gfx.texture(img) / gfx.noTexture(): the current 3D texture (an image handle).
static int gfx_texture(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_map()) {
        Value idv = args[0].map_get(Value(std::string("id")));
        gfx_ctx.style.tex3d = idv.is_integer() ? image_gl_texid((int)idv.as_int()) : 0;
    }
    return ctx.ret(Value{});
}

static int gfx_no_texture(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    (void)args;
    (void)argc;
    gfx_ctx.style.tex3d = 0;
    return ctx.ret(Value{});
}

// gfx.tileset(img, cols, rows): declares the tile atlas (voxel terrain). A single
// grid texture, sampled tile by tile according to the cube's face.
static int gfx_tileset(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc > 0 && args[0].is_map()) {
        Value idv = args[0].map_get(Value(std::string("id")));
        gfx_atlas.atlas = idv.is_integer() ? image_gl_texid((int)idv.as_int()) : 0;
        gfx_atlas.flipped = image_gl_flipped(gfx_atlas.atlas);
    }
    gfx_atlas.grid[0] = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.tileset") : 1.0f;
    gfx_atlas.grid[1] = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.tileset") : 1.0f;
    if (gfx_atlas.atlas != 0) {
        // Crisp pixels (the voxel look): NEAREST filtering, no mipmap.
        rlTextureParameters(gfx_atlas.atlas, RL_TEXTURE_MAG_FILTER, RL_TEXTURE_FILTER_NEAREST);
        rlTextureParameters(gfx_atlas.atlas, RL_TEXTURE_MIN_FILTER, RL_TEXTURE_FILTER_NEAREST);
    }
    return ctx.ret(Value{});
}

// gfx.tiles(top, side, bottom): tiles of the next cube (state, like fill).
static int gfx_tiles(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    gfx_atlas.current[0] = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tiles") : -1.0f;
    gfx_atlas.current[1] = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.tiles") : gfx_atlas.current[0];
    gfx_atlas.current[2] = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.tiles") : gfx_atlas.current[1];
    return ctx.ret(Value{});
}

// gfx.tile(t): the same tile on all six faces (a shorthand). tile(-1) = none.
static int gfx_tile(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float t = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tile") : -1.0f;
    gfx_atlas.current[0] = t;
    gfx_atlas.current[1] = t;
    gfx_atlas.current[2] = t;
    return ctx.ret(Value{});
}

// gfx.tileAnim(t [, scroll, speed, frequency, amplitude]): a tile whose UV scrolls and
// ripples over time (water). -1 = none. The four optional parameters tune the ripple
// (defaults give a water look); the spatial phase is in world coordinates.
static int gfx_tile_anim(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    gfx_atlas.animated = argc > 0 ? (float)num_arg(args, argc, 0, "gfx.tileAnim") : -1.0f;
    if (argc > 1) {
        gfx_atlas.ripple[0] = (float)num_arg(args, argc, 1, "gfx.tileAnim");
    }
    if (argc > 2) {
        gfx_atlas.ripple[1] = (float)num_arg(args, argc, 2, "gfx.tileAnim");
    }
    if (argc > 3) {
        gfx_atlas.ripple[2] = (float)num_arg(args, argc, 3, "gfx.tileAnim");
    }
    if (argc > 4) {
        gfx_atlas.ripple[3] = (float)num_arg(args, argc, 4, "gfx.tileAnim");
    }
    return ctx.ret(Value{});
}

// gfx.cube(x,y,z, w,h,l): a cube centred on (x,y,z). Solid if fill (instanced, lit,
// textured), edges if stroke (immediate, unlit).
static int gfx_cube(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.cube"), (float)num_arg(args, argc, 1, "gfx.cube"),
                (float)num_arg(args, argc, 2, "gfx.cube")};
    Vector3 size{(float)num_arg(args, argc, 3, "gfx.cube"), (float)num_arg(args, argc, 4, "gfx.cube"),
                 (float)num_arg(args, argc, 5, "gfx.cube")};
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(SH_CUBE), gfx_ctx.style.tex3d, pos, size, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        DrawCubeWiresV(pos, size, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.sphere(x,y,z, r): a sphere centred on (x,y,z). Solid if fill (instanced, lit,
// textured), wireframe if stroke (immediate). The unit mesh has radius 0.5.
static int gfx_sphere(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.sphere"), (float)num_arg(args, argc, 1, "gfx.sphere"),
                (float)num_arg(args, argc, 2, "gfx.sphere")};
    float r = (float)num_arg(args, argc, 3, "gfx.sphere");
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(SH_SPHERE), gfx_ctx.style.tex3d, pos, Vector3{2.0f * r, 2.0f * r, 2.0f * r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        DrawSphereWires(pos, r, 16, 16, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.cylinder(x,y,z, r, h): a cylinder, (x,y,z) being the centre of the base, of
// radius r and height h (towards +Y). Solid if fill (instanced), wireframe if stroke
// (immediate). Single-radius, a constraint of the instancing: the unit mesh is frozen at radius 1, height 1.
static int gfx_cylinder(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.cylinder"), (float)num_arg(args, argc, 1, "gfx.cylinder"),
                (float)num_arg(args, argc, 2, "gfx.cylinder")};
    float r = (float)num_arg(args, argc, 3, "gfx.cylinder");
    float h = (float)num_arg(args, argc, 4, "gfx.cylinder");
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(SH_CYLINDER), gfx_ctx.style.tex3d, pos, Vector3{r, h, r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        DrawCylinderWires(pos, r, r, h, 16, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.cone(x,y,z, r, h): a cone, (x,y,z) being the centre of the base, of radius r and height h (towards +Y).
static int gfx_cone(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.cone"), (float)num_arg(args, argc, 1, "gfx.cone"),
                (float)num_arg(args, argc, 2, "gfx.cone")};
    float r = (float)num_arg(args, argc, 3, "gfx.cone");
    float h = (float)num_arg(args, argc, 4, "gfx.cone");
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(SH_CONE), gfx_ctx.style.tex3d, pos, Vector3{r, h, r}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        DrawCylinderWires(pos, r, 0.0f, h, 16, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.torus(x,y,z, r, tube): a torus centred on (x,y,z), of major radius r and tube radius tube.
// The unit mesh has r=0.5 and tube=0.25, hence a uniform scale with tube/r fixed at 0.5.
// To expose the two parameters independently, X and Z scale on r, and Y on tube.
static int gfx_torus(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.torus"), (float)num_arg(args, argc, 1, "gfx.torus"),
                (float)num_arg(args, argc, 2, "gfx.torus")};
    float r    = (float)num_arg(args, argc, 3, "gfx.torus");
    float tube = (float)num_arg(args, argc, 4, "gfx.torus");
    // Mesh: major=1 (XY), tube=0.3 (Z), hence XY scaled by r and Z by tube/0.3.
    if (gfx_ctx.style.has_fill)
        push_instance(get_shape_mesh(SH_TORUS), gfx_ctx.style.tex3d, pos, {r, r, tube / 0.3f}, gfx_ctx.style.fill);
    if (gfx_ctx.style.has_stroke)
        DrawCircle3D(pos, r, {1, 0, 0}, 90.0f, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.plane(x,y,z, sx,sz): a horizontal plane (XZ) centred on (x,y,z), of size sx×sz.
// Instanced and lit (it uses the fill colour, falling back to stroke to stay visible).
static int gfx_plane(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 pos{(float)num_arg(args, argc, 0, "gfx.plane"), (float)num_arg(args, argc, 1, "gfx.plane"),
                (float)num_arg(args, argc, 2, "gfx.plane")};
    float sx = (float)num_arg(args, argc, 3, "gfx.plane");
    float sz = (float)num_arg(args, argc, 4, "gfx.plane");
    if (gfx_ctx.style.has_fill || gfx_ctx.style.has_stroke) {   // nothing to draw without fill or stroke, consistently with cube and sphere
        Color c = gfx_ctx.style.has_fill ? gfx_ctx.style.fill : gfx_ctx.style.stroke;
        push_instance(get_shape_mesh(SH_PLANE), gfx_ctx.style.tex3d, pos, Vector3{sx, 1.0f, sz}, c);
    }
    return ctx.ret(Value{});
}

// gfx.line3d(x1,y1,z1, x2,y2,z2): a 3D segment, drawn as a cylinder (radius = strokeSize * 0.02).
static int gfx_line3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    Vector3 a{(float)num_arg(args, argc, 0, "gfx.line3d"), (float)num_arg(args, argc, 1, "gfx.line3d"),
              (float)num_arg(args, argc, 2, "gfx.line3d")};
    Vector3 b{(float)num_arg(args, argc, 3, "gfx.line3d"), (float)num_arg(args, argc, 4, "gfx.line3d"),
              (float)num_arg(args, argc, 5, "gfx.line3d")};
    float r = gfx_ctx.style.stroke_size * 0.02f;
    DrawCylinderEx(a, b, r, r, 6, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.point3d(x,y,z): a 3D point, drawn as a small sphere (radius = strokeSize * 0.015).
static int gfx_point3d(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    float x = (float)num_arg(args, argc, 0, "gfx.point3d");
    float y = (float)num_arg(args, argc, 1, "gfx.point3d");
    float z = (float)num_arg(args, argc, 2, "gfx.point3d");
    float r = gfx_ctx.style.stroke_size * 0.015f;
    push_instance(get_shape_mesh(SH_SPHERE), gfx_ctx.style.tex3d, {x, y, z}, {2.0f * r, 2.0f * r, 2.0f * r}, gfx_ctx.style.stroke);
    return ctx.ret(Value{});
}

// gfx.rotateQuat(q): applies the quaternion q's rotation in the current transformation
// stack — like rotate/rotateX-Y-Z but from a Quat. It therefore composes, works with
// push/pop, and applies to instanced solids AS WELL AS immediate ones. rlMultMatrixf
// left-multiplies (like rlRotatef), so the composition is identical.
static int gfx_rotate_quat(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1)
        throw std::runtime_error("gfx.rotateQuat: expected a Quat (gfx.quat…)");
    Matrix m = QuaternionToMatrix(quat_from_instance(args[0], "gfx.rotateQuat"));
    rlMultMatrixf(MatrixToFloatV(m).v);
    return ctx.ret(Value{});
}

// Called every frame by reset_styles, on the 2D side.
void reset3d_frame_state() {
    // Once per FRAME, not per chunk drawn: the two chunk draws asked per call and
    // image_gl_flipped scans every image, which is a hundred scans a frame for one texture. Asked
    // here and not only at tileset() time, because a script may paint the atlas by RENDERING into
    // it after declaring it, which changes the answer.
    if (gfx_atlas.atlas != 0)
        gfx_atlas.flipped = image_gl_flipped(gfx_atlas.atlas);
    gfx_atlas.no_tile();
}

// Registers the 3D builtins in the graphics module (called by make_graphics_module).
void register3d_graphics(Value& m) {
    m.map_set(Value(std::string("begin3d")), Value::make_builtin(with_area<gfx_begin3d>));
    m.map_set(Value(std::string("end3d")), Value::make_builtin(with_area<gfx_end3d>));
    m.map_set(Value(std::string("texture")), Value::make_builtin(gfx_texture));
    m.map_set(Value(std::string("noTexture")), Value::make_builtin(gfx_no_texture));
    m.map_set(Value(std::string("tileset")), Value::make_builtin(with_area<gfx_tileset>));
    m.map_set(Value(std::string("tiles")), Value::make_builtin(gfx_tiles));
    m.map_set(Value(std::string("tile")), Value::make_builtin(gfx_tile));
    m.map_set(Value(std::string("tileAnim")), Value::make_builtin(gfx_tile_anim));
    m.map_set(Value(std::string("grid")), Value::make_builtin(with_area<gfx_grid>));
    m.map_set(Value(std::string("cube")), Value::make_builtin(with_area<gfx_cube>));
    m.map_set(Value(std::string("sphere")), Value::make_builtin(with_area<gfx_sphere>));
    m.map_set(Value(std::string("cylinder")), Value::make_builtin(with_area<gfx_cylinder>));
    m.map_set(Value(std::string("cone")), Value::make_builtin(with_area<gfx_cone>));
    m.map_set(Value(std::string("torus")), Value::make_builtin(with_area<gfx_torus>));
    m.map_set(Value(std::string("plane")), Value::make_builtin(with_area<gfx_plane>));
    m.map_set(Value(std::string("line3d")), Value::make_builtin(with_area<gfx_line3d>));
    m.map_set(Value(std::string("point3d")), Value::make_builtin(with_area<gfx_point3d>));
    m.map_set(Value(std::string("rotateQuat")), Value::make_builtin(with_matrix<gfx_rotate_quat>));
    register_camera(m);
    register_light(m);
    register_models(m);
    register_chunks(m);
    register_quat(m);   // quat / quatAxis / quatEuler (the Quat class, graphics_quat.cpp)
}
