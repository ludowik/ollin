#pragma once
// The shapes the layers speak of, and the calculations on them. Angles are in radians.
#include <cmath>
#include <cstdint>

inline constexpr float k_pi = 3.14159265358979323846f;
inline constexpr float k_degree = k_pi / 180.0f;   // in radians

struct Vec2 {
    float x = 0.0f;
    float y = 0.0f;
};

struct Rect {
    float x = 0.0f;
    float y = 0.0f;
    float width = 0.0f;
    float height = 0.0f;

    bool holds(Vec2 p) const {
        return p.x >= x && p.x < x + width && p.y >= y && p.y < y + height;
    }
};

// A colour, one byte per component, transparent black when nothing is said.
struct Rgba {
    uint8_t r = 0;
    uint8_t g = 0;
    uint8_t b = 0;
    uint8_t a = 0;
};
inline constexpr Rgba k_white{255, 255, 255, 255};
inline constexpr Rgba k_black{0, 0, 0, 255};

struct Vec3 {
    float x = 0.0f;
    float y = 0.0f;
    float z = 0.0f;
};

inline Vec3 operator+(Vec3 a, Vec3 b) {
    return {a.x + b.x, a.y + b.y, a.z + b.z};
}

inline Vec3 operator*(Vec3 v, float k) {
    return {v.x * k, v.y * k, v.z * k};
}

inline Vec3 operator-(Vec3 a, Vec3 b) {
    return {a.x - b.x, a.y - b.y, a.z - b.z};
}

inline float dot(Vec3 a, Vec3 b) {
    return a.x * b.x + a.y * b.y + a.z * b.z;
}

inline Vec3 cross(Vec3 a, Vec3 b) {
    return {a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x};
}

// Of length 1; the null vector stays what it is.
inline Vec3 normalized(Vec3 v) {
    const float length = std::sqrt(dot(v, v));
    if (length == 0.0f)
        return v;
    return v * (1.0f / length);
}

// A transform. Column by column, as the graphics card reads it: the translation is in m[12], m[13] and m[14].
struct Mat4 {
    float m[16] = {1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1};
};

inline bool operator==(const Mat4& a, const Mat4& b) {
    for (int i = 0; i < 16; i++) {
        if (a.m[i] != b.m[i])
            return false;
    }
    return true;
}

// `first`, then `next`.
inline Mat4 mat_combined(const Mat4& first, const Mat4& next) {
    Mat4 out;
    for (int c = 0; c < 4; c++) {
        const float* f = first.m + c * 4;
        for (int r = 0; r < 4; r++)
            out.m[c * 4 + r] = f[0] * next.m[r] + f[1] * next.m[4 + r] + f[2] * next.m[8 + r] + f[3] * next.m[12 + r];
    }
    return out;
}

inline Mat4 mat_translation(float x, float y, float z) {
    return {{1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, x, y, z, 1}};
}

inline Mat4 mat_scaling(float x, float y, float z) {
    return {{x, 0, 0, 0, 0, y, 0, 0, 0, 0, z, 0, 0, 0, 0, 1}};
}

inline Mat4 mat_rotation(float angle, Vec3 axis) {
    const Vec3 a = normalized(axis);
    const float s = std::sin(angle);
    const float c = std::cos(angle);
    const float t = 1.0f - c;
    return {{a.x * a.x * t + c, a.y * a.x * t + a.z * s, a.z * a.x * t - a.y * s, 0,
             a.x * a.y * t - a.z * s, a.y * a.y * t + c, a.z * a.y * t + a.x * s, 0,
             a.x * a.z * t + a.y * s, a.y * a.z * t - a.x * s, a.z * a.z * t + c, 0,
             0, 0, 0, 1}};
}

// What a camera at `eye`, looking at `target`, sees: itself at the origin, looking along -z.
inline Mat4 mat_view(Vec3 eye, Vec3 target, Vec3 up) {
    const Vec3 z = normalized(eye - target);
    const Vec3 x = normalized(cross(up, z));
    const Vec3 y = cross(z, x);
    return {{x.x, y.x, z.x, 0, x.y, y.y, z.y, 0, x.z, y.z, z.z, 0, -dot(x, eye), -dot(y, eye), -dot(z, eye), 1}};
}

inline Mat4 mat_ortho(double left, double right, double bottom, double top, double nearest, double farthest) {
    const float w = (float)(right - left);
    const float h = (float)(top - bottom);
    const float d = (float)(farthest - nearest);
    return {{2.0f / w, 0, 0, 0, 0, 2.0f / h, 0, 0, 0, 0, -2.0f / d, 0,
             -((float)left + (float)right) / w, -((float)top + (float)bottom) / h, -((float)farthest + (float)nearest) / d, 1}};
}

// `fovy` is the angle seen from top to bottom, `aspect` the width over the height.
inline Mat4 mat_perspective(double fovy, double aspect, double nearest, double farthest) {
    const double top = nearest * std::tan(fovy * 0.5);
    const double right = top * aspect;
    const float n = (float)nearest;
    const float f = (float)farthest;
    const float d = (float)(farthest - nearest);
    return {{n * 2.0f / (float)(right * 2.0), 0, 0, 0, 0, n * 2.0f / (float)(top * 2.0), 0, 0,
             0, 0, -(f + n) / d, -1, 0, 0, -(f * n * 2.0f) / d, 0}};
}

// The place of a point on the surface, in [-1, 1] from left to right and from bottom to top, by view and projection.
inline Vec2 mat_projected(const Mat4& m, Vec3 p) {
    const float x = m.m[0] * p.x + m.m[4] * p.y + m.m[8] * p.z + m.m[12];
    const float y = m.m[1] * p.x + m.m[5] * p.y + m.m[9] * p.z + m.m[13];
    const float w = m.m[3] * p.x + m.m[7] * p.y + m.m[11] * p.z + m.m[15];
    return {x / w, y / w};
}

// A rotation.
struct Quat {
    float x = 0.0f;
    float y = 0.0f;
    float z = 0.0f;
    float w = 1.0f;
};

inline Quat normalized(Quat q) {
    const float length = std::sqrt(q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w);
    const float k = length == 0.0f ? 1.0f : 1.0f / length;
    return {q.x * k, q.y * k, q.z * k, q.w * k};
}

// `b` first, then `a`.
inline Quat operator*(Quat a, Quat b) {
    return {a.x * b.w + a.w * b.x + a.y * b.z - a.z * b.y, a.y * b.w + a.w * b.y + a.z * b.x - a.x * b.z,
            a.z * b.w + a.w * b.z + a.x * b.y - a.y * b.x, a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z};
}

inline Quat quat_inverse(Quat q) {
    const float square = q.x * q.x + q.y * q.y + q.z * q.z + q.w * q.w;
    if (square == 0.0f)
        return q;
    const float k = 1.0f / square;
    return {q.x * -k, q.y * -k, q.z * -k, q.w * k};
}

// The identity for a null axis.
inline Quat quat_about(Vec3 axis, float angle) {
    if (dot(axis, axis) == 0.0f)
        return {};
    const Vec3 a = normalized(axis);
    const float s = std::sin(angle * 0.5f);
    return normalized(Quat{a.x * s, a.y * s, a.z * s, std::cos(angle * 0.5f)});
}

// Turned about x by `pitch`, then y by `yaw`, then z by `roll`.
inline Quat quat_euler(float pitch, float yaw, float roll) {
    const float cx = std::cos(pitch * 0.5f);
    const float sx = std::sin(pitch * 0.5f);
    const float cy = std::cos(yaw * 0.5f);
    const float sy = std::sin(yaw * 0.5f);
    const float cz = std::cos(roll * 0.5f);
    const float sz = std::sin(roll * 0.5f);
    return {sx * cy * cz - cx * sy * sz, cx * sy * cz + sx * cy * sz, cx * cy * sz - sx * sy * cz,
            cx * cy * cz + sx * sy * sz};
}

// From `a` to `b` by the shorter way, `t` from 0 to 1, at a constant speed.
inline Quat quat_between(Quat a, Quat b, float t) {
    float c = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w;
    if (c < 0.0f) {
        b = {-b.x, -b.y, -b.z, -b.w};
        c = -c;
    }
    if (c >= 1.0f)
        return a;
    // So close that the arc is a straight line, and its sine too small to divide by.
    if (c > 0.95f)
        return normalized(Quat{a.x + t * (b.x - a.x), a.y + t * (b.y - a.y), a.z + t * (b.z - a.z), a.w + t * (b.w - a.w)});
    const float angle = std::acos(c);
    const float s = std::sqrt(1.0f - c * c);
    const float ka = std::sin((1.0f - t) * angle) / s;
    const float kb = std::sin(t * angle) / s;
    return {a.x * ka + b.x * kb, a.y * ka + b.y * kb, a.z * ka + b.z * kb, a.w * ka + b.w * kb};
}

inline Vec3 quat_turned(Quat q, Vec3 v) {
    const float xx = q.x * q.x;
    const float yy = q.y * q.y;
    const float zz = q.z * q.z;
    const float ww = q.w * q.w;
    return {v.x * (xx + ww - yy - zz) + v.y * (2 * q.x * q.y - 2 * q.w * q.z) + v.z * (2 * q.x * q.z + 2 * q.w * q.y),
            v.x * (2 * q.w * q.z + 2 * q.x * q.y) + v.y * (ww - xx + yy - zz) + v.z * (-2 * q.w * q.x + 2 * q.y * q.z),
            v.x * (-2 * q.w * q.y + 2 * q.x * q.z) + v.y * (2 * q.w * q.x + 2 * q.y * q.z) + v.z * (ww - xx - yy + zz)};
}

inline Mat4 mat_of(Quat q) {
    return {{1 - 2 * (q.y * q.y + q.z * q.z), 2 * (q.x * q.y + q.w * q.z), 2 * (q.x * q.z - q.w * q.y), 0,
             2 * (q.x * q.y - q.w * q.z), 1 - 2 * (q.x * q.x + q.z * q.z), 2 * (q.y * q.z + q.w * q.x), 0,
             2 * (q.x * q.z + q.w * q.y), 2 * (q.y * q.z - q.w * q.x), 1 - 2 * (q.x * q.x + q.y * q.y), 0,
             0, 0, 0, 1}};
}
