// The imported 3D models.
#include "graphics3d_internal.h"
#include "module_utils.h"
#include "../paths.h"
#include "platform/model_file.h"
#include <algorithm>
#include <cmath>
#include <fstream>
#include <map>
#include <stdexcept>
#include <string>

struct PendingModel {
    std::vector<unsigned char> bytes;
    std::string ext;   // with the dot, e.g. ".obj"
};
static std::map<std::string, PendingModel> s_model_bytes;   // the preloaded bytes, by name

// A model on the GPU, ready to be drawn.
struct LoadedModel {
    struct Part {
        GpuMesh mesh;
        unsigned int texture;   // 0 for none
        Rgba color;
    };
    std::vector<Part> parts;
    std::vector<GpuTexture> textures;
    Vec3 low;    // the corners of the box around it
    Vec3 high;
};
static std::map<std::string, LoadedModel> s_model_cache;   // loaded on the first use, once there is a drawing area

// Preloading from JS or native code: keeps the raw bytes, the GPU load being deferred.
void model_preload_bytes(const std::string& name, std::vector<unsigned char> bytes, const std::string& ext) {
    s_model_bytes[name] = PendingModel{std::move(bytes), ext};
}

void model_preload_reset() {
    s_model_bytes.clear();
}

static void grow_box(LoadedModel& model, const std::vector<float>& positions, bool first) {
    for (size_t i = 0; i + 2 < positions.size(); i += 3) {
        const Vec3 p{positions[i], positions[i + 1], positions[i + 2]};
        if (first && i == 0) {
            model.low = p;
            model.high = p;
        }
        model.low = Vec3{std::min(model.low.x, p.x), std::min(model.low.y, p.y), std::min(model.low.z, p.z)};
        model.high = Vec3{std::max(model.high.x, p.x), std::max(model.high.y, p.y), std::max(model.high.z, p.z)};
    }
}

static LoadedModel load_model(const ModelFile& file) {
    LoadedModel out;
    out.textures = file.textures;
    for (const ModelPart& part : file.parts) {
        grow_box(out, part.mesh.positions, out.parts.empty());
        out.parts.push_back({mesh_create(part.mesh), part.texture.id, part.color});
    }
    return out;
}

// The model `name`: already loaded, or from the preloaded bytes, or from a file, searched where asset_candidates says.
// nullptr when it is not found or not readable.
static const LoadedModel* model_get(const std::string& name) {
    auto c = s_model_cache.find(name);
    if (c != s_model_cache.end())
        return &c->second;
    ModelFile file;
    auto p = s_model_bytes.find(name);
    if (p != s_model_bytes.end()) {
        file = model_read(p->second.bytes, p->second.ext);
    } else {
        for (const std::string& path : asset_candidates(name)) {
            if (file.parts.empty() && std::ifstream(path).good())
                file = model_read(path);
        }
    }
    if (file.parts.empty())
        return nullptr;
    return &(s_model_cache[name] = load_model(file));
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
    const LoadedModel* mdl = model_get(name_v.as_string());
    if (!mdl) {
        throw std::runtime_error("gfx.drawModel: model not found: " + name_v.as_string());
    }
    float x = argc > 1 ? (float)num_arg(args, argc, 1, "gfx.drawModel") : 0.0f;
    float y = argc > 2 ? (float)num_arg(args, argc, 2, "gfx.drawModel") : 0.0f;
    float z = argc > 3 ? (float)num_arg(args, argc, 3, "gfx.drawModel") : 0.0f;
    float s = argc > 4 ? (float)num_arg(args, argc, 4, "gfx.drawModel") : 1.0f;
    Vec3 pos{x, y, z};
    Vec3 size{s, s, s};
    // fill is a GLOBAL tint (a multiplier): a white fill leaves the model its own colours and
    // textures, a coloured fill tints it.
    const Rgba fill = gfx_ctx.style.has_fill ? gfx_ctx.style.fill : k_white;
    for (const LoadedModel::Part& part : mdl->parts) {
        const Rgba base = part.color;
        const Rgba tint{(unsigned char)(base.r * fill.r / 255), (unsigned char)(base.g * fill.g / 255),
                   (unsigned char)(base.b * fill.b / 255), (unsigned char)(base.a * fill.a / 255)};
        push_instance(part.mesh, part.texture, pos, size, tint);
    }
    return ctx.ret(Value{});
}

// gfx.modelSize(handle): the model's dimensions (its bounding box), as a map
// { w, h, d, cx, cy, cz, radius }, radius being that of the bounding sphere (half the
// diagonal).
static int gfx_model_size(CallCtx& ctx) {
    Value* args = ctx.args; int argc = ctx.argc;
    if (argc < 1 || !args[0].is_map()) {
        throw std::runtime_error("gfx.modelSize: expected a model handle (gfx.model)");
    }
    Value name_v = args[0].map_get(Value(std::string("name")));
    if (!name_v.is_string()) {
        throw std::runtime_error("gfx.modelSize: invalid model handle");
    }
    const LoadedModel* mdl = model_get(name_v.as_string());
    if (!mdl) {
        throw std::runtime_error("gfx.modelSize: model not found: " + name_v.as_string());
    }
    float w = mdl->high.x - mdl->low.x;
    float h = mdl->high.y - mdl->low.y;
    float d = mdl->high.z - mdl->low.z;
    Value r = Value::make_map();
    r.map_set(Value(std::string("w")), Value((double)w));
    r.map_set(Value(std::string("h")), Value((double)h));
    r.map_set(Value(std::string("d")), Value((double)d));
    r.map_set(Value(std::string("cx")), Value((double)((mdl->low.x + mdl->high.x) * 0.5f)));
    r.map_set(Value(std::string("cy")), Value((double)((mdl->low.y + mdl->high.y) * 0.5f)));
    r.map_set(Value(std::string("cz")), Value((double)((mdl->low.z + mdl->high.z) * 0.5f)));
    r.map_set(Value(std::string("radius")), Value((double)(0.5f * std::sqrt(w * w + h * h + d * d))));
    return ctx.ret(r);
}

// Before the window closes: they are loaded again from their bytes on the next use.
void reset3d_models() {
    for (auto& kv : s_model_cache) {
        for (const LoadedModel::Part& part : kv.second.parts)
            mesh_free(part.mesh);
        for (const GpuTexture& texture : kv.second.textures)
            texture_free(texture);
    }
    s_model_cache.clear();
}

void register_models(Value& m) {
    m.map_set(Value(std::string("model")), Value::make_builtin(with_area<gfx_model>));
    m.map_set(Value(std::string("drawModel")), Value::make_builtin(with_area<gfx_draw_model>));
    m.map_set(Value(std::string("modelSize")), Value::make_builtin(with_area<gfx_model_size>));
}
