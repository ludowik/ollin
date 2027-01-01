#include "raylib_types.h"

GpuTexture texture_read(const std::vector<uint8_t>& bytes, const std::string& extension) {
    Image image = LoadImageFromMemory(extension.c_str(), bytes.data(), (int)bytes.size());
    if (image.data == nullptr)
        return {};
    // raylib works out a grey again from the three components and truncates it: texture_update would darken some of them.
    if (image.format == PIXELFORMAT_UNCOMPRESSED_GRAYSCALE || image.format == PIXELFORMAT_UNCOMPRESSED_GRAY_ALPHA)
        ImageFormat(&image, PIXELFORMAT_UNCOMPRESSED_R8G8B8A8);
    const GpuTexture out = texture_from(LoadTextureFromImage(image));
    UnloadImage(image);
    return out;
}

GpuTexture texture_create(const Picture& picture) {
    return texture_from(LoadTextureFromImage(image_over(picture)));
}

// The batch goes first: what was drawn with the texture still waits for it.
void texture_free(GpuTexture texture) {
    rlDrawRenderBatchActive();
    UnloadTexture(texture_of(texture));
}

Picture texture_pixels(const GpuTexture& texture) {
    KeepTarget target;
    rlDrawRenderBatchActive();   // it may be the very one being drawn into
    return picture_from(LoadImageFromTexture(texture_of(texture)));
}

void texture_update(const GpuTexture& texture, const Picture& picture) {
    rlDrawRenderBatchActive();
    if (texture.format == PIXELFORMAT_UNCOMPRESSED_R8G8B8A8) {
        UpdateTexture(texture_of(texture), picture.pixels.data());
        return;
    }
    Image image = ImageCopy(image_over(picture));
    ImageFormat(&image, texture.format);
    UpdateTexture(texture_of(texture), image.data);
    UnloadImage(image);
}

void texture_sampling(const GpuTexture& texture, Sampling sampling) {
    Texture2D t = texture_of(texture);
    rlDrawRenderBatchActive();
    switch (sampling) {
    case Sampling::NEAREST:
        SetTextureFilter(t, TEXTURE_FILTER_POINT);
        break;
    case Sampling::LINEAR:
        SetTextureFilter(t, TEXTURE_FILTER_BILINEAR);
        break;
    case Sampling::MIPMAP:
        GenTextureMipmaps(&t);
        SetTextureFilter(t, TEXTURE_FILTER_TRILINEAR);
        SetTextureFilter(t, TEXTURE_FILTER_ANISOTROPIC_8X);   // a surface seen at a slant would blur to the smallest copy otherwise
        break;
    }
}
