// The baked geometry: what gfx.beginChunk records and the gfx.heightfield patches, kept on the GPU and drawn in one call.
#include "graphics3d_internal.h"
#include "image_module.h"
#include "module_utils.h"
#include <cmath>
#include <limits>
#include <stdexcept>
#include <algorithm>
#include <string>

// BAKED instance groups (retained geometry).
// beginChunk/endChunk record shapes ONCE onto the graphics card; drawChunk redraws them
// every frame in one call per kind of shape, so Ollin no longer has to re-emit each cube every frame
// (per-chunk culling on the script side).

// A call repeats a single mesh: a chunk has as many parts as it holds kinds of shapes.
struct InstPart {
    GpuMesh mesh;
    GpuCopies copies;
};
struct InstGroup {
    std::vector<InstPart> parts;   // empty in a free slot
    Vec3 center;                   // of a sphere that holds it all
    float radius;
    // A gfx.heightfield patch (hf_cols > 0) has one part, whose mesh it owns and which has no copies: it is drawn where it
    // is. The rest is what gfx.terrainHeight reads back: the patch's grid and heights.
    int hf_cols;
    int hf_rows;
    double hf_x;
    double hf_z;
    double hf_cell;
    std::vector<float> hf_heights;
};
static std::vector<InstGroup> s_groups;   // the baked groups (index+1 = id)
static std::vector<int> s_free_groups;    // freed slots, reusable, which bounds s_groups while streaming

// The mesh of a patch was made for it, and goes with it; the solids are shared, and stay.
static void release_group_gpu(InstGroup& g) {
    for (const InstPart& part : g.parts) {
        if (g.hf_cols > 0) {
            mesh_free(part.mesh);
        } else {
            copies_free(part.copies);
        }
    }
    g.parts.clear();
}

// Gives back the transform that beginChunk set aside, and forgets what was recorded.
void close_recording() {
    if (!gfx_ctx.chunk.open)
        return;
    gfx_close_inside(Block::CHUNK);
    gfx_close_level();
    gfx_ctx.chunk = Recording{};
}

// gfx.beginChunk(): starts recording a group of shapes. The gfx.cube(...) calls
// that follow are BAKED, not drawn. To be called in setup, the GL context having to be
// ready, hence after gfx.canvas.
static int gfx_begin_chunk(CallCtx& ctx) {
    // The chunk starts from no transform, whatever the one around it: it is drawn in the scene's coordinates, on frames that
    // know nothing of that one.
    close_recording();
    gfx_open_level(Block::CHUNK);
    gfx_ctx.chunk.open = true;
    return ctx.ret(Value{});
}

static InstGroup build_group(const std::vector<Bucket3D>& recorded) {
    InstGroup g{};
    constexpr float most = std::numeric_limits<float>::max();
    Vec3 low{most, most, most};
    Vec3 high{-most, -most, -most};
    for (const Bucket3D& r : recorded) {
        g.parts.push_back(InstPart{r.mesh, copies_create(r.copies)});
        for (const Mat4& place : r.copies.places) {
            const float* m = place.m;
            // No transform stretches anything by more than the square root of the sum of its squares.
            const float stretch = std::sqrt(dot({m[0], m[1], m[2]}, {m[0], m[1], m[2]}) + dot({m[4], m[5], m[6]}, {m[4], m[5], m[6]}) +
                                            dot({m[8], m[9], m[10]}, {m[8], m[9], m[10]}));
            const float reach = r.mesh.radius * stretch;
            low = {std::min(low.x, m[12] - reach), std::min(low.y, m[13] - reach), std::min(low.z, m[14] - reach)};
            high = {std::max(high.x, m[12] + reach), std::max(high.y, m[13] + reach), std::max(high.z, m[14] + reach)};
        }
    }
    g.center = (low + high) * 0.5f;
    g.radius = std::sqrt(dot(high - low, high - low)) * 0.5f;
    return g;
}

static int group_count(const InstGroup& g) {
    int count = 0;
    for (const InstPart& part : g.parts) {
        count += part.copies.count;
    }
    return count;
}

// Stores a baked group in s_groups, reusing a freed slot when one is available, which
// bounds the growth under endless streaming; otherwise it grows. Returns the 1-based id.
static int place_group(InstGroup g) {
    if (!s_free_groups.empty()) {
        int idx = s_free_groups.back();
        s_free_groups.pop_back();
        s_groups[idx] = std::move(g);
        return idx + 1;
    }
    s_groups.push_back(std::move(g));
    return (int)s_groups.size();
}

// gfx.endChunk(): bakes the recorded shapes and returns a handle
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
    if (gfx_ctx.chunk.open && !gfx_innermost(Block::CHUNK))
        throw std::runtime_error("gfx.endChunk: a 3D block is open, call gfx.end3d first");
    InstGroup g = build_group(gfx_ctx.chunk.opaque);
    InstGroup w = build_group(gfx_ctx.chunk.alpha);
    close_recording();
    int count = group_count(g);
    int count_alpha = group_count(w);
    // No slot for an empty group: freeChunk gives back only the ones that hold something.
    int id_o = count > 0 ? place_group(std::move(g)) : 0;
    int id_w = count_alpha > 0 ? place_group(std::move(w)) : 0;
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
    std::vector<Rgba> tints;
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

    MeshData mesh;
    mesh.positions.reserve((size_t)nv * 3);
    mesh.normals.reserve((size_t)nv * 3);
    mesh.texcoords.resize((size_t)nv * 2);
    mesh.colors = std::move(tints);
    mesh.indices.reserve((size_t)cols * (size_t)rows * 6);
    float y_min = h[0];
    float y_max = h[0];
    for (int j = 0; j <= rows; j++) {
        for (int i = 0; i <= cols; i++) {
            int64_t k = (int64_t)j * stride + i;
            float y = h[(size_t)k];
            y_min = std::min(y_min, y);
            y_max = std::max(y_max, y);
            mesh.positions.insert(mesh.positions.end(), {(float)(ox + i * cell), y, (float)(oz + j * cell)});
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
            const Vec3 n = normalized(Vec3{-dx, 1.0f, -dz});
            mesh.normals.insert(mesh.normals.end(), {n.x, n.y, n.z});
        }
    }
    for (int j = 0; j < rows; j++) {
        for (int i = 0; i < cols; i++) {
            const uint16_t sw = (uint16_t)(j * stride + i);
            const uint16_t se = (uint16_t)(sw + 1);
            const uint16_t nw = (uint16_t)(sw + stride);
            const uint16_t ne = (uint16_t)(nw + 1);
            mesh.indices.insert(mesh.indices.end(), {sw, nw, ne, sw, ne, se});
        }
    }
    InstGroup g{};
    g.parts.push_back(InstPart{mesh_create(mesh), {}});
    g.hf_cols = cols;
    g.hf_rows = rows;
    g.hf_x = ox;
    g.hf_z = oz;
    g.hf_cell = cell;
    g.hf_heights = std::move(h);
    const double half_x = cols * cell / 2.0;
    const double half_z = rows * cell / 2.0;
    const double half_y = (y_max - y_min) / 2.0;
    const double radius = std::sqrt(half_x * half_x + half_z * half_z + half_y * half_y);
    g.center = {(float)(ox + half_x), (y_min + y_max) / 2.0f, (float)(oz + half_z)};
    g.radius = (float)radius;
    int id = place_group(std::move(g));

    Value hd = make_chunk_handle(id, 0, 1, 0);
    hd.map_set(Value(std::string("x")), Value(ox + half_x));
    hd.map_set(Value(std::string("y")), Value((double)(y_min + y_max) / 2.0));
    hd.map_set(Value(std::string("z")), Value(oz + half_z));
    hd.map_set(Value(std::string("r")), Value(radius));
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
static void draw_group(int id, bool alpha) {
    if (id < 1 || id > (int)s_groups.size() || s_groups[id - 1].parts.empty())
        return;
    // The atlas if there is one (tiles >= 0 sample it), otherwise plain colours.
    // CONTRACT: with a tileset active, give a tile to EVERY cube of the chunk — a cube with
    // tile -1 would sample the atlas at its own texture coordinates (tile 0) instead of a plain colour.
    const SolidTexture atlas = image_solid_texture(gfx_atlas.atlas);
    gfx_draw_group({id, alpha, gfx_lighting, gfx_atlas.sheet, atlas, alpha ? Blend::ALPHA : gfx_ctx.style.blend});
}

bool group_throws(const BakedGroup& group) {
    const InstGroup& g = s_groups[group.id - 1];
    return shadows_take(g.center, g.radius);
}

void draw_group_parts(const BakedGroup& group) {
    const InstGroup& g = s_groups[group.id - 1];
    for (const InstPart& part : g.parts) {
        if (g.hf_cols > 0) {
            solids_draw(part.mesh, group.atlas);
        } else {
            solids_draw(part.mesh, group.atlas, part.copies);
        }
    }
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
    draw_group((int)idv.as_int(), false);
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
    draw_group((int)idv.as_int(), true);
    return ctx.ret(Value{});
}

// gfx.freeChunk(handle): frees a baked group (an unloaded distant chunk) from the
// graphics card. The handle becomes a no-op when drawn. This is what makes an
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
    gfx_draw_waiting_group(id);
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

// Before the window closes: the script bakes them again in setup, on the next run.
void reset3d_chunks() {
    for (auto& g : s_groups) {
        release_group_gpu(g);
    }
    s_groups.clear();
    s_free_groups.clear();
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
