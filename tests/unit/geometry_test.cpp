// UNIT test of the calculations of src/platform/geometry.h, on what is known without them. Called by the main of
// paths_test.cpp, which sums the failures.
#include "platform/geometry.h"
#include "check.h"
#include <initializer_list>

static Vec3 moved(const Mat4& m, Vec3 p) {
    return {m.m[0] * p.x + m.m[4] * p.y + m.m[8] * p.z + m.m[12], m.m[1] * p.x + m.m[5] * p.y + m.m[9] * p.z + m.m[13],
            m.m[2] * p.x + m.m[6] * p.y + m.m[10] * p.z + m.m[14]};
}

static bool near_to(Vec3 a, Vec3 b) {
    const Vec3 d = a - b;
    return dot(d, d) < 1e-9f;
}

static void test_matrices() {
    const Mat4 turn = mat_rotation(90 * k_degree, {0, 0, 5});
    expect(near_to(moved(turn, {1, 0, 0}), {0, 1, 0}), "a quarter turn about z takes x to y");
    expect(near_to(moved(mat_combined(turn, mat_translation(10, 0, 0)), {1, 0, 0}), {10, 1, 0}), "turned, then moved");
    expect(near_to(moved(mat_combined(mat_translation(10, 0, 0), turn), {1, 0, 0}), {0, 11, 0}), "moved, then turned");
    expect(near_to(moved(mat_scaling(2, 3, 4), {1, 1, 1}), {2, 3, 4}), "scaled on each axis");
    expect(mat_combined(turn, Mat4{}) == turn, "the identity changes nothing");
}

static void test_cameras() {
    const Mat4 view = mat_view({0, 0, 10}, {0, 0, 0}, {0, 1, 0});
    expect(near_to(moved(view, {1, 2, 0}), {1, 2, -10}), "what a camera looks at is along its -z");
    const Mat4 seen = mat_combined(view, mat_perspective(90 * k_degree, 2.0, 0.1, 100.0));
    const Vec2 edge = mat_projected(seen, {20, 10, 0});
    expect(std::fabs(edge.x - 1.0f) < 1e-5f && std::fabs(edge.y - 1.0f) < 1e-5f, "the corner of a right angle of view");
    const Vec2 flat = mat_projected(mat_ortho(0, 200, 100, 0, -1, 1), {50, 25, 0});
    expect(std::fabs(flat.x + 0.5f) < 1e-6f && std::fabs(flat.y - 0.5f) < 1e-6f, "the quarter of a flat surface, y down");
}

static void test_quaternions() {
    const Quat about_z = quat_about({0, 0, 3}, 90 * k_degree);
    const Quat about_x = quat_about({1, 0, 0}, 90 * k_degree);
    expect(near_to(quat_turned(about_z, {1, 0, 0}), {0, 1, 0}), "a quarter turn about z");
    expect(near_to(quat_turned(about_x * about_z, {1, 0, 0}), {0, 0, 1}), "the right one first");
    expect(near_to(moved(mat_of(about_z), {1, 0, 0}), {0, 1, 0}), "the matrix of a quaternion turns as it does");
    expect(near_to(quat_turned(quat_inverse(about_z) * about_z, {1, 2, 3}), {1, 2, 3}), "its inverse undoes it");
    expect(near_to(quat_turned(quat_about({0, 0, 0}, 1), {1, 2, 3}), {1, 2, 3}), "a null axis turns nothing");
    const Quat euler = quat_euler(90 * k_degree, 0, 90 * k_degree);
    expect(near_to(quat_turned(euler, {0, 1, 0}), {0, 0, 1}), "pitch, then roll");
    const float far_turn = 170 * k_degree;
    for (float t : {0.0f, 0.25f, 1.0f}) {
        const Quat part = quat_between(Quat{}, quat_about({0, 0, 1}, far_turn), t);
        expect(near_to(quat_turned(part, {1, 0, 0}), {std::cos(far_turn * t), std::sin(far_turn * t), 0}), "at a constant speed");
    }
    const Quat turned = quat_about({0, 0, 1}, 20 * k_degree);
    const Quat same = {-turned.x, -turned.y, -turned.z, -turned.w};   // the same rotation
    expect(near_to(quat_turned(quat_between(turned, same, 0.5f), {1, 0, 0}), quat_turned(turned, {1, 0, 0})), "by the shorter way");
}

int geometry_failures() {
    test_matrices();
    test_cameras();
    test_quaternions();
    return s_failures;
}
