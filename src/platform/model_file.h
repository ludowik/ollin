#pragma once
// The 3D model files.
#include "platform/texture.h"
#include <cstdint>
#include <string>
#include <vector>

// Triangles. Only the positions are required.
struct MeshData {
    std::vector<float> positions;     // three for each vertex
    std::vector<float> normals;       // three
    std::vector<float> texcoords;     // two
    std::vector<Rgba> colors;
    std::vector<uint16_t> indices;    // three for each triangle; without them the vertices come three by three
};

struct ModelPart {
    MeshData mesh;
    Rgba color;
    GpuTexture texture;   // id 0 for none; several parts may share it
};

struct ModelFile {
    std::vector<ModelPart> parts;   // none when the file is not a model
    std::vector<GpuTexture> textures;   // all of them, to be freed with the model
};

// Needs the window open. A file may name others beside it (the materials of an .obj), which are only found by a path.
ModelFile model_read(const std::string& path);
ModelFile model_read(const std::vector<uint8_t>& bytes, const std::string& extension);
