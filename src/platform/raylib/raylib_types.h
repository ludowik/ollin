#pragma once
// The types of the layers as raylib's, and back.
#include "platform/geometry.h"
#include "platform/texture.h"
#include <raylib.h>
#include <rlgl.h>

Picture picture_from(Image image);            // takes the image, and frees it
Image image_over(const Picture& picture);     // the same pixels, not a copy: nothing to free

// `vertex` and `fragment` are the sources of src/shaders; a null vertex means raylib's own, for what is flat.
Shader load_shader(const char* vertex, const char* fragment);

inline Color color_of(Rgba c) {
    return Color{c.r, c.g, c.b, c.a};
}

inline Matrix matrix_of(const Mat4& a) {
    const float* m = a.m;
    return Matrix{m[0], m[4], m[8], m[12], m[1], m[5], m[9], m[13], m[2], m[6], m[10], m[14], m[3], m[7], m[11], m[15]};
}

inline Texture2D texture_of(const GpuTexture& t) {
    return Texture2D{t.id, t.width, t.height, 1, t.format};
}

inline GpuTexture texture_from(const Texture2D& t) {
    return GpuTexture{t.id, t.width, t.height, t.format};
}

// Making or freeing a render target and, on an OpenGL ES context (the browser, the handhelds), reading back a texture go
// through a framebuffer of raylib's own, which leaves the default one bound: inside draw() or an image.beginDraw,
// everything drawn afterwards would be lost. This binds the target again when it goes out of scope.
struct KeepTarget {
    unsigned int bound = rlGetActiveFramebuffer();
    ~KeepTarget() {
        rlEnableFramebuffer(bound);
    }
};
