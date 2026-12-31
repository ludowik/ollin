// The drawing contexts: one for the screen, and one more for each image being drawn into (image.beginDraw), the last
// one opened being the one drawn with. raylib knows a single surface at a time, and one matrix stack for all of them.
#include "graphics_internal.h"
#include <rlgl.h>
#include <stdexcept>
#include <string>
#include <utility>

static std::vector<DrawContext> s_outer;   // set aside under the current one, the screen's first

DrawContext& gfx_screen_ctx() {
    return s_outer.empty() ? gfx_ctx : s_outer.front();
}

bool gfx_is_drawn_into(const RenderTexture2D& target) {
    if (gfx_ctx.target.id == target.id)
        return true;
    for (const DrawContext& c : s_outer) {
        if (c.target.id == target.id)
            return true;
    }
    return false;
}

// rlgl's stack holds RL_MAX_MATRIX_STACK_SIZE matrices and writes past its end without a check. One is kept for a push
// that lives inside a single call (gfx.clear), and a level takes two: begin3d puts the projection there as well.
static int s_slots = 0;
static constexpr int k_level_slots = 2;
static constexpr int k_most_slots = RL_MAX_MATRIX_STACK_SIZE - 1;

static void need_slots(int slots, const char* fn) {
    if (s_slots + slots > k_most_slots)
        throw std::runtime_error(std::string(fn) + ": too many gfx.push are open, is a gfx.pop missing?");
}

void gfx_matrix_push(const char* fn) {
    need_slots(1, fn);
    rlPushMatrix();
    s_slots++;
    gfx_ctx.pushes++;
}

void gfx_matrix_pop() {
    if (gfx_ctx.pushes == 0)
        return;
    rlPopMatrix();
    s_slots--;
    gfx_ctx.pushes--;
}

void gfx_need_level(const char* fn) {
    need_slots(k_level_slots, fn);
}

void gfx_open_level(Block block) {
    rlPushMatrix();
    s_slots += k_level_slots;
    gfx_ctx.levels.push_back(Level{block, gfx_ctx.pushes});
    gfx_ctx.pushes = 0;
}

static void pop_all() {
    while (gfx_ctx.pushes > 0)
        gfx_matrix_pop();
}

void gfx_close_level() {
    pop_all();
    rlPopMatrix();
    s_slots -= k_level_slots;
    gfx_ctx.pushes = gfx_ctx.levels.back().outer_pushes;
    gfx_ctx.levels.pop_back();
}

bool gfx_innermost(Block block) {
    return !gfx_ctx.levels.empty() && gfx_ctx.levels.back().block == block;
}

static void close_innermost() {
    switch (gfx_ctx.levels.back().block) {
    case Block::SCENE:
        end3d_internal();
        break;
    case Block::CHUNK:
        close_recording();
        break;
    case Block::IMAGE:
        gfx_close_level();
        break;
    }
}

void gfx_close_inside(Block block) {
    while (!gfx_innermost(block))
        close_innermost();
}

void gfx_resume_transform() {
    // A push and a pop put the pointer where it belongs, and change nothing else.
    if (s_slots > 0) {
        rlPushMatrix();
        rlPopMatrix();
    }
}

void gfx_apply_blend_mode() {
    BeginBlendMode(gfx_ctx.style.blend_mode);
}

void gfx_begin_target(const RenderTexture2D& target) {
    gfx_need_level("image.beginDraw");
    DrawContext inner;
    inner.style = gfx_ctx.style;
    inner.target = target;
    inner.width = target.texture.width;
    inner.height = target.texture.height;
    inner.view3d = gfx_ctx.view3d;
    inner.view3d.open = false;
    if (gfx_ctx.view3d.open) {
        flush3d_buckets();
        rlDrawRenderBatchActive();
        rlDisableDepthTest();
    }
    gfx_ctx.projection = rlGetMatrixProjection();
    gfx_ctx.modelview = rlGetMatrixModelview();
    s_outer.push_back(std::move(gfx_ctx));
    gfx_ctx = std::move(inner);
    BeginTextureMode(target);
    // That resets the modelview, and not the transform a push opened: the drawing would land beside the image.
    if (s_slots > 0) {
        gfx_open_level(Block::IMAGE);
        rlLoadIdentity();
    }
}

static void close_blocks() {
    while (!gfx_ctx.levels.empty())
        close_innermost();
    pop_all();
}

void gfx_end_target() {
    if (s_outer.empty())
        return;
    close_blocks();
    const View3D last = gfx_ctx.view3d;
    gfx_ctx = std::move(s_outer.back());
    s_outer.pop_back();
    if (!gfx_ctx.view3d.open)
        gfx_ctx.view3d = last;
    // raylib's EndTextureMode goes to the screen, whatever was bound before.
    if (gfx_ctx.target.id != 0) {
        BeginTextureMode(gfx_ctx.target);
    } else {
        EndTextureMode();
    }
    rlSetMatrixProjection(gfx_ctx.projection);
    rlSetMatrixModelview(gfx_ctx.modelview);
    gfx_resume_transform();
    if (gfx_ctx.view3d.open)
        rlEnableDepthTest();
    gfx_apply_blend_mode();
}

void gfx_close_open_blocks() {
    while (!s_outer.empty())
        gfx_end_target();
    close_blocks();
}
