
#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <cmath>
#include <cstring>
#include <algorithm>

constexpr float PI = 3.14159265358979323846f;
constexpr float TWO_PI = 6.28318530717958647692f;
constexpr float DEG2RAD = PI / 180.0f;

struct Vec2 {
    float x = 0.0f, y = 0.0f;
    Vec2() = default;
    Vec2(float x_, float y_) : x(x_), y(y_) {}
};

struct Vec3 {
    float x = 0.0f, y = 0.0f, z = 0.0f;
    Vec3() = default;
    Vec3(float x_, float y_, float z_) : x(x_), y(y_), z(z_) {}

    Vec3 operator+(const Vec3& b) const { return { x + b.x, y + b.y, z + b.z }; }
    Vec3 operator-(const Vec3& b) const { return { x - b.x, y - b.y, z - b.z }; }
    Vec3 operator-() const { return { -x, -y, -z }; }
    Vec3 operator*(float s) const { return { x * s, y * s, z * s }; }
    Vec3 operator*(const Vec3& b) const { return { x * b.x, y * b.y, z * b.z }; }
    Vec3 operator/(float s) const { float inv = 1.0f / s; return { x * inv, y * inv, z * inv }; }
    Vec3& operator+=(const Vec3& b) { x += b.x; y += b.y; z += b.z; return *this; }
    Vec3& operator-=(const Vec3& b) { x -= b.x; y -= b.y; z -= b.z; return *this; }
    Vec3& operator*=(float s) { x *= s; y *= s; z *= s; return *this; }
};

inline Vec3 operator*(float s, const Vec3& v) { return { v.x * s, v.y * s, v.z * s }; }
inline float Dot(const Vec3& a, const Vec3& b) { return a.x * b.x + a.y * b.y + a.z * b.z; }
inline Vec3 Cross(const Vec3& a, const Vec3& b) {
    return { a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x };
}
inline float LengthSq(const Vec3& v) { return Dot(v, v); }
inline float Length(const Vec3& v) { return std::sqrt(LengthSq(v)); }
inline Vec3 Normalize(const Vec3& v) {
    float len = Length(v);
    return (len > 1e-8f) ? (v / len) : Vec3(0.0f, 1.0f, 0.0f);
}
inline Vec3 Lerp(const Vec3& a, const Vec3& b, float t) { return a + (b - a) * t; }
inline float Clamp(float v, float lo, float hi) { return std::max(lo, std::min(hi, v)); }
inline float Lerp(float a, float b, float t) { return a + (b - a) * t; }

struct Vec4 {
    float x = 0.0f, y = 0.0f, z = 0.0f, w = 0.0f;
    Vec4() = default;
    Vec4(float x_, float y_, float z_, float w_) : x(x_), y(y_), z(z_), w(w_) {}
    Vec4(const Vec3& v, float w_) : x(v.x), y(v.y), z(v.z), w(w_) {}
};

// Row-major 4x4 matrix for row-vector convention: v' = v * M
// HLSL float4x4 default packing is row-major, so memcpy matches mul(v, M) directly.
struct Mat4 {
    float m[16];

    static Mat4 Identity() {
        Mat4 r{};
        r.m[0] = r.m[5] = r.m[10] = r.m[15] = 1.0f;
        return r;
    }

    static Mat4 Zero() {
        Mat4 r{};
        return r;
    }

    float& operator()(int row, int col) { return m[row * 4 + col]; }
    float operator()(int row, int col) const { return m[row * 4 + col]; }

    Mat4 operator*(const Mat4& b) const {
        Mat4 r{};
        for (int i = 0; i < 4; ++i) {
            for (int j = 0; j < 4; ++j) {
                r.m[i * 4 + j] =
                    m[i * 4 + 0] * b.m[0 * 4 + j] +
                    m[i * 4 + 1] * b.m[1 * 4 + j] +
                    m[i * 4 + 2] * b.m[2 * 4 + j] +
                    m[i * 4 + 3] * b.m[3 * 4 + j];
            }
        }
        return r;
    }

    Vec4 Mul(const Vec4& v) const {
        return {
            v.x * m[0] + v.y * m[4] + v.z * m[8]  + v.w * m[12],
            v.x * m[1] + v.y * m[5] + v.z * m[9]  + v.w * m[13],
            v.x * m[2] + v.y * m[6] + v.z * m[10] + v.w * m[14],
            v.x * m[3] + v.y * m[7] + v.z * m[11] + v.w * m[15]
        };
    }

    Vec3 TransformPoint(const Vec3& p) const {
        Vec4 r = Mul({ p.x, p.y, p.z, 1.0f });
        return { r.x, r.y, r.z };
    }

    Vec3 TransformDir(const Vec3& d) const {
        Vec4 r = Mul({ d.x, d.y, d.z, 0.0f });
        return { r.x, r.y, r.z };
    }

    static Mat4 Translate(float tx, float ty, float tz) {
        Mat4 r = Identity();
        r.m[12] = tx; r.m[13] = ty; r.m[14] = tz;
        return r;
    }

    static Mat4 Translate(const Vec3& t) { return Translate(t.x, t.y, t.z); }

    static Mat4 Scale(float sx, float sy, float sz) {
        Mat4 r{};
        r.m[0] = sx; r.m[5] = sy; r.m[10] = sz; r.m[15] = 1.0f;
        return r;
    }

    static Mat4 Scale(const Vec3& s) { return Scale(s.x, s.y, s.z); }

    static Mat4 RotateX(float rad) {
        Mat4 r = Identity();
        float c = std::cos(rad), s = std::sin(rad);
        r.m[5] = c;  r.m[6] = s;
        r.m[9] = -s; r.m[10] = c;
        return r;
    }

    static Mat4 RotateY(float rad) {
        Mat4 r = Identity();
        float c = std::cos(rad), s = std::sin(rad);
        r.m[0] = c; r.m[2] = -s;
        r.m[8] = s; r.m[10] = c;
        return r;
    }

    static Mat4 RotateZ(float rad) {
        Mat4 r = Identity();
        float c = std::cos(rad), s = std::sin(rad);
        r.m[0] = c;  r.m[1] = s;
        r.m[4] = -s; r.m[5] = c;
        return r;
    }

    static Mat4 LookAtLH(const Vec3& eye, const Vec3& target, const Vec3& up) {
        Vec3 zaxis = Normalize(target - eye);
        Vec3 xaxis = Normalize(Cross(up, zaxis));
        Vec3 yaxis = Cross(zaxis, xaxis);
        Mat4 r = Identity();
        r.m[0] = xaxis.x; r.m[1] = yaxis.x; r.m[2]  = zaxis.x; r.m[3]  = 0.0f;
        r.m[4] = xaxis.y; r.m[5] = yaxis.y; r.m[6]  = zaxis.y; r.m[7]  = 0.0f;
        r.m[8] = xaxis.z; r.m[9] = yaxis.z; r.m[10] = zaxis.z; r.m[11] = 0.0f;
        r.m[12] = -Dot(xaxis, eye);
        r.m[13] = -Dot(yaxis, eye);
        r.m[14] = -Dot(zaxis, eye);
        r.m[15] = 1.0f;
        return r;
    }

    static Mat4 PerspectiveFovLH(float fovYRad, float aspect, float zNear, float zFar) {
        float yScale = 1.0f / std::tan(fovYRad * 0.5f);
        float xScale = yScale / aspect;
        Mat4 r{};
        r.m[0]  = xScale;
        r.m[5]  = yScale;
        r.m[10] = zFar / (zFar - zNear);
        r.m[11] = 1.0f;
        r.m[14] = -zNear * zFar / (zFar - zNear);
        return r;
    }

    static Mat4 OrthoLH(float width, float height, float zNear, float zFar) {
        Mat4 r{};
        r.m[0]  = 2.0f / width;
        r.m[5]  = 2.0f / height;
        r.m[10] = 1.0f / (zFar - zNear);
        r.m[14] = -zNear / (zFar - zNear);
        r.m[15] = 1.0f;
        return r;
    }

    static Mat4 Transpose(const Mat4& a) {
        Mat4 r{};
        for (int i = 0; i < 4; ++i)
            for (int j = 0; j < 4; ++j)
                r.m[i * 4 + j] = a.m[j * 4 + i];
        return r;
    }

    // General 4x4 cofactor inverse (handles non-uniform scale accurately)
    static Mat4 Inverse(const Mat4& a) {
        const float* m = a.m;
        float inv[16];

        inv[0] = m[5]  * m[10] * m[15] - m[5]  * m[11] * m[14] - m[9]  * m[6]  * m[15] +
                 m[9]  * m[7]  * m[14] + m[13] * m[6]  * m[11] - m[13] * m[7]  * m[10];
        inv[4] = -m[4]  * m[10] * m[15] + m[4]  * m[11] * m[14] + m[8]  * m[6]  * m[15] -
                  m[8]  * m[7]  * m[14] - m[12] * m[6]  * m[11] + m[12] * m[7]  * m[10];
        inv[8] = m[4]  * m[9] * m[15] - m[4]  * m[11] * m[13] - m[8]  * m[5] * m[15] +
                 m[8]  * m[7] * m[13] + m[12] * m[5] * m[11] - m[12] * m[7] * m[9];
        inv[12] = -m[4]  * m[9] * m[14] + m[4]  * m[10] * m[13] + m[8]  * m[5] * m[14] -
                   m[8]  * m[6] * m[13] - m[12] * m[5] * m[10] + m[12] * m[6] * m[9];

        inv[1] = -m[1]  * m[10] * m[15] + m[1]  * m[11] * m[14] + m[9]  * m[2] * m[15] -
                  m[9]  * m[3] * m[14] - m[13] * m[2] * m[11] + m[13] * m[3] * m[10];
        inv[5] = m[0]  * m[10] * m[15] - m[0]  * m[11] * m[14] - m[8]  * m[2] * m[15] +
                 m[8]  * m[3] * m[14] + m[12] * m[2] * m[11] - m[12] * m[3] * m[10];
        inv[9] = -m[0]  * m[9] * m[15] + m[0]  * m[11] * m[13] + m[8]  * m[1] * m[15] -
                  m[8]  * m[3] * m[13] - m[12] * m[1] * m[11] + m[12] * m[3] * m[9];
        inv[13] = m[0]  * m[9] * m[14] - m[0]  * m[10] * m[13] - m[8]  * m[1] * m[14] +
                  m[8]  * m[2] * m[13] + m[12] * m[1] * m[10] - m[12] * m[2] * m[9];

        inv[2] = m[1]  * m[6] * m[15] - m[1]  * m[7] * m[14] - m[5]  * m[2] * m[15] +
                 m[5]  * m[3] * m[14] + m[13] * m[2] * m[7] - m[13] * m[3] * m[6];
        inv[6] = -m[0]  * m[6] * m[15] + m[0]  * m[7] * m[14] + m[4]  * m[2] * m[15] -
                  m[4]  * m[3] * m[14] - m[12] * m[2] * m[7] + m[12] * m[3] * m[6];
        inv[10] = m[0]  * m[5] * m[15] - m[0]  * m[7] * m[13] - m[4]  * m[1] * m[15] +
                  m[4]  * m[3] * m[13] + m[12] * m[1] * m[7] - m[12] * m[3] * m[5];
        inv[14] = -m[0]  * m[5] * m[14] + m[0]  * m[6] * m[13] + m[4]  * m[1] * m[14] -
                   m[4]  * m[2] * m[13] - m[12] * m[1] * m[6] + m[12] * m[2] * m[5];

        inv[3] = -m[1] * m[6] * m[11] + m[1] * m[7] * m[10] + m[5] * m[2] * m[11] -
                  m[5] * m[3] * m[10] - m[9] * m[2] * m[7] + m[9] * m[3] * m[6];
        inv[7] = m[0] * m[6] * m[11] - m[0] * m[7] * m[10] - m[4] * m[2] * m[11] +
                 m[4] * m[3] * m[10] + m[8] * m[2] * m[7] - m[8] * m[3] * m[6];
        inv[11] = -m[0] * m[5] * m[11] + m[0] * m[7] * m[9] + m[4] * m[1] * m[11] -
                   m[4] * m[3] * m[9] - m[8] * m[1] * m[7] + m[8] * m[3] * m[5];
        inv[15] = m[0] * m[5] * m[10] - m[0] * m[6] * m[9] - m[4] * m[1] * m[10] +
                  m[4] * m[2] * m[9] + m[8] * m[1] * m[6] - m[8] * m[2] * m[5];

        float det = m[0] * inv[0] + m[1] * inv[4] + m[2] * inv[8] + m[3] * inv[12];
        Mat4 r = Identity();
        if (std::fabs(det) > 1e-12f) {
            float invDet = 1.0f / det;
            for (int i = 0; i < 16; ++i) r.m[i] = inv[i] * invDet;
        }
        return r;
    }

    static Mat4 NormalMatrix(const Mat4& world) {
        return Transpose(Inverse(world));
    }
};