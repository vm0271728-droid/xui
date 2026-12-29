
#pragma once
#include "math3d.hpp"
#include <vector>
#include <cstdint>

struct Vertex {
    Vec3 pos;
    Vec3 normal;
    Vec4 tangent; // xyz = tangent, w = bitangent handedness (+1 or -1)
    Vec2 uv;
};

struct MeshData {
    std::vector<Vertex> vertices;
    std::vector<uint32_t> indices;

    void Append(const MeshData& other, const Mat4& xform = Mat4::Identity(), float uvScale = 1.0f) {
        uint32_t base = static_cast<uint32_t>(vertices.size());
        Mat4 normMat = Mat4::NormalMatrix(xform);
        vertices.reserve(base + other.vertices.size());
        indices.reserve(indices.size() + other.indices.size());
        for (const auto& v : other.vertices) {
            Vertex nv;
            nv.pos = xform.TransformPoint(v.pos);
            nv.normal = Normalize(normMat.TransformDir(v.normal));
            nv.tangent = Vec4(Normalize(xform.TransformDir(Vec3(v.tangent.x, v.tangent.y, v.tangent.z))), v.tangent.w);
            nv.uv = Vec2(v.uv.x * uvScale, v.uv.y * uvScale);
            vertices.push_back(nv);
        }
        for (uint32_t idx : other.indices) {
            indices.push_back(base + idx);
        }
    }
};

inline MeshData CreatePlane(float halfSize, int subdivs = 1, float uvRepeat = 8.0f) {
    MeshData m;
    int n = subdivs;
    for (int iz = 0; iz <= n; ++iz) {
        float vz = static_cast<float>(iz) / static_cast<float>(n);
        float z = Lerp(-halfSize, halfSize, vz);
        for (int ix = 0; ix <= n; ++ix) {
            float vx = static_cast<float>(ix) / static_cast<float>(n);
            float x = Lerp(-halfSize, halfSize, vx);
            Vertex v;
            v.pos = { x, 0.0f, z };
            v.normal = { 0.0f, 1.0f, 0.0f };
            v.tangent = { 1.0f, 0.0f, 0.0f, 1.0f };
            v.uv = { vx * uvRepeat, vz * uvRepeat };
            m.vertices.push_back(v);
        }
    }
    int stride = n + 1;
    for (int iz = 0; iz < n; ++iz) {
        for (int ix = 0; ix < n; ++ix) {
            uint32_t v00 = iz * stride + ix;
            uint32_t v10 = iz * stride + (ix + 1);
            uint32_t v01 = (iz + 1) * stride + ix;
            uint32_t v11 = (iz + 1) * stride + (ix + 1);
            // Verified CW front-facing for +Y normal: Cross(v01-v00, v11-v00) = +Y
            m.indices.push_back(v00); m.indices.push_back(v01); m.indices.push_back(v11);
            m.indices.push_back(v00); m.indices.push_back(v11); m.indices.push_back(v10);
        }
    }
    return m;
}

inline MeshData CreateBox(float sx, float sy, float sz, float uvScale = 0.5f) {
    MeshData m;
    float hx = sx * 0.5f, hy = sy * 0.5f, hz = sz * 0.5f;

    auto addFace = [&](Vec3 p0, Vec3 p1, Vec3 p2, Vec3 p3, Vec3 n, Vec3 t, float uLen, float vLen) {
        uint32_t b = static_cast<uint32_t>(m.vertices.size());
        float us = uLen * uvScale;
        float vs = vLen * uvScale;
        // Standard quad UVs: p0=BL(0,1), p1=TL(0,0), p2=TR(1,0), p3=BR(1,1)
        m.vertices.push_back({ p0, n, { t.x, t.y, t.z, 1.0f }, { 0.0f, vs } });
        m.vertices.push_back({ p1, n, { t.x, t.y, t.z, 1.0f }, { 0.0f, 0.0f } });
        m.vertices.push_back({ p2, n, { t.x, t.y, t.z, 1.0f }, { us,   0.0f } });
        m.vertices.push_back({ p3, n, { t.x, t.y, t.z, 1.0f }, { us,   vs   } });
        // CW when viewed from outside along +N
        m.indices.push_back(b + 0); m.indices.push_back(b + 1); m.indices.push_back(b + 2);
        m.indices.push_back(b + 0); m.indices.push_back(b + 2); m.indices.push_back(b + 3);
    };

    // Front (-Z facing viewer at -Z): viewed from -Z, left is -X, right is +X, top is +Y
    addFace({ -hx, -hy, -hz }, { -hx,  hy, -hz }, {  hx,  hy, -hz }, {  hx, -hy, -hz }, { 0, 0,-1}, { 1, 0, 0}, sx, sy);
    // Back (+Z): viewed from +Z, left is +X, right is -X, top is +Y
    addFace({  hx, -hy,  hz }, {  hx,  hy,  hz }, { -hx,  hy,  hz }, { -hx, -hy,  hz }, { 0, 0, 1}, {-1, 0, 0}, sx, sy);
    // Left (-X): viewed from -X, left is +Z, right is -Z, top is +Y
    addFace({ -hx, -hy,  hz }, { -hx,  hy,  hz }, { -hx,  hy, -hz }, { -hx, -hy, -hz }, {-1, 0, 0}, { 0, 0,-1}, sz, sy);
    // Right (+X): viewed from +X, left is -Z, right is +Z, top is +Y
    addFace({  hx, -hy, -hz }, {  hx,  hy, -hz }, {  hx,  hy,  hz }, {  hx, -hy,  hz }, { 1, 0, 0}, { 0, 0, 1}, sz, sy);
    // Top (+Y): viewed from +Y, bottom-left=(-X,-Z), top-left=(-X,+Z), top-right=(+X,+Z), bottom-right=(+X,-Z)
    addFace({ -hx,  hy, -hz }, { -hx,  hy,  hz }, {  hx,  hy,  hz }, {  hx,  hy, -hz }, { 0, 1, 0}, { 1, 0, 0}, sx, sz);
    // Bottom (-Y): viewed from -Y
    addFace({ -hx, -hy,  hz }, { -hx, -hy, -hz }, {  hx, -hy, -hz }, {  hx, -hy,  hz }, { 0,-1, 0}, { 1, 0, 0}, sx, sz);

    return m;
}

inline MeshData CreateUVSphere(float radius, int stacks = 48, int slices = 64) {
    MeshData m;
    for (int i = 0; i <= stacks; ++i) {
        float v = static_cast<float>(i) / static_cast<float>(stacks);
        float phi = v * PI;
        float sp = std::sin(phi), cp = std::cos(phi);
        for (int j = 0; j <= slices; ++j) {
            float u = static_cast<float>(j) / static_cast<float>(slices);
            float theta = u * TWO_PI;
            float st = std::sin(theta), ct = std::cos(theta);
            Vec3 n = { sp * ct, cp, sp * st };
            Vec3 t = { -st, 0.0f, ct };
            Vertex vert;
            vert.pos = n * radius;
            vert.normal = n;
            vert.tangent = { t.x, t.y, t.z, 1.0f };
            vert.uv = { u * 2.0f, v };
            m.vertices.push_back(vert);
        }
    }
    int stride = slices + 1;
    for (int i = 0; i < stacks; ++i) {
        for (int j = 0; j < slices; ++j) {
            uint32_t p00 = i * stride + j;
            uint32_t p01 = i * stride + (j + 1);
            uint32_t p10 = (i + 1) * stride + j;
            uint32_t p11 = (i + 1) * stride + (j + 1);
            // Verified CW front-facing: Cross(p01-p00, p10-p00) = +outward
            m.indices.push_back(p00); m.indices.push_back(p01); m.indices.push_back(p10);
            m.indices.push_back(p01); m.indices.push_back(p11); m.indices.push_back(p10);
        }
    }
    return m;
}

inline MeshData CreateCylinder(float radiusBottom, float radiusTop, float height, int segs = 32, bool caps = true) {
    MeshData m;
    float halfH = height * 0.5f;
    float slope = (radiusBottom - radiusTop) / std::max(height, 1e-5f);
    for (int iy = 0; iy <= 1; ++iy) {
        float y = (iy == 0) ? -halfH : halfH;
        float r = (iy == 0) ? radiusBottom : radiusTop;
        float v = static_cast<float>(iy);
        for (int j = 0; j <= segs; ++j) {
            float u = static_cast<float>(j) / static_cast<float>(segs);
            float th = u * TWO_PI;
            float c = std::cos(th), s = std::sin(th);
            Vec3 n = Normalize({ c, slope, s });
            Vec3 t = { -s, 0.0f, c };
            m.vertices.push_back({ { r * c, y, r * s }, n, { t.x, t.y, t.z, 1.0f }, { u * 2.0f, v * height * 0.5f } });
        }
    }
    int stride = segs + 1;
    for (int j = 0; j < segs; ++j) {
        uint32_t p00 = j;
        uint32_t p01 = j + 1;
        uint32_t p10 = stride + j;
        uint32_t p11 = stride + j + 1;
        // Verified CW front-facing: Cross(p10-p00, p01-p00) = +outward
        m.indices.push_back(p00); m.indices.push_back(p10); m.indices.push_back(p11);
        m.indices.push_back(p00); m.indices.push_back(p11); m.indices.push_back(p01);
    }

    if (caps) {
        // Top cap (+Y)
        uint32_t topCenter = static_cast<uint32_t>(m.vertices.size());
        m.vertices.push_back({ { 0.0f, halfH, 0.0f }, { 0, 1, 0 }, { 1, 0, 0, 1 }, { 0.5f, 0.5f } });
        for (int j = 0; j <= segs; ++j) {
            float th = (static_cast<float>(j) / segs) * TWO_PI;
            float c = std::cos(th), s = std::sin(th);
            m.vertices.push_back({ { radiusTop * c, halfH, radiusTop * s }, { 0, 1, 0 }, { 1, 0, 0, 1 }, { 0.5f + 0.5f * c, 0.5f + 0.5f * s } });
        }
        for (int j = 0; j < segs; ++j) {
            // CW viewed from +Y: center -> j+1 -> j
            m.indices.push_back(topCenter);
            m.indices.push_back(topCenter + 1 + j + 1);
            m.indices.push_back(topCenter + 1 + j);
        }
        // Bottom cap (-Y)
        uint32_t botCenter = static_cast<uint32_t>(m.vertices.size());
        m.vertices.push_back({ { 0.0f, -halfH, 0.0f }, { 0, -1, 0 }, { 1, 0, 0, 1 }, { 0.5f, 0.5f } });
        for (int j = 0; j <= segs; ++j) {
            float th = (static_cast<float>(j) / segs) * TWO_PI;
            float c = std::cos(th), s = std::sin(th);
            m.vertices.push_back({ { radiusBottom * c, -halfH, radiusBottom * s }, { 0, -1, 0 }, { 1, 0, 0, 1 }, { 0.5f + 0.5f * c, 0.5f + 0.5f * s } });
        }
        for (int j = 0; j < segs; ++j) {
            // CW viewed from -Y: center -> j -> j+1
            m.indices.push_back(botCenter);
            m.indices.push_back(botCenter + 1 + j);
            m.indices.push_back(botCenter + 1 + j + 1);
        }
    }
    return m;
}

// Sculpted fluted architectural temple column with base plinth, torus molding, entasis fluted shaft, and capital
inline MeshData CreateFlutedColumn(float radius, float height, int flutes = 16, int segs = 64, int hSegs = 20) {
    MeshData m;

    // Base plinth (square stone block)
    m.Append(CreateBox(radius * 2.7f, 0.28f, radius * 2.7f, 0.7f), Mat4::Translate(0.0f, 0.14f, 0.0f));
    // Molded torus base ring
    m.Append(CreateCylinder(radius * 1.28f, radius * 1.08f, 0.22f, 32, true), Mat4::Translate(0.0f, 0.39f, 0.0f));

    // Fluted shaft from y = 0.50 to height - 0.50
    float yStart = 0.50f;
    float shaftH = std::max(0.5f, height - 1.00f);
    uint32_t base = static_cast<uint32_t>(m.vertices.size());

    auto evalShaftPos = [&](float u, float v) -> Vec3 {
        float th = u * TWO_PI;
        float entasis = 1.0f - 0.10f * v + 0.035f * std::sin(v * PI);
        // Smooth fade flutes at very top and bottom of shaft
        float fluteMask = Clamp(v * 10.0f, 0.0f, 1.0f) * Clamp((1.0f - v) * 10.0f, 0.0f, 1.0f);
        float fluteWave = std::fabs(std::sin(th * static_cast<float>(flutes) * 0.5f));
        float r = radius * entasis - radius * 0.075f * fluteWave * fluteMask;
        float y = yStart + v * shaftH;
        return { r * std::cos(th), y, r * std::sin(th) };
    };

    for (int iy = 0; iy <= hSegs; ++iy) {
        float v = static_cast<float>(iy) / static_cast<float>(hSegs);
        for (int ix = 0; ix <= segs; ++ix) {
            float u = static_cast<float>(ix) / static_cast<float>(segs);
            Vec3 p = evalShaftPos(u, v);
            float du = 1.0f / (segs * 4.0f);
            float dv = 1.0f / (hSegs * 4.0f);
            Vec3 pu = evalShaftPos(u + du, v) - evalShaftPos(u - du, v);
            Vec3 pv = evalShaftPos(u, std::min(1.0f, v + dv)) - evalShaftPos(u, std::max(0.0f, v - dv));
            // Outward normal: Cross(pv, pu) points outward (+X at th=0)
            Vec3 n = Normalize(Cross(pv, pu));
            Vec3 t = Normalize(pu);
            // Ensure tangent is orthogonal to normal
            t = Normalize(t - n * Dot(t, n));
            m.vertices.push_back({ p, n, { t.x, t.y, t.z, 1.0f }, { u * 4.0f, v * 3.0f } });
        }
    }

    int stride = segs + 1;
    for (int iy = 0; iy < hSegs; ++iy) {
        for (int ix = 0; ix < segs; ++ix) {
            uint32_t p00 = base + iy * stride + ix;
            uint32_t p01 = base + iy * stride + ix + 1;
            uint32_t p10 = base + (iy + 1) * stride + ix;
            uint32_t p11 = base + (iy + 1) * stride + ix + 1;
            m.indices.push_back(p00); m.indices.push_back(p10); m.indices.push_back(p11);
            m.indices.push_back(p00); m.indices.push_back(p11); m.indices.push_back(p01);
        }
    }

    // Necking + echinus capital + square abacus
    float capY = height - 0.50f;
    m.Append(CreateCylinder(radius * 0.92f, radius * 1.32f, 0.24f, 32, true), Mat4::Translate(0.0f, capY + 0.12f, 0.0f));
    m.Append(CreateBox(radius * 2.8f, 0.26f, radius * 2.8f, 0.7f), Mat4::Translate(0.0f, capY + 0.37f, 0.0f));
    return m;
}

inline MeshData CreateTorus(float majorR, float minorR, int majorSegs = 64, int minorSegs = 24) {
    MeshData m;
    for (int i = 0; i <= majorSegs; ++i) {
        float u = static_cast<float>(i) / static_cast<float>(majorSegs);
        float th = u * TWO_PI;
        float cu = std::cos(th), su = std::sin(th);
        for (int j = 0; j <= minorSegs; ++j) {
            float v = static_cast<float>(j) / static_cast<float>(minorSegs);
            float ph = v * TWO_PI;
            float cv = std::cos(ph), sv = std::sin(ph);
            float r = majorR + minorR * cv;
            Vec3 pos = { r * cu, minorR * sv, r * su };
            Vec3 n = { cv * cu, sv, cv * su };
            Vec3 t = { -su, 0.0f, cu };
            m.vertices.push_back({ pos, n, { t.x, t.y, t.z, 1.0f }, { u * 6.0f, v * 1.5f } });
        }
    }
    int stride = minorSegs + 1;
    for (int i = 0; i < majorSegs; ++i) {
        for (int j = 0; j < minorSegs; ++j) {
            uint32_t p00 = i * stride + j;
            uint32_t p01 = i * stride + (j + 1);
            uint32_t p10 = (i + 1) * stride + j;
            uint32_t p11 = (i + 1) * stride + (j + 1);
            // Verified CW front-facing: Cross(p01-p00, p10-p00) = +outward
            m.indices.push_back(p00); m.indices.push_back(p01); m.indices.push_back(p11);
            m.indices.push_back(p00); m.indices.push_back(p11); m.indices.push_back(p10);
        }
    }
    return m;
}

// Monumental stone archway: two flanking stone piers + semicircular stone arch ring + keystone
inline MeshData CreateArchway(float innerRadius, float pierHeight, float pierWidth, float depth, int archSegs = 18) {
    MeshData m;
    float halfSpan = innerRadius + pierWidth * 0.5f;

    // Left & right stone piers
    m.Append(CreateBox(pierWidth, pierHeight, depth, 0.45f), Mat4::Translate(-halfSpan, pierHeight * 0.5f, 0.0f));
    m.Append(CreateBox(pierWidth, pierHeight, depth, 0.45f), Mat4::Translate( halfSpan, pierHeight * 0.5f, 0.0f));
    // Pier bases & imposts (capitals)
    m.Append(CreateBox(pierWidth * 1.25f, 0.35f, depth * 1.22f, 0.5f), Mat4::Translate(-halfSpan, 0.175f, 0.0f));
    m.Append(CreateBox(pierWidth * 1.25f, 0.35f, depth * 1.22f, 0.5f), Mat4::Translate( halfSpan, 0.175f, 0.0f));
    m.Append(CreateBox(pierWidth * 1.22f, 0.28f, depth * 1.18f, 0.5f), Mat4::Translate(-halfSpan, pierHeight, 0.0f));
    m.Append(CreateBox(pierWidth * 1.22f, 0.28f, depth * 1.18f, 0.5f), Mat4::Translate( halfSpan, pierHeight, 0.0f));

    // Curved arch voussoir blocks from 0 to PI
    float archThickness = pierWidth * 0.88f;
    float midRadius = innerRadius + archThickness * 0.5f;
    float arcStep = PI / static_cast<float>(archSegs);
    float chordLen = 2.0f * midRadius * std::sin(arcStep * 0.5f) * 1.12f; // slight overlap prevents cracks
    MeshData segBox = CreateBox(chordLen, archThickness, depth, 0.45f);

    for (int i = 0; i < archSegs; ++i) {
        float ang = (static_cast<float>(i) + 0.5f) * arcStep;
        float cx = -std::cos(ang) * midRadius;
        float cy = pierHeight + std::sin(ang) * midRadius;
        // Tangent angle in XY plane: rotate around Z by (PI/2 - ang)
        float rotZ = (PI * 0.5f) - ang;
        Mat4 xf = Mat4::Translate(cx, cy, 0.0f) * Mat4::RotateZ(rotZ);
        m.Append(segBox, xf);
    }

    // Crown keystone at top of arch
    m.Append(CreateBox(pierWidth * 0.72f, archThickness * 1.28f, depth * 1.16f, 0.5f),
             Mat4::Translate(0.0f, pierHeight + midRadius + 0.08f, 0.0f));

    return m;
}