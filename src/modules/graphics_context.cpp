// The drawing contexts: one for the screen, and one more for each image being drawn into (image.beginDraw), the last
// one opened being the one drawn with. The layer knows the one in force only: each has all it takes to be put back.
#include "graphics_internal.h"
#include <stdexcept>
#include <string>
#include <utility>

static std::vector<DrawContext> s_outer;   // set aside under the current one, the screen's first

DrawContext& gfx_screen_ctx() {
    return s_outer.empty() ? gfx_ctx : s_outer.front();
}

bool gfx_is_drawn_into(const GpuSurface& target) {
    if (gfx_ctx.target.id == target.id)
        return true;
    for (const DrawContext& c : s_outer) {
        if (c.target.id == target.id)
            return true;
    }
    return false;
}

static void set_transform(const Mat4& transform) {
    gfx_ctx.transform = transform;
    draw_placed(transform);
}

void gfx_transform(const Mat4& first) {
    set_transform(mat_combined(first, gfx_ctx.transform));
}

void gfx_transform_reset() {
    set_transform(Mat4{});
}

// More than any drawing nests, and few enough that a push without its pop is told in the frame that makes it.
static constexpr size_t k_most_pushes = 256;

static size_t outer_pushes() {
    return gfx_ctx.levels.empty() ? 0 : gfx_ctx.levels.back().outer_pushes;
}

void gfx_matrix_push(const char* fn) {
    if (gfx_ctx.pushed_transforms.size() - outer_pushes() >= k_most_pushes)
        throw std::runtime_error(std::string(fn) + ": too many gfx.push are open, is a gfx.pop missing?");
    gfx_ctx.pushed_transforms.push_back(gfx_ctx.transform);
}

void gfx_matrix_pop() {
    if (gfx_ctx.pushed_transforms.size() == outer_pushes())
        return;
    set_transform(gfx_ctx.pushed_transforms.back());
    gfx_ctx.pushed_transforms.pop_back();
}

void gfx_open_level(Block block) {
    gfx_ctx.levels.push_back(Level{block, gfx_ctx.transform, gfx_ctx.pushed_transforms.size()});
    gfx_transform_reset();
}

void gfx_close_level() {
    const Level level = gfx_ctx.levels.back();
    gfx_ctx.levels.pop_back();
    gfx_ctx.pushed_transforms.resize(level.outer_pushes);
    set_transform(level.around);
}

bool gfx_innermost(Block block) {
    return !gfx_ctx.levels.empty() && gfx_ctx.levels.back().block == block;
}

static void close_innermost() {
    if (gfx_innermost(Block::SCENE)) {
        end3d_internal();
    } else {
        close_recording();
    }
}

void gfx_close_inside(Block block) {
    while (!gfx_innermost(block))
        close_innermost();
}

void gfx_apply_blend_mode() {
    draw_blend(gfx_ctx.style.blend);
}

void gfx_restore_drawing() {
    if (gfx_ctx.view3d.open)
        draw_scene(gfx_ctx.view3d.view, gfx_ctx.view3d.projection);
    draw_placed(gfx_ctx.transform);
    gfx_apply_blend_mode();
}

void gfx_begin_target(const GpuSurface& target) {
    DrawContext inner;
    inner.style = gfx_ctx.style;
    inner.target = target;
    inner.width = target.texture.width;
    inner.height = target.texture.height;
    inner.view3d = gfx_ctx.view3d;
    inner.view3d.open = false;
    flush3d_buckets();
    s_outer.push_back(std::move(gfx_ctx));
    gfx_ctx = std::move(inner);
    draw_on(target, gfx_ctx.width, gfx_ctx.height);
}

static void close_blocks() {
    while (!gfx_ctx.levels.empty())
        close_innermost();
    if (!gfx_ctx.pushed_transforms.empty())
        set_transform(gfx_ctx.pushed_transforms.front());
    gfx_ctx.pushed_transforms.clear();
}

void gfx_end_target() {
    if (s_outer.empty())
        return;
    close_blocks();
    const View3D last = gfx_ctx.view3d;
    gfx_ctx = std::move(s_outer.back());
    s_outer.pop_back();
    draw_on(gfx_ctx.target, gfx_ctx.width, gfx_ctx.height);
    if (!gfx_ctx.view3d.open)
        gfx_ctx.view3d = last;
    gfx_restore_drawing();
}

void gfx_close_open_blocks() {
    while (!s_outer.empty())
        gfx_end_target();
    close_blocks();
}
