#pragma once
// A picture in memory.
#include "platform/geometry.h"
#include <algorithm>
#include <cstdint>
#include <vector>

struct Picture {
    int width = 0;
    int height = 0;
    std::vector<Rgba> pixels;   // row by row from the top

    Picture() = default;
    Picture(int w, int h) : width(w), height(h), pixels((size_t)w * (size_t)h) {
    }
    bool empty() const {
        return pixels.empty();
    }
    Rgba& at(int x, int y) {
        return pixels[(size_t)y * (size_t)width + (size_t)x];
    }
    bool holds(int x, int y) const {
        return x >= 0 && y >= 0 && x < width && y < height;
    }
    void flip_rows() {
        for (int top = 0, bottom = height - 1; top < bottom; top++, bottom--)
            std::swap_ranges(&at(0, top), &at(0, top) + width, &at(0, bottom));
    }
};

// The bytes of a PNG file, none when it failed.
std::vector<uint8_t> picture_to_png(const Picture& picture);
