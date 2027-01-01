#include "raylib_types.h"
#include <cstring>

Picture picture_from(Image image) {
    Picture out;
    if (image.data == nullptr)
        return out;
    ImageFormat(&image, PIXELFORMAT_UNCOMPRESSED_R8G8B8A8);
    if (image.format == PIXELFORMAT_UNCOMPRESSED_R8G8B8A8) {   // it gives up on a compressed one
        out = Picture(image.width, image.height);
        std::memcpy(out.pixels.data(), image.data, out.pixels.size() * sizeof(Rgba));
    }
    UnloadImage(image);
    return out;
}

Image image_over(const Picture& picture) {
    return Image{const_cast<Rgba*>(picture.pixels.data()), picture.width, picture.height, 1,
                 PIXELFORMAT_UNCOMPRESSED_R8G8B8A8};
}

std::vector<uint8_t> picture_to_png(const Picture& picture) {
    int size = 0;
    unsigned char* png = ExportImageToMemory(image_over(picture), ".png", &size);
    std::vector<uint8_t> out;
    if (png != nullptr) {
        out.assign(png, png + size);
        MemFree(png);
    }
    return out;
}
