// The baked geometry: what gfx.beginChunk records and the gfx.heightfield patches, kept on the GPU and drawn in one call.
#include "graphics3d_internal.h"
#include "module_utils.h"
#include <raymath.h>
#include <rlgl.h>
#include <cmath>
#include <stdexcept>
#include <algorithm>
#include <string>

// BAKED instance groups (retained geometry).
// beginChunk/endChunk record shapes ONCE into persistent VBOs; drawChunk redraws them
// every frame in one call per kind of shape, so Ollin no longer has to re-emit each cube every frame
// (per-chunk culling on the script side).
static std::vector<Bucket3D> s_rec_opaque;
static std::vector<Bucket3D> s_rec_alpha;   // the instances whose colour is transparent (alpha < 1, water for one)

// An instanced draw repeats a single mesh: a chunk has as many parts as it holds kinds of shapes.
struct InstPart {
    Mesh mesh;
    unsigned int vbo_x;   // the transforms VBO, persistent
    unsigned int vbo_c;   // the colours VBO, persistent
    unsigned int vbo_t;   // the tiles VBO, persistent, 3 floats per instance
    int count;
};
struct InstGroup {
    std::vector<InstPart> parts;   // empty in a free slot
    // A gfx.heightfield patch (hf_cols > 0) has one part, whose mesh it owns; it draws the shared
    // identity-instance buffers (s_hf_vbo_x and the two others, never unloaded per group) and had its instance
    // attributes bound into the mesh's VAO once, at creation. The rest is what gfx.terrainHeight reads back: the patch's grid and heights.
    int hf_cols;
    int hf_rows;
    double hf_x;
    double hf_z;
    double hf_cell;
    std::vector<float> hf_heights;
};
static std::vector<InstGroup> s_groups;   // the baked groups (index+1 = id)
// The ONE instance every heightfield patch draws (identity transform, white, no tile): its three
// instance buffers are made once and shared by all patches, instead of three tiny buffers each.
static unsigned int s_hf_vbo_x = 0, s_hf_vbo_c = 0, s_hf_vbo_t = 0;
static std::vector<int> s_free_groups;    // freed slots, reusable, which bounds s_groups while streaming

// Gives a group's GPU buffers back and forgets them. The heightfield patches' instance buffers are the
// shared ones and stay; their mesh was built for the patch, so it goes with it (the unit cubes, shared,
// never do).
static void release_group_gpu(InstGroup& g) {
    for (InstPart& part : g.parts) {
        if (g.hf_cols > 0) {
            UnloadMesh(part.mesh);
        } else {
            rlUnloadVertexBuffer(part.vbo_x);
            rlUnloadVertexBuffer(part.vbo_c);
            rlUnloadVertexBuffer(part.vbo_t);
        }
    }
    g.parts.clear();
}

// Gives back the transform that beginChunk set aside, and forgets what was recorded.
void close_recording() {
    if (gfx_ctx.view3d.recording) {
        gfx_close_level();
    }
    gfx_ctx.view3d.recording = false;
    s_rec_opaque.clear();
    s_rec_alpha.clear();
}

// gfx.beginChunk(): starts recording a group of shapes. The gfx.cube(...) calls
// that follow are BAKED, not drawn. To be called in setup, the GL context having to be
// ready, hence after gfx.canvas.
static int gfx_begin_chunk(CallCtx& ctx) {
    // As in begin3d, the push opens rlgl's transform mode. The chunk starts from the identity whatever the
    // transform around it: it is drawn in the scene's coordinates, on frames that know nothing of that one.
    close_recording();
    gfx_need_level("gfx.beginChunk");
    gfx_open_level();
    rlLoadIdentity();
    gfx_ctx.view3d.recording = true;
    return ctx.ret(Value{});
}

// Builds an InstGroup (persistent VBOs) from what was recorded.
static InstGroup build_group(const std::vector<Bucket3D>& recorded) {
    InstGroup g{};
    for (const Bucket3D& r : recorded) {
        int count = (int)r.xforms.size();
        std::vector<float16> xf(count);
        for (int i = 0; i < count; i++) {
            xf[i] = MatrixToFloatV(r.xforms[i]);
        }
        InstPart part{};
        part.mesh = r.mesh;
        part.count = count;
        part.vbo_x = rlLoadVertexBuffer(xf.data(), count * (int)sizeof(float16), false);
        part.vbo_c = rlLoadVertexBuffer(r.colors.data(), count * 4 * (int)sizeof(float), false);
        part.vbo_t = rlLoadVertexBuffer(r.tiles.data(), count * 3 * (int)sizeof(float), false);
        g.parts.push_back(part);
    }
    return g;
}

static int group_count(const InstGroup& g) {
    int count = 0;
    for (const InstPart& part : g.parts) {
        count += part.count;
    }
    return count;
}

// Stores a baked group in s_groups, reusing a freed slot when one is available, which
// bounds the growth under endless streaming; otherwise it grows. Returns the 1-based id.
static int place_group(const InstGroup& g) {
    if (!s_free_groups.empty()) {
        int idx = s_free_groups.back();
        s_free_groups.pop_back();
        s_groups[idx] = g;
        return idx + 1;
    }
    s_groups.push_back(g);
    return (int)s_groups.size();
}

// gfx.endChunk(): bakes the recorded shapes into persistent VBOs and returns a handle
// { id, idw, count, wcount }. `id` is the OPAQUE group, `idw` the TRANSPARENT one (water,
// idw = 0 if there is none). It is redrawn every frame: drawChunk (opaque), then, after
// ALL the opaque, drawChunkAlpha (water).
// The handle a script holds for a baked group: the slot ids drawChunk, drawChunkAlpha and freeChunk
// read (the opaque group, the transparent one, 0 for none), and how many instances each holds.
static Value make_chunk_handle(int id, int id_alpha, int count, int count_alpha) {
    Value h = Value::make_map();
    h.map_set(Value(std::string("id")), Value((int64_t)id));
    h.map_set(Value(std::string("idw")), Value((int64_t)id_alpha));
    h.map_set(Value(std::string("count")), Value((int64_t)count));
    h.map_set(Value(std::string("wcount")), Value((int64_t)count_alpha));
    return h;
}

static int gfx_end_chunk(CallCtx& ctx) {
    InstGroup g = build_group(s_rec_opaque);
    InstGroup w = build_group(s_rec_alpha);
    close_recording();
    int count = group_count(g);
    int count_alpha = group_count(w);
    // No slot for an empty group: freeChunk gives back only the ones that hold something.
    int id_o = count > 0 ? place_group(g) : 0;
    int id_w = count_alpha > 0 ? place_group(w) : 0;
    return ctx.ret(make_chunk_handle(id_o, id_w, count, count_alpha));
}

// gfx.heightfield({cols, rows, x, z, cell, heights, [slopesX, slopesZ, colors]}): a retained
// terrain patch, ONE mesh with four vertices per cell shared with its neighbours, instead of one
// cube per cell (24 vertices, of which only the top four are ever seen). (cols+1)*(rows+1) vertices,
// row by row along x then z, the first at world (x, z) and `cell` apart; `heights`, the optional
// `slopesX`/`slopesZ` (dh/dx, dh/dz per world unit — the vertex normal is (-sx, 1, -sz), so patches
// that hand the same slopes to a shared edge are lit as one surface) and the optional `colors`
// (Color instances, interpolated across the triangles) are flat arrays of that many values. Without
// slopes they are taken from the heights by central differences, which is only seamless inside one
// patch. Each cell is two triangles split on the diagonal from its (-x,-z) corner to its (+x,+z)
// corner — the top face of the unit cube, so a height read back from the same corners (bilinear
// across that triangulation) is exactly what is drawn. The result is a chunk handle: drawChunk,
// freeChunk and inFrustum work on it, and it carries its bounding sphere as x, y, z, r.
static int gfx_heightfield(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    const char* fn = "gfx.heightfield";
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.heightfield: expected a map {cols, rows, x, z, cell, heights, ...}");
    }
    const Value& o = args[0];
    auto num = [&](const char* k) -> double {
        Value v = o.map_get(Value(std::string(k)));
        if (!v.is_number()) {
            throw std::runtime_error(std::string(fn) + ": '" + k + "' must be a number");
        }
        return v.as_num();
    };
    auto arr = [&](const char* k, bool required) -> Value {
        Value v = o.map_get(Value(std::string(k)));
        if (v.is_nil() && !required) {
            return v;
        }
        if (!v.is_array()) {
            throw std::runtime_error(std::string(fn) + ": '" + k + "' must be an array");
        }
        return v;
    };
    double cols_d = num("cols");
    double rows_d = num("rows");
    double ox = num("x");
    double oz = num("z");
    double cell = num("cell");
    // Range-checked as doubles first: casting an absurd value to int is undefined.
    if (!(cols_d >= 1.0 && cols_d <= 65535.0) || !(rows_d >= 1.0 && rows_d <= 65535.0) || !(cell > 0.0)) {
        throw std::runtime_error(
            "gfx.heightfield: cols and rows must be between 1 and 65535 and cell positive");
    }
    int cols = (int)cols_d;
    int rows = (int)rows_d;
    int64_t nv = (int64_t)(cols + 1) * (rows + 1);
    if (nv > 65535) {
        throw std::runtime_error("gfx.heightfield: at most 65535 vertices per patch (a mesh indexes with 16 bits), got " +
                                 std::to_string(nv));
    }
    Value heights = arr("heights", true);
    Value sx = arr("slopesX", false);
    Value sz = arr("slopesZ", false);
    Value cols_v = arr("colors", false);
    auto check = [&](const Value& v, const char* k) {
        if (!v.is_nil() && v.array_size() != nv) {
            throw std::runtime_error(std::string(fn) + ": '" + k + "' needs " + std::to_string(nv) + " values, got " +
                                     std::to_string(v.array_size()));
        }
    };
    check(heights, "heights");
    check(sx, "slopesX");
    check(sz, "slopesZ");
    check(cols_v, "colors");
    if (sx.is_nil() != sz.is_nil()) {
        throw std::runtime_error("gfx.heightfield: give both slopesX and slopesZ, or neither");
    }

    int stride = cols + 1;
    // Everything a script can get wrong is read and checked BEFORE the mesh arrays are allocated: a
    // throw afterwards would leak them.
    auto floats = [&](const Value& v, const char* k) {
        std::vector<float> out;
        if (v.is_nil()) {
            return out;
        }
        out.resize((size_t)nv);
        for (int64_t i = 0; i < nv; i++) {
            Value e = v.array_get(i + 1);
            if (!e.is_number()) {
                throw std::runtime_error(std::string(fn) + ": '" + k + "' must hold numbers only");
            }
            out[(size_t)i] = (float)e.as_num();
        }
        return out;
    };
    std::vector<float> h = floats(heights, "heights");
    std::vector<float> slope_x = floats(sx, "slopesX");
    std::vector<float> slope_z = floats(sz, "slopesZ");
    auto height_at = [&](int i, int j) { return h[(size_t)(j * stride + i)]; };
    std::vector<Color> tints;
    if (!cols_v.is_nil()) {
        tints.resize((size_t)nv);
        for (int64_t i = 0; i < nv; i++) {
            Value c = cols_v.array_get(i + 1);
            if (!is_color_arg(&c, 1, 0)) {
                throw std::runtime_error("gfx.heightfield: 'colors' must hold Color objects only");
            }
            tints[(size_t)i] = gfx_to_color(c);
        }
    }

    Mesh mesh{};
    mesh.vertexCount = (int)nv;
    mesh.triangleCount = cols * rows * 2;
    mesh.vertices = (float*)RL_MALLOC((size_t)nv * 3 * sizeof(float));
    mesh.normals = (float*)RL_MALLOC((size_t)nv * 3 * sizeof(float));
    mesh.texcoords = (float*)RL_CALLOC((size_t)nv * 2, sizeof(float));
    mesh.colors = (unsigned char*)RL_MALLOC((size_t)nv * 4);
    mesh.indices = (unsigned short*)RL_MALLOC((size_t)mesh.triangleCount * 3 * sizeof(unsigned short));
    float y_min = h[0];
    float y_max = h[0];
    for (int j = 0; j <= rows; j++) {
        for (int i = 0; i <= cols; i++) {
            int64_t k = (int64_t)j * stride + i;
            float y = h[(size_t)k];
            y_min = std::min(y_min, y);
            y_max = std::max(y_max, y);
            mesh.vertices[k * 3] = (float)(ox + i * cell);
            mesh.vertices[k * 3 + 1] = y;
            mesh.vertices[k * 3 + 2] = (float)(oz + j * cell);
            float dx;
            float dz;
            if (!slope_x.empty()) {
                dx = slope_x[(size_t)k];
                dz = slope_z[(size_t)k];
            } else {
                int il = std::max(i - 1, 0);
                int ir = std::min(i + 1, cols);
                int jl = std::max(j - 1, 0);
                int jr = std::min(j + 1, rows);
                dx = (height_at(ir, j) - height_at(il, j)) / (float)((ir - il) * cell);
                dz = (height_at(i, jr) - height_at(i, jl)) / (float)((jr - jl) * cell);
            }
            Vector3 n = Vector3Normalize(Vector3{-dx, 1.0f, -dz});
            mesh.normals[k * 3] = n.x;
            mesh.normals[k * 3 + 1] = n.y;
            mesh.normals[k * 3 + 2] = n.z;
            Color c = tints.empty() ? WHITE : tints[(size_t)k];
            mesh.colors[k * 4] = c.r;
            mesh.colors[k * 4 + 1] = c.g;
            mesh.colors[k * 4 + 2] = c.b;
            mesh.colors[k * 4 + 3] = c.a;
        }
    }
    size_t t = 0;
    for (int j = 0; j < rows; j++) {
        for (int i = 0; i < cols; i++) {
            unsigned short sw = (unsigned short)(j * stride + i);
            unsigned short se = (unsigned short)(sw + 1);
            unsigned short nw = (unsigned short)(sw + stride);
            unsigned short ne = (unsigned short)(nw + 1);
            mesh.indices[t++] = sw;
            mesh.indices[t++] = nw;
            mesh.indices[t++] = ne;
            mesh.indices[t++] = sw;
            mesh.indices[t++] = ne;
            mesh.indices[t++] = se;
        }
    }
    UploadMesh(&mesh, false);

    // One instance at the identity, the same for every patch (they already hold world positions):
    // its buffers are shared, and bound into this mesh's VAO ONCE here instead of at every draw.
    if (s_hf_vbo_x == 0) {
        float16 identity = MatrixToFloatV(MatrixIdentity());
        float white[4] = {1.0f, 1.0f, 1.0f, 1.0f};
        float no_tile[3] = {-1.0f, -1.0f, -1.0f};
        s_hf_vbo_x = rlLoadVertexBuffer(&identity, (int)sizeof(float16), false);
        s_hf_vbo_c = rlLoadVertexBuffer(white, (int)sizeof(white), false);
        s_hf_vbo_t = rlLoadVertexBuffer(no_tile, (int)sizeof(no_tile), false);
    }
    load_lit_shader();
    InstGroup g{};
    g.parts.push_back(InstPart{mesh, s_hf_vbo_x, s_hf_vbo_c, s_hf_vbo_t, 1});
    lit_bind_instances(mesh.vaoId, s_hf_vbo_x, s_hf_vbo_c, s_hf_vbo_t);
    g.hf_cols = cols;
    g.hf_rows = rows;
    g.hf_x = ox;
    g.hf_z = oz;
    g.hf_cell = cell;
    g.hf_heights = h;
    int id = place_group(g);

    double half_x = cols * cell / 2.0;
    double half_z = rows * cell / 2.0;
    double half_y = (y_max - y_min) / 2.0;
    Value hd = make_chunk_handle(id, 0, 1, 0);
    hd.map_set(Value(std::string("x")), Value(ox + half_x));
    hd.map_set(Value(std::string("y")), Value((double)(y_min + y_max) / 2.0));
    hd.map_set(Value(std::string("z")), Value(oz + half_z));
    hd.map_set(Value(std::string("r")), Value(std::sqrt(half_x * half_x + half_z * half_z + half_y * half_y)));
    return ctx.ret(hd);
}

// gfx.terrainHeight(x, z): the height of the heightfield patches at (x, z), read from the very
// triangles that are drawn — a cell is two triangles split on the diagonal from its (-x,-z) corner to
// its (+x,+z) corner, so the height is linear inside each of them. nil when no live patch covers the
// point. A script that stands something on the ground asks this instead of reproducing the
// triangulation: the two can never disagree.
static int gfx_terrain_height(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    double x = num_arg(args, argc, 0, "gfx.terrainHeight");
    double z = num_arg(args, argc, 1, "gfx.terrainHeight");
    for (const InstGroup& g : s_groups) {
        if (g.hf_cols <= 0) {
            continue;
        }
        double u = (x - g.hf_x) / g.hf_cell;
        double v = (z - g.hf_z) / g.hf_cell;
        if (!(u >= 0.0 && v >= 0.0 && u <= g.hf_cols && v <= g.hf_rows)) {
            continue;
        }
        int i = std::min((int)u, g.hf_cols - 1);
        int j = std::min((int)v, g.hf_rows - 1);
        double fu = u - i;
        double fv = v - j;
        int stride = g.hf_cols + 1;
        double sw = g.hf_heights[(size_t)(j * stride + i)];
        double se = g.hf_heights[(size_t)(j * stride + i + 1)];
        double nw = g.hf_heights[(size_t)((j + 1) * stride + i)];
        double ne = g.hf_heights[(size_t)((j + 1) * stride + i + 1)];
        double y = fv >= fu ? sw + fu * (ne - nw) + fv * (nw - sw) : sw + fu * (se - sw) + fv * (ne - se);
        return ctx.ret(Value(y));
    }
    return ctx.ret(Value{});
}

// Draws the baked group of this id, one instanced, lit call per part; nothing for an id that has been freed.
static void draw_group(int id) {
    if (id < 1 || id > (int)s_groups.size() || s_groups[id - 1].parts.empty() || !lit_begin_draw()) {
        return;
    }
    const InstGroup& g = s_groups[id - 1];
    for (const InstPart& part : g.parts) {
        if (g.hf_cols <= 0) {
            lit_bind_instances(part.mesh.vaoId, part.vbo_x, part.vbo_c, part.vbo_t);
        }
        // The atlas is bound if declared (tiles >= 0 sample it), otherwise white (plain colour).
        // CONTRACT: with a tileset active, give a tile to EVERY cube of the chunk — a cube with
        // tile -1 would sample the atlas at fragTexCoord (tile 0) instead of a plain colour.
        lit_draw_instanced(part.mesh, gfx_atlas.atlas, part.count, gfx_atlas.flipped);
    }
    rlDisableShader();
}

// gfx.drawChunk(handle): redraws a baked group. To be
// called INSIDE a begin3d block. It re-emits NO cube from Ollin.
static int gfx_draw_chunk(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.drawChunk: expected a chunk handle (gfx.endChunk)");
    }
    Value idv = args[0].map_get(Value(std::string("id")));
    if (!idv.is_integer()) {
        throw std::runtime_error("gfx.drawChunk: invalid chunk handle");
    }
    draw_group((int)idv.as_int());
    return ctx.ret(Value{});
}

// gfx.drawChunkAlpha(handle): draws the chunk's TRANSPARENT group (water) in alpha
// blending, so the opaque background already drawn shows through. Depth test and write
// are kept, so the water surface occludes itself cleanly, with no accumulation between
// layers. To be called INSIDE begin3d AFTER drawing ALL the chunks' opaque parts.
static int gfx_draw_chunk_alpha(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        return ctx.ret(Value{});
    }
    Value idv = args[0].map_get(Value(std::string("idw")));
    if (!idv.is_integer()) {
        return ctx.ret(Value{});
    }
    BeginBlendMode(BLEND_ALPHA);
    draw_group((int)idv.as_int());
    gfx_apply_blend_mode();
    return ctx.ret(Value{});
}

// gfx.freeChunk(handle): frees a baked group's VBOs (an unloaded distant chunk),
// reclaiming GPU memory. The handle becomes a no-op when drawn. This is what makes an
// ENDLESS world possible: the chunks around the player are baked, the others freed.
static void free_group_by_id(Value& handle, const char* key) {
    Value idv = handle.map_get(Value(std::string(key)));
    if (!idv.is_integer()) {
        return;
    }
    int id = (int)idv.as_int();
    if (id < 1 || id > (int)s_groups.size()) {
        return;
    }
    InstGroup& g = s_groups[id - 1];
    // An empty slot is in the pool already: freeing a handle twice must not put it there twice.
    if (g.parts.empty()) {
        return;
    }
    release_group_gpu(g);
    g = InstGroup{};
    s_free_groups.push_back(id - 1);
}

static int gfx_free_chunk(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        return ctx.ret(Value{});
    }
    free_group_by_id(args[0], "id");    // the opaque group
    free_group_by_id(args[0], "idw");   // the transparent group (water)
    return ctx.ret(Value{});
}

// Before the GL context goes: the script bakes them again in setup, on the next run.
void reset3d_chunks() {
    for (auto& g : s_groups) {
        release_group_gpu(g);
    }
    if (s_hf_vbo_x) {
        rlUnloadVertexBuffer(s_hf_vbo_x);
        rlUnloadVertexBuffer(s_hf_vbo_c);
        rlUnloadVertexBuffer(s_hf_vbo_t);
        s_hf_vbo_x = 0;
        s_hf_vbo_c = 0;
        s_hf_vbo_t = 0;
    }
    s_groups.clear();
    s_free_groups.clear();
    close_recording();
}

std::vector<Bucket3D>& recorded_shapes(bool transparent) {
    return transparent ? s_rec_alpha : s_rec_opaque;
}

void register_chunks(Value& m) {
    m.map_set(Value(std::string("heightfield")), Value::make_builtin(with_area<gfx_heightfield>));
    m.map_set(Value(std::string("terrainHeight")), Value::make_builtin(gfx_terrain_height));
    m.map_set(Value(std::string("beginChunk")), Value::make_builtin(with_area<gfx_begin_chunk>));
    m.map_set(Value(std::string("endChunk")), Value::make_builtin(with_area<gfx_end_chunk>));
    m.map_set(Value(std::string("drawChunk")), Value::make_builtin(with_area<gfx_draw_chunk>));
    m.map_set(Value(std::string("drawChunkAlpha")), Value::make_builtin(with_area<gfx_draw_chunk_alpha>));
    m.map_set(Value(std::string("freeChunk")), Value::make_builtin(with_area<gfx_free_chunk>));
}
