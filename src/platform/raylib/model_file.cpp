#include "platform/model_file.h"
#include "raylib_types.h"
#include <rlgl.h>
#include <cstdio>
#include <map>
#include <set>

template <class T, class Raw> static std::vector<T> copied(const Raw* from, int count) {
    if (from == nullptr)
        return {};
    const T* first = reinterpret_cast<const T*>(from);
    return std::vector<T>(first, first + count);
}

ModelFile model_read(const std::string& path) {
    ModelFile out;
    Model model = LoadModel(path.c_str());
    std::set<unsigned int> used;
    std::map<unsigned int, Texture2D> loaded;   // UnloadModel leaves them
    for (int i = 0; i < model.materialCount; i++) {
        for (int m = 0; m <= MATERIAL_MAP_BRDF; m++) {
            const Texture2D& texture = model.materials[i].maps[m].texture;
            if (texture.id != 0 && texture.id != rlGetTextureIdDefault())
                loaded[texture.id] = texture;
        }
    }
    for (int i = 0; i < model.meshCount; i++) {
        const Mesh& mesh = model.meshes[i];
        if (mesh.vertices == nullptr || mesh.vertexCount <= 0)
            continue;
        ModelPart part;
        part.mesh.positions = copied<float>(mesh.vertices, mesh.vertexCount * 3);
        part.mesh.normals = copied<float>(mesh.normals, mesh.vertexCount * 3);
        part.mesh.texcoords = copied<float>(mesh.texcoords, mesh.vertexCount * 2);
        part.mesh.colors = copied<Rgba>(mesh.colors, mesh.vertexCount);
        part.mesh.indices = copied<uint16_t>(mesh.indices, mesh.triangleCount * 3);
        part.color = Rgba{255, 255, 255, 255};
        const int material = model.meshMaterial != nullptr ? model.meshMaterial[i] : 0;
        if (material >= 0 && material < model.materialCount) {
            const MaterialMap& diffuse = model.materials[material].maps[MATERIAL_MAP_DIFFUSE];
            part.color = Rgba{diffuse.color.r, diffuse.color.g, diffuse.color.b, diffuse.color.a};
            if (loaded.count(diffuse.texture.id)) {
                part.texture = texture_from(diffuse.texture);
                if (used.insert(diffuse.texture.id).second)
                    out.textures.push_back(part.texture);
            }
        }
        out.parts.push_back(std::move(part));
    }
    for (const auto& [id, texture] : loaded) {
        if (!used.count(id))
            UnloadTexture(texture);
    }
    UnloadModel(model);
    return out;
}

// raylib only reads a model from a file.
ModelFile model_read(const std::vector<uint8_t>& bytes, const std::string& extension) {
    const std::string path = "ollin_model" + extension;
    FILE* f = fopen(path.c_str(), "wb");
    if (f == nullptr)
        return {};
    fwrite(bytes.data(), 1, bytes.size(), f);
    fclose(f);
    ModelFile out = model_read(path);
    remove(path.c_str());
    return out;
}
