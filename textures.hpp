
#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <vector>
#include <string>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <unordered_map>
#include "math3d.hpp"

struct GlyphInfo {
    float u0 = 0, v0 = 0, u1 = 0, v1 = 0;
    float width = 0, height = 0;
    float advanceX = 0;
};

struct FontAtlas {
    ID3D11Texture2D* texture = nullptr;
    ID3D11ShaderResourceView* srv = nullptr;
    int texW = 1024;
    int texH = 512;
    float lineHeight = 20.0f;
    std::unordered_map<wchar_t, GlyphInfo> glyphs;
    GlyphInfo fallbackGlyph{};

    ~FontAtlas() { Release(); }
    void Release() {
        if (srv) { srv->Release(); srv = nullptr; }
        if (texture) { texture->Release(); texture = nullptr; }
    }
    const GlyphInfo& Get(wchar_t ch) const {
        auto it = glyphs.find(ch);
        if (it != glyphs.end()) return it->second;
        return fallbackGlyph;
    }
};

namespace TexGen {

// Seamless periodic value noise (periodic over integer period P)
inline float Hash2(int x, int y, int seed) {
    uint32_t h = static_cast<uint32_t>(x * 374761393u + y * 668265263u + seed * 2147483647u);
    h = (h ^ (h >> 13)) * 1274126177u;
    h ^= (h >> 16);
    return static_cast<float>(h & 0x00FFFFFFu) / static_cast<float>(0x01000000u);
}

inline float PeriodicNoise(float x, float y, int period, int seed) {
    float fx = std::floor(x);
    float fy = std::floor(y);
    int ix = static_cast<int>(fx);
    int iy = static_cast<int>(fy);
    float tx = x - fx;
    float ty = y - fy;
    float ux = tx * tx * (3.0f - 2.0f * tx);
    float uy = ty * ty * (3.0f - 2.0f * ty);

    auto wrap = [&](int v) { int r = v % period; return r < 0 ? r + period : r; };
    int x0 = wrap(ix), x1 = wrap(ix + 1);
    int y0 = wrap(iy), y1 = wrap(iy + 1);

    float a = Hash2(x0, y0, seed);
    float b = Hash2(x1, y0, seed);
    float c = Hash2(x0, y1, seed);
    float d = Hash2(x1, y1, seed);
    return Lerp(Lerp(a, b, ux), Lerp(c, d, ux), uy);
}

inline float PeriodicFBM(float u, float v, int basePeriod, int octaves, int seed) {
    float sum = 0.0f;
    float amp = 0.5f;
    float norm = 0.0f;
    int period = basePeriod;
    for (int o = 0; o < octaves; ++o) {
        sum += amp * PeriodicNoise(u * period, v * period, period, seed + o * 31);
        norm += amp;
        amp *= 0.5f;
        period *= 2;
    }
    return sum / norm;
}

inline float PeriodicWorley(float u, float v, int cells, int seed) {
    float px = u * static_cast<float>(cells);
    float py = v * static_cast<float>(cells);
    int ix = static_cast<int>(std::floor(px));
    int iy = static_cast<int>(std::floor(py));
    float minD = 10.0f;
    auto wrap = [&](int c) { int r = c % cells; return r < 0 ? r + cells : r; };
    for (int dy = -1; dy <= 1; ++dy) {
        for (int dx = -1; dx <= 1; ++dx) {
            int cx = wrap(ix + dx);
            int cy = wrap(iy + dy);
            float ox = static_cast<float>(ix + dx) + Hash2(cx, cy, seed) * 0.8f + 0.1f;
            float oy = static_cast<float>(iy + dy) + Hash2(cx, cy, seed + 97) * 0.8f + 0.1f;
            float ddx = px - ox;
            float ddy = py - oy;
            float d2 = ddx * ddx + ddy * ddy;
            if (d2 < minD) minD = d2;
        }
    }
    return std::sqrt(minD);
}

inline void CreateD3DTextureRGBA8(ID3D11Device* dev, ID3D11DeviceContext* ctx,
                                  const std::vector<uint8_t>& rgba, int w, int h,
                                  ID3D11Texture2D** outTex, ID3D11ShaderResourceView** outSRV,
                                  bool generateMips = true) {
    D3D11_TEXTURE2D_DESC desc{};
    desc.Width = static_cast<UINT>(w);
    desc.Height = static_cast<UINT>(h);
    desc.MipLevels = generateMips ? 0 : 1;
    desc.ArraySize = 1;
    desc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    desc.SampleDesc.Count = 1;
    desc.Usage = D3D11_USAGE_DEFAULT;
    desc.BindFlags = D3D11_BIND_SHADER_RESOURCE | (generateMips ? D3D11_BIND_RENDER_TARGET : 0);
    desc.MiscFlags = generateMips ? D3D11_RESOURCE_MISC_GENERATE_MIPS : 0;

    if (outTex) *outTex = nullptr;
    if (outSRV) *outSRV = nullptr;
    ID3D11Texture2D* tex = nullptr;
    if (FAILED(dev->CreateTexture2D(&desc, nullptr, &tex))) return;

    UINT pitch = static_cast<UINT>(w * 4);
    ctx->UpdateSubresource(tex, 0, nullptr, rgba.data(), pitch, 0);

    D3D11_SHADER_RESOURCE_VIEW_DESC srvDesc{};
    srvDesc.Format = desc.Format;
    srvDesc.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2D;
    srvDesc.Texture2D.MostDetailedMip = 0;
    srvDesc.Texture2D.MipLevels = static_cast<UINT>(-1);

    ID3D11ShaderResourceView* srv = nullptr;
    dev->CreateShaderResourceView(tex, &srvDesc, &srv);
    if (generateMips && srv) ctx->GenerateMips(srv);

    if (outTex) *outTex = tex;
    else tex->Release();
    if (outSRV) *outSRV = srv;
}

inline void HeightToNormalAndRMA(const std::vector<float>& height, const std::vector<float>& rough,
                                 const std::vector<float>& ao, const std::vector<float>& metal,
                                 int w, int h, float strength,
                                 std::vector<uint8_t>& outNormalRGBA,
                                 std::vector<uint8_t>& outRmaRGBA) {
    outNormalRGBA.resize(static_cast<size_t>(w) * h * 4);
    outRmaRGBA.resize(static_cast<size_t>(w) * h * 4);

    auto sampleH = [&](int x, int y) -> float {
        int wx = (x % w + w) % w;
        int wy = (y % h + h) % h;
        return height[static_cast<size_t>(wy) * w + wx];
    };

    for (int y = 0; y < h; ++y) {
        for (int x = 0; x < w; ++x) {
            // 3x3 Sobel derivative for crisp, artifact-free tangent-space normals
            float tl = sampleH(x - 1, y - 1);
            float t  = sampleH(x,     y - 1);
            float tr = sampleH(x + 1, y - 1);
            float l  = sampleH(x - 1, y);
            float r  = sampleH(x + 1, y);
            float bl = sampleH(x - 1, y + 1);
            float b  = sampleH(x,     y + 1);
            float br = sampleH(x + 1, y + 1);

            float dX = (tr + 2.0f * r + br) - (tl + 2.0f * l + bl);
            float dY = (bl + 2.0f * b + br) - (tl + 2.0f * t + tr);

            Vec3 n = Normalize({ -dX * strength, -dY * strength, 1.0f });
            size_t idx = (static_cast<size_t>(y) * w + x) * 4;
            outNormalRGBA[idx + 0] = static_cast<uint8_t>(Clamp(n.x * 0.5f + 0.5f, 0.0f, 1.0f) * 255.0f);
            outNormalRGBA[idx + 1] = static_cast<uint8_t>(Clamp(n.y * 0.5f + 0.5f, 0.0f, 1.0f) * 255.0f);
            outNormalRGBA[idx + 2] = static_cast<uint8_t>(Clamp(n.z * 0.5f + 0.5f, 0.0f, 1.0f) * 255.0f);
            outNormalRGBA[idx + 3] = 255;

            float rg = Clamp(rough[static_cast<size_t>(y) * w + x], 0.04f, 1.0f);
            float a  = Clamp(ao[static_cast<size_t>(y) * w + x], 0.0f, 1.0f);
            float mt = Clamp(metal[static_cast<size_t>(y) * w + x], 0.0f, 1.0f);
            outRmaRGBA[idx + 0] = static_cast<uint8_t>(rg * 255.0f);
            outRmaRGBA[idx + 1] = static_cast<uint8_t>(a  * 255.0f);
            outRmaRGBA[idx + 2] = static_cast<uint8_t>(mt * 255.0f);
            outRmaRGBA[idx + 3] = 255;
        }
    }
}

// 1. Carved Stone Ashlar Tiles (Normal + Roughness + Cavity AO)
inline void GenerateStoneTileMaps(ID3D11Device* dev, ID3D11DeviceContext* ctx,
                                  ID3D11ShaderResourceView** outNormal,
                                  ID3D11ShaderResourceView** outRMA) {
    const int S = 512;
    std::vector<float> height(S * S), rough(S * S), ao(S * S), metal(S * S, 0.0f);

    const int rows = 4;
    const int cols = 4;
    for (int y = 0; y < S; ++y) {
        float v = static_cast<float>(y) / S;
        int row = static_cast<int>(v * rows);
        float fy = std::fmod(v * rows, 1.0f);
        float rowShift = (row % 2 == 1) ? 0.5f : 0.0f;

        for (int x = 0; x < S; ++x) {
            float u = static_cast<float>(x) / S;
            float su = std::fmod(u + rowShift / cols, 1.0f);
            int col = static_cast<int>(su * cols);
            float fx = std::fmod(su * cols, 1.0f);

            // Beveled stone block edges
            float edgeX = std::min(fx, 1.0f - fx);
            float edgeY = std::min(fy, 1.0f - fy);
            float edge = std::min(edgeX, edgeY);
            float bevel = Clamp((edge - 0.032f) / 0.055f, 0.0f, 1.0f);
            bevel = bevel * bevel * (3.0f - 2.0f * bevel);

            // Subtle per-tile height & roughness variation
            float tileRand = Hash2(col, row, 17);
            float tileRoughOff = (Hash2(col, row, 53) - 0.5f) * 0.16f;

            // Chiseled grain + cracks via FBM & Worley
            float fbm = PeriodicFBM(u, v, 8, 5, 101);
            float fine = PeriodicFBM(u, v, 32, 3, 211);
            float worley = PeriodicWorley(u, v, 10, 307);
            float crack = Clamp((worley - 0.06f) * 8.0f, 0.0f, 1.0f);

            float hVal = bevel * (0.72f + tileRand * 0.12f + fbm * 0.18f + fine * 0.06f) * (0.85f + 0.15f * crack);
            float rVal = Lerp(0.92f, Clamp(0.42f + tileRoughOff + (1.0f - fbm) * 0.34f + (1.0f - fine) * 0.12f, 0.12f, 0.94f), bevel);
            // Polished worn sheen near center of some slabs
            float centerDist = std::sqrt((fx - 0.5f) * (fx - 0.5f) + (fy - 0.5f) * (fy - 0.5f));
            if (tileRand > 0.45f && centerDist < 0.34f) {
                float polish = (1.0f - centerDist / 0.34f) * 0.25f;
                rVal = Clamp(rVal - polish, 0.10f, 0.95f);
            }
            float aoVal = Lerp(0.28f, Clamp(0.72f + bevel * 0.28f, 0.0f, 1.0f), bevel) * (0.78f + 0.22f * crack);

            size_t i = static_cast<size_t>(y) * S + x;
            height[i] = hVal;
            rough[i] = rVal;
            ao[i] = aoVal;
        }
    }

    std::vector<uint8_t> normRGBA, rmaRGBA;
    HeightToNormalAndRMA(height, rough, ao, metal, S, S, 3.2f, normRGBA, rmaRGBA);
    CreateD3DTextureRGBA8(dev, ctx, normRGBA, S, S, nullptr, outNormal, true);
    CreateD3DTextureRGBA8(dev, ctx, rmaRGBA, S, S, nullptr, outRMA, true);
}

// 2. Hammered Bronze / Brushed Metal PBR Set (Normal + Roughness)
inline void GenerateMetalMaps(ID3D11Device* dev, ID3D11DeviceContext* ctx,
                              ID3D11ShaderResourceView** outNormal,
                              ID3D11ShaderResourceView** outRMA) {
    const int S = 512;
    std::vector<float> height(S * S), rough(S * S), ao(S * S), metal(S * S, 1.0f);

    for (int y = 0; y < S; ++y) {
        float v = static_cast<float>(y) / S;
        for (int x = 0; x < S; ++x) {
            float u = static_cast<float>(x) / S;
            float dimple = PeriodicWorley(u, v, 14, 503);
            float brush = PeriodicNoise(u * 6.0f, v * 96.0f, 96, 619) * 0.5f +
                          PeriodicNoise(u * 12.0f, v * 192.0f, 192, 701) * 0.5f;
            float hVal = dimple * 0.65f + brush * 0.14f;
            float rVal = Clamp(0.14f + (1.0f - Clamp(dimple * 1.3f, 0.0f, 1.0f)) * 0.42f + brush * 0.10f, 0.10f, 0.72f);
            float aoVal = Clamp(0.68f + dimple * 0.38f, 0.45f, 1.0f);
            size_t i = static_cast<size_t>(y) * S + x;
            height[i] = hVal;
            rough[i] = rVal;
            ao[i] = aoVal;
        }
    }

    std::vector<uint8_t> normRGBA, rmaRGBA;
    HeightToNormalAndRMA(height, rough, ao, metal, S, S, 3.8f, normRGBA, rmaRGBA);
    CreateD3DTextureRGBA8(dev, ctx, normRGBA, S, S, nullptr, outNormal, true);
    CreateD3DTextureRGBA8(dev, ctx, rmaRGBA, S, S, nullptr, outRMA, true);
}

// 3. Basalt / Organic Relief PBR Set
inline void GenerateBasaltMaps(ID3D11Device* dev, ID3D11DeviceContext* ctx,
                               ID3D11ShaderResourceView** outNormal,
                               ID3D11ShaderResourceView** outRMA) {
    const int S = 512;
    std::vector<float> height(S * S), rough(S * S), ao(S * S), metal(S * S, 0.0f);

    for (int y = 0; y < S; ++y) {
        float v = static_cast<float>(y) / S;
        for (int x = 0; x < S; ++x) {
            float u = static_cast<float>(x) / S;
            float fbm = PeriodicFBM(u, v, 6, 5, 811);
            float ridge = 1.0f - std::fabs(PeriodicFBM(u, v, 8, 4, 919) * 2.0f - 1.0f);
            float pores = PeriodicWorley(u, v, 24, 1013);
            float hVal = fbm * 0.55f + ridge * ridge * 0.35f + Clamp(pores, 0.0f, 1.0f) * 0.10f;
            // Mineral veins are smooth & glossy; pores are matte
            float veinMask = Clamp((ridge - 0.72f) * 5.0f, 0.0f, 1.0f);
            float rVal = Lerp(0.78f - fbm * 0.16f, 0.15f, veinMask);
            float aoVal = Clamp(0.50f + hVal * 0.55f, 0.35f, 1.0f);
            size_t i = static_cast<size_t>(y) * S + x;
            height[i] = hVal;
            rough[i] = rVal;
            ao[i] = aoVal;
        }
    }

    std::vector<uint8_t> normRGBA, rmaRGBA;
    HeightToNormalAndRMA(height, rough, ao, metal, S, S, 4.2f, normRGBA, rmaRGBA);
    CreateD3DTextureRGBA8(dev, ctx, normRGBA, S, S, nullptr, outNormal, true);
    CreateD3DTextureRGBA8(dev, ctx, rmaRGBA, S, S, nullptr, outRMA, true);
}

// 4. Seamless Water Ripple Normal Map
inline void GenerateWaterNormalMap(ID3D11Device* dev, ID3D11DeviceContext* ctx,
                                   ID3D11ShaderResourceView** outNormal) {
    const int S = 256;
    std::vector<float> height(S * S), rough(S * S, 0.08f), ao(S * S, 1.0f), metal(S * S, 0.0f);
    for (int y = 0; y < S; ++y) {
        float v = static_cast<float>(y) / S;
        for (int x = 0; x < S; ++x) {
            float u = static_cast<float>(x) / S;
            float w1 = std::sin((u * 4.0f + v * 2.0f) * TWO_PI) * 0.25f;
            float w2 = std::sin((-u * 3.0f + v * 5.0f) * TWO_PI) * 0.20f;
            float w3 = std::sin((u * 7.0f - v * 6.0f) * TWO_PI) * 0.12f;
            float fbm = PeriodicFBM(u, v, 8, 4, 1301);
            height[static_cast<size_t>(y) * S + x] = w1 + w2 + w3 + fbm * 0.45f;
        }
    }
    std::vector<uint8_t> normRGBA, dummyRMA;
    HeightToNormalAndRMA(height, rough, ao, metal, S, S, 2.2f, normRGBA, dummyRMA);
    CreateD3DTextureRGBA8(dev, ctx, normRGBA, S, S, nullptr, outNormal, true);
}

// 5. 4x4 SSAO Rotation Noise Texture
inline void GenerateSSAONoiseTexture(ID3D11Device* dev, ID3D11DeviceContext* ctx, ID3D11ShaderResourceView** outNoise) {
    const int S = 4;
    std::vector<uint8_t> rgba(S * S * 4);
    const float angles[16] = {
        0.13f, 1.71f, 3.19f, 4.88f,
        2.41f, 5.62f, 0.89f, 3.94f,
        4.27f, 1.15f, 5.13f, 2.73f,
        5.89f, 3.51f, 1.98f, 0.44f
    };
    for (int i = 0; i < 16; ++i) {
        float a = angles[i];
        rgba[i * 4 + 0] = static_cast<uint8_t>((std::cos(a) * 0.5f + 0.5f) * 255.0f);
        rgba[i * 4 + 1] = static_cast<uint8_t>((std::sin(a) * 0.5f + 0.5f) * 255.0f);
        rgba[i * 4 + 2] = 128;
        rgba[i * 4 + 3] = 255;
    }
    CreateD3DTextureRGBA8(dev, ctx, rgba, S, S, nullptr, outNoise, false);
}

// 6. Native GDI Cyrillic + ASCII Font Atlas for Direct3D 11 Engine HUD
inline bool BuildSegoeUIFontAtlas(ID3D11Device* dev, ID3D11DeviceContext* ctx, FontAtlas& outAtlas) {
    outAtlas.Release();
    const int W = outAtlas.texW;
    const int H = outAtlas.texH;

    BITMAPINFO bmi{};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = W;
    bmi.bmiHeader.biHeight = -H; // top-down DIB
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;

    void* bits = nullptr;
    HDC memDC = CreateCompatibleDC(nullptr);
    HBITMAP hBmp = CreateDIBSection(memDC, &bmi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (!hBmp || !bits) {
        if (hBmp) DeleteObject(hBmp);
        DeleteDC(memDC);
        return false;
    }

    HGDIOBJ oldBmp = SelectObject(memDC, hBmp);
    std::memset(bits, 0, static_cast<size_t>(W) * H * 4);

    // Crisp Segoe UI at ~14px logical height (-15 in MM_TEXT)
    HFONT hFont = CreateFontW(
        -15, 0, 0, 0, FW_SEMIBOLD, FALSE, FALSE, FALSE,
        DEFAULT_CHARSET, OUT_TT_PRECIS, CLIP_DEFAULT_PRECIS,
        ANTIALIASED_QUALITY, DEFAULT_PITCH | FF_SWISS, L"Segoe UI");
    HGDIOBJ oldFont = SelectObject(memDC, hFont);
    SetBkMode(memDC, TRANSPARENT);
    SetTextColor(memDC, RGB(255, 255, 255));

    // Character set: ASCII 32..126 + Russian Cyrillic + useful UI symbols
    std::vector<wchar_t> chars;
    for (wchar_t c = 32; c <= 126; ++c) chars.push_back(c);
    for (wchar_t c = 0x0410; c <= 0x044F; ++c) chars.push_back(c); // А-Я, а-я
    const wchar_t extras[] = {
        L'Ё', L'ё', L'№', L'°', L'·', L'•', L'—', L'–',
        L'«', L'»', L'±', L'×', L'→', L'←', L'↑', L'↓', L'✓', L'●'
    };
    for (wchar_t c : extras) chars.push_back(c);

    int curX = 2;
    int curY = 2;
    int rowH = 22;
    outAtlas.glyphs.clear();

    for (wchar_t ch : chars) {
        SIZE sz{};
        wchar_t buf[2] = { ch, 0 };
        GetTextExtentPoint32W(memDC, buf, 1, &sz);
        int gw = std::max(1, static_cast<int>(sz.cx));
        int gh = std::max(1, static_cast<int>(sz.cy));
        if (curX + gw + 3 >= W) {
            curX = 2;
            curY += rowH;
        }
        if (curY + gh >= H) break;

        TextOutW(memDC, curX, curY, buf, 1);

        GlyphInfo gi{};
        gi.u0 = static_cast<float>(curX) / static_cast<float>(W);
        gi.v0 = static_cast<float>(curY) / static_cast<float>(H);
        gi.u1 = static_cast<float>(curX + gw) / static_cast<float>(W);
        gi.v1 = static_cast<float>(curY + gh) / static_cast<float>(H);
        gi.width = static_cast<float>(gw);
        gi.height = static_cast<float>(gh);
        gi.advanceX = static_cast<float>(std::max<int>(gw, static_cast<int>(sz.cx)));
        outAtlas.glyphs[ch] = gi;
        curX += gw + 3;
    }

    outAtlas.lineHeight = 19.0f;
    outAtlas.fallbackGlyph = outAtlas.Get(L'?');

    SelectObject(memDC, oldFont);
    SelectObject(memDC, oldBmp);
    DeleteObject(hFont);
    DeleteObject(hBmp);
    DeleteDC(memDC);

    // Convert grayscale coverage into white RGBA8 texture
    const uint8_t* src = static_cast<const uint8_t*>(bits);
    std::vector<uint8_t> rgba(static_cast<size_t>(W) * H * 4);
    for (size_t i = 0; i < static_cast<size_t>(W) * H; ++i) {
        uint8_t a = src[i * 4 + 0]; // B channel == G == R coverage
        rgba[i * 4 + 0] = 255;
        rgba[i * 4 + 1] = 255;
        rgba[i * 4 + 2] = 255;
        rgba[i * 4 + 3] = a;
    }
    CreateD3DTextureRGBA8(dev, ctx, rgba, W, H, &outAtlas.texture, &outAtlas.srv, false);
    return outAtlas.srv != nullptr;
}

} // namespace TexGen