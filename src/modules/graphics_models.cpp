// The imported 3D models.
#include "graphics3d_internal.h"
#include "module_utils.h"
#include "../paths.h"
#include <cmath>
#include <cstdio>
#include <map>
#include <stdexcept>
#include <string>

struct PendingModel {
    std::vector<unsigned char> bytes;
    std::string ext;   // with the dot, e.g. ".obj"
};
static std::map<std::string, PendingModel> s_model_bytes;   // the preloaded bytes, by name
static std::map<std::string, Model> s_model_cache;          // the models loaded into the GPU, lazily

// External models (OBJ, GLTF…).
// raylib has no LoadModel from memory, so we store the preloaded BYTES by name and, on
// first use (once the GL context is ready), write them to the FS and call LoadModel.
// The GPU load is LAZY (after gfx.canvas, hence after InitWindow) and cached. The
// rendering reuses the batcher: draw_model pushes the model's meshes as instances, so
// they get the same lighting, fill and instancing as the primitives.

// Preloading from JS or native code: keeps the raw bytes, the GPU load being deferred.
void model_preload_bytes(const std::string& name, std::vector<unsigned char> bytes, const std::string& ext) {
    s_model_bytes[name] = PendingModel{std::move(bytes), ext};
}

void model_preload_reset() {
    s_model_bytes.clear();
}

// Fetches the model `name`, loading it into the GPU on demand. It looks in the cache,
// then in the preloaded bytes (write to the FS, then LoadModel), then as a direct file
// path (native, or an asset written into MEMFS). Returns nullptr if not found or unreadable.
static Model* model_get(const std::string& name) {
    auto c = s_model_cache.find(name);
    if (c != s_model_cache.end()) {
        return &c->second;
    }
    Model m{};
    auto p = s_model_bytes.find(name);
    if (p != s_model_bytes.end()) {
        // raylib's LoadModel reads a FILE, so we write the bytes into the FS (MEMFS on WASM),
        // load them, then clean up the working file.
        std::string path = std::string("ollin_model") + p->second.ext;
        FILE* f = fopen(path.c_str(), "wb");
        if (!f) {
            return nullptr;
        }
        fwrite(p->second.bytes.data(), 1, p->second.bytes.size(), f);
        fclose(f);
        m = LoadModel(path.c_str());
        remove(path.c_str());
    } else {
        // Straight from a path (native, or an asset in MEMFS), searched where asset_candidates
        // says. The file is PROBED before being loaded: a failed LoadModel still allocates a
        // default material to undo, and writes a warning of its own.
        for (const std::string& path : asset_candidates(name)) {
            if (!FileExists(path.c_str()))
                continue;
            m = LoadModel(path.c_str());
            if (m.meshCount > 0)
                break;
            UnloadModel(m);   // the file exists but does not load: try the next place
            m = Model{};
        }
    }
    if (m.meshCount <= 0) {
        UnloadModel(m);
        return nullptr;
    }
    s_model_cache[name] = m;
    return &s_model_cache[name];
}

// gfx.model(name): returns a handle {name} to a preloaded model (or a loadable path).
// It triggers the load, and raises an error if the model cannot be found.
static int gfx_model(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_string()) {
        throw std::runtime_error("gfx.model: expected a model name (string)");
    }
    const std::string& name = args[0].as_string();
    if (!model_get(name)) {
        throw std::runtime_error("gfx.model: model not found or unreadable: " + name);
    }
    Value h = Value::make_map();
    h.map_set(Value(std::string("name")), Value(name));
    return ctx.ret(h);
}

// gfx.drawModel(handle [, x, y, z [, scale]]): inside a begin3d block, pushes the
// model's meshes as instances (current transform · translate · scale, tint = fill), hence
// the batcher's lighting and instancing.
static int gfx_draw_model(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.drawModel: expected a model handle (gfx.model)");
    }
    Value name_v = args[0].map_get(Value(std::string("name")));
    if (!name_v.is_string()) {
        throw std::runtime_error("gfx.drawModel: invalid model handle");
    }
    Model* mdl = model_get(name_v.as_string());
    if (!mdl) {
        throw std::runtime_error("gfx.drawModel: model not found: " + name_v.as_string());
    }
    float x = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.drawModel") : 0.0f;
    float y = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.drawModel") : 0.0f;
    float z = argc > 3 ? (float)num_arg(args, argc, 3, "gfx.drawModel") : 0.0f;
    float s = argc > 4 ? (float)num_arg(args, argc, 4, "gfx.drawModel") : 1.0f;
    Vector3 pos{x, y, z};
    Vector3 size{s, s, s};
    // fill is a GLOBAL tint (a multiplier): a white fill leaves the model its own colours and
    // textures, a coloured fill tints it.
    Color fill = gfx_ctx.style.has_fill ? gfx_ctx.style.fill : WHITE;
    for (int i = 0; i < mdl->meshCount; i++) {
        // The mesh's material (GLB/GLTF): diffuse texture plus base colour.
        unsigned int texId = gfx_ctx.style.tex3d;   // by default the current 3D texture, or white
        Color base = WHITE;
        int mi = mdl->meshMaterial ? mdl->meshMaterial[i] : 0;
        if (mdl->materials && mi >= 0 && mi < mdl->materialCount) {
            const MaterialMap& diff = mdl->materials[mi].maps[MATERIAL_MAP_DIFFUSE];
            if (diff.texture.id != 0) {
                texId = diff.texture.id;   // the material's texture, which wins
            }
            base = diff.color;             // baseColorFactor (glTF); white by default, as for OBJ
        }
        // tint = the material's base colour times fill, component by component.
        Color tint{(unsigned char)(base.r * fill.r / 255), (unsigned char)(base.g * fill.g / 255),
                   (unsigned char)(base.b * fill.b / 255), (unsigned char)(base.a * fill.a / 255)};
        push_instance(mdl->meshes[i], texId, pos, size, tint);
    }
    return ctx.ret(Value{});
}

// gfx.modelSize(handle): the model's dimensions (its bounding box), as a map
// { w, h, d, cx, cy, cz, radius }, radius being that of the bounding sphere (half the
// diagonal). To be called ONCE: walking the vertices is not free.
static int gfx_model_size(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.modelSize: expected a model handle (gfx.model)");
    }
    Value name_v = args[0].map_get(Value(std::string("name")));
    if (!name_v.is_string()) {
        throw std::runtime_error("gfx.modelSize: invalid model handle");
    }
    Model* mdl = model_get(name_v.as_string());
    if (!mdl) {
        throw std::runtime_error("gfx.modelSize: model not found: " + name_v.as_string());
    }
    BoundingBox bb = GetModelBoundingBox(*mdl);
    float w = bb.max.x - bb.min.x;
    float h = bb.max.y - bb.min.y;
    float d = bb.max.z - bb.min.z;
    Value r = Value::make_map();
    r.map_set(Value(std::string("w")), Value((double)w));
    r.map_set(Value(std::string("h")), Value((double)h));
    r.map_set(Value(std::string("d")), Value((double)d));
    r.map_set(Value(std::string("cx")), Value((double)((bb.min.x + bb.max.x) * 0.5f)));
    r.map_set(Value(std::string("cy")), Value((double)((bb.min.y + bb.max.y) * 0.5f)));
    r.map_set(Value(std::string("cz")), Value((double)((bb.min.z + bb.max.z) * 0.5f)));
    r.map_set(Value(std::string("radius")), Value((double)(0.5f * std::sqrt(w * w + h * h + d * d))));
    return ctx.ret(r);
}

// Before the GL context goes: they are loaded again from their bytes on the next use.
void reset3d_models() {
    for (auto& kv : s_model_cache) {
        UnloadModel(kv.second);
    }
    s_model_cache.clear();
}

void register_models(Value& m) {
    m.map_set(Value(std::string("model")), Value::make_builtin(with_area<gfx_model>));
    m.map_set(Value(std::string("drawModel")), Value::make_builtin(with_area<gfx_draw_model>));
    m.map_set(Value(std::string("modelSize")), Value::make_builtin(with_area<gfx_model_size>));
}
