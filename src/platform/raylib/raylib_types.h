#pragma once
// The types of the layers as raylib's, and back.
#include "platform/texture.h"
#include <raylib.h>
#include <rlgl.h>

Picture picture_from(Image image);            // takes the image, and frees it
Image image_over(const Picture& picture);     // the same pixels, not a copy: nothing to free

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
