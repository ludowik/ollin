#pragma once
// The pictures on the graphics card. They need the window open, and may be made, read or freed while drawing anywhere.
#include "platform/picture.h"
#include <cstdint>
#include <string>
#include <vector>

struct GpuTexture {
    unsigned int id = 0;   // 0 for none
    int width = 0;
    int height = 0;
    int format = 0;        // the layer's own
};

// Straight from the bytes of an image file, which the extension names (dot included): a large picture never has all its
// pixels in memory as a Picture. An id of 0 when they are not one.
GpuTexture texture_read(const std::vector<uint8_t>& bytes, const std::string& extension);
GpuTexture texture_create(const Picture& picture);
void texture_free(GpuTexture texture);

// The rows come in the order they are stored in. Empty when it cannot be read.
Picture texture_pixels(const GpuTexture& texture);
// What was drawn with the texture before keeps the pixels it had.
void texture_update(const GpuTexture& texture, const Picture& picture);

// How it is read when drawn larger or smaller than it is. NEAREST until told otherwise. MIPMAP averages it from afar, from
// smaller copies, which are made again at each call and not by texture_update.
enum class Sampling { NEAREST, LINEAR, MIPMAP };
void texture_sampling(const GpuTexture& texture, Sampling sampling);
