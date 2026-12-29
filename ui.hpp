
#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <vector>
#include <string>
#include <cstdio>
#include <cmath>
#include <cstring>
#include <cwchar>
#include "textures.hpp"
#include "scene.hpp"

inline std::wstring FormatFixedW(float val, int decimals, bool appendPct = false) {
    if (decimals <= 0) {
        int iv = static_cast<int>(std::lround(val));
        return std::to_wstring(iv) + (appendPct ? L"%" : L"");
    }
    float scale = std::pow(10.0f, static_cast<float>(decimals));
    long long scaled = static_cast<long long>(std::llround(val * scale));
    bool neg = scaled < 0;
    if (neg) scaled = -scaled;
    long long ipart = scaled / static_cast<long long>(scale);
    long long fpart = scaled % static_cast<long long>(scale);
    std::wstring out = neg ? L"-" : L"";
    out += std::to_wstring(ipart) + L".";
    std::wstring fs = std::to_wstring(fpart);
    if (static_cast<int>(fs.size()) < decimals) {
        out += std::wstring(static_cast<size_t>(decimals) - fs.size(), L'0');
    }
    out += fs;
    if (appendPct) out += L"%";
    return out;
}

struct UIVertex {
    float x, y;
    float r, g, b, a;
    float u, v;
};

struct UIContext {
    ID3D11VertexShader* vs = nullptr;
    ID3D11PixelShader* ps = nullptr;
    ID3D11InputLayout* inputLayout = nullptr;
    ID3D11Buffer* vb = nullptr;
    ID3D11Buffer* cb = nullptr;
    ID3D11ShaderResourceView* whiteTex = nullptr;
    FontAtlas font;

    std::vector<UIVertex> verts;
    int screenW = 1280;
    int screenH = 720;

    // Interactive state
    float scrollY = 0.0f;
    float maxScrollY = 0.0f;
    float panelX = 0.0f, panelY = 0.0f, panelW = 368.0f, panelH = 0.0f;
    int activeSliderId = -1;
    int hoveredSliderId = -1;
    float mouseX = -1.0f, mouseY = -1.0f;
    bool  lmbDown = false;
    bool  lmbClicked = false;
    float wheelDelta = 0.0f;

    // Toast message
    std::wstring toastMsg;
    float toastTimer = 0.0f;

    void ShowToast(const std::wstring& msg, float duration = 2.6f) {
        toastMsg = msg;
        toastTimer = duration;
    }

    void Init(ID3D11Device* dev, ID3D11DeviceContext* ctx,
              ID3DBlob* vsBlob, ID3DBlob* psBlob,
              ID3D11SamplerState* sampLinear) {
        dev->CreateVertexShader(vsBlob->GetBufferPointer(), vsBlob->GetBufferSize(), nullptr, &vs);
        dev->CreatePixelShader(psBlob->GetBufferPointer(), psBlob->GetBufferSize(), nullptr, &ps);

        D3D11_INPUT_ELEMENT_DESC ied[] = {
            { "POSITION", 0, DXGI_FORMAT_R32G32_FLOAT,       0, 0,                            D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "COLOR",    0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, D3D11_APPEND_ALIGNED_ELEMENT, D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT,       0, D3D11_APPEND_ALIGNED_ELEMENT, D3D11_INPUT_PER_VERTEX_DATA, 0 }
        };
        dev->CreateInputLayout(ied, 3, vsBlob->GetBufferPointer(), vsBlob->GetBufferSize(), &inputLayout);

        // Dynamic vertex buffer for 24,000 UI vertices
        D3D11_BUFFER_DESC vbd{};
        vbd.ByteWidth = sizeof(UIVertex) * 24000;
        vbd.Usage = D3D11_USAGE_DYNAMIC;
        vbd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
        vbd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
        dev->CreateBuffer(&vbd, nullptr, &vb);

        D3D11_BUFFER_DESC cbd{};
        cbd.ByteWidth = 16;
        cbd.Usage = D3D11_USAGE_DYNAMIC;
        cbd.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
        cbd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
        dev->CreateBuffer(&cbd, nullptr, &cb);

        // 1x1 white pixel texture for solid panels/bars
        uint8_t white[4] = { 255, 255, 255, 255 };
        TexGen::CreateD3DTextureRGBA8(dev, ctx, std::vector<uint8_t>(white, white + 4), 1, 1, nullptr, &whiteTex, false);

        // Crisp Segoe UI Cyrillic + ASCII Font Atlas
        TexGen::BuildSegoeUIFontAtlas(dev, ctx, font);
        (void)sampLinear;
    }

    ~UIContext() { Shutdown(); }

    void Shutdown() {
        font.Release();
        auto safeRel = [](auto*& p) { if (p) { p->Release(); p = nullptr; } };
        safeRel(vs);
        safeRel(ps);
        safeRel(inputLayout);
        safeRel(vb);
        safeRel(cb);
        safeRel(whiteTex);
    }

    void SetInput(int mx, int my, bool lmb, bool clicked, float wheel) {
        mouseX = static_cast<float>(mx);
        mouseY = static_cast<float>(my);
        lmbDown = lmb;
        if (clicked) lmbClicked = true;
        if (wheel != 0.0f) wheelDelta += wheel;
    }

    void Tick(float dt) {
        if (toastTimer > 0.0f) toastTimer = std::max(0.0f, toastTimer - dt);
        if (!lmbDown) activeSliderId = -1;
    }

    void AddQuad(float x0, float y0, float x1, float y1, float r, float g, float b, float a,
                 float u0 = 0.0f, float v0 = 0.0f, float u1 = 0.0f, float v1 = 0.0f) {
        if (verts.size() + 6 > 24000) return;
        UIVertex v00{ x0, y0, r, g, b, a, u0, v0 };
        UIVertex v10{ x1, y0, r, g, b, a, u1, v0 };
        UIVertex v11{ x1, y1, r, g, b, a, u1, v1 };
        UIVertex v01{ x0, y1, r, g, b, a, u0, v1 };
        // Two triangles
        verts.push_back(v00); verts.push_back(v10); verts.push_back(v11);
        verts.push_back(v00); verts.push_back(v11); verts.push_back(v01);
    }

    void DrawRect(float x, float y, float w, float h, float r, float g, float b, float a) {
        AddQuad(x, y, x + w, y + h, r, g, b, a, 0.0f, 0.0f, 0.0f, 0.0f);
    }

    void DrawBorder(float x, float y, float w, float h, float r, float g, float b, float a, float t = 1.0f) {
        DrawRect(x, y, w, t, r, g, b, a);
        DrawRect(x, y + h - t, w, t, r, g, b, a);
        DrawRect(x, y, t, h, r, g, b, a);
        DrawRect(x + w - t, y, t, h, r, g, b, a);
    }

    float MeasureText(const std::wstring& text, float scale = 1.0f) const {
        float w = 0.0f;
        for (wchar_t ch : text) {
            const GlyphInfo& g = font.Get(ch);
            w += g.advanceX * scale;
        }
        return w;
    }

    void DrawText(float x, float y, const std::wstring& text,
                  float r, float g, float b, float a = 1.0f, float scale = 1.0f) {
        float cx = x;
        for (wchar_t ch : text) {
            const GlyphInfo& gi = font.Get(ch);
            if (gi.width > 0.0f && gi.height > 0.0f) {
                float gw = gi.width * scale;
                float gh = gi.height * scale;
                AddQuad(cx, y, cx + gw, y + gh, r, g, b, a, gi.u0, gi.v0, gi.u1, gi.v1);
            }
            cx += gi.advanceX * scale;
        }
    }

    bool IsHover(float x, float y, float w, float h) const {
        return mouseX >= x && mouseX <= x + w && mouseY >= y && mouseY <= y + h;
    }

    bool IsMouseOverPanel() const {
        return cfgHoverPanel || activeSliderId >= 0;
    }
    bool cfgHoverPanel = false;

    bool Button(float x, float y, float w, float h, const std::wstring& label, bool active = false, float accentR = 0.24f, float accentG = 0.62f, float accentB = 0.96f) {
        bool hov = IsHover(x, y, w, h);
        float r = active ? accentR : (hov ? 0.22f : 0.14f);
        float g = active ? accentG : (hov ? 0.26f : 0.16f);
        float b = active ? accentB : (hov ? 0.34f : 0.21f);
        DrawRect(x, y, w, h, r, g, b, active ? 0.92f : 0.85f);
        DrawBorder(x, y, w, h, active ? 0.65f : 0.32f, active ? 0.88f : 0.38f, active ? 1.0f : 0.48f, 0.75f, 1.0f);
        float tw = MeasureText(label, 0.90f);
        DrawText(x + (w - tw) * 0.5f, y + (h - 16.0f) * 0.5f, label, 0.96f, 0.98f, 1.0f, 1.0f, 0.90f);
        return lmbClicked && hov;
    }

    bool Checkbox(float x, float y, float w, float h, const std::wstring& label, bool& value, const wchar_t* keyHint) {
        bool hov = IsHover(x, y, w, h);
        DrawRect(x, y, w, h, hov ? 0.18f : 0.12f, hov ? 0.22f : 0.14f, hov ? 0.28f : 0.19f, 0.88f);
        DrawBorder(x, y, w, h, value ? 0.22f : 0.28f, value ? 0.72f : 0.32f, value ? 0.52f : 0.40f, 0.85f, 1.0f);

        // Indicator pill
        float bx = x + 6.0f, by = y + 4.0f, bs = h - 8.0f;
        DrawRect(bx, by, bs, bs, value ? 0.18f : 0.08f, value ? 0.78f : 0.10f, value ? 0.46f : 0.13f, 1.0f);
        DrawBorder(bx, by, bs, bs, 0.45f, 0.55f, 0.62f, 0.8f, 1.0f);
        if (value) {
            DrawText(bx + 1.5f, by - 2.0f, L"✓", 0.04f, 0.08f, 0.06f, 1.0f, 0.92f);
        }

        DrawText(x + 26.0f, y + 3.0f, label, value ? 0.96f : 0.68f, value ? 0.98f : 0.72f, value ? 1.0f : 0.78f, 1.0f, 0.94f);
        if (keyHint && keyHint[0]) {
            float kw = MeasureText(keyHint, 0.82f);
            DrawText(x + w - kw - 8.0f, y + 4.0f, keyHint, 0.55f, 0.75f, 0.92f, 0.95f, 0.82f);
        }
        if (lmbClicked && hov) {
            value = !value;
            return true;
        }
        return false;
    }

    void Slider(int id, float x, float y, float w, float h, const std::wstring& label, float& val, float lo, float hi, const wchar_t* fmt = L"%.2f") {
        float norm = Clamp((val - lo) / std::max(hi - lo, 1e-6f), 0.0f, 1.0f);
        bool hov = IsHover(x, y, w, h);
        if (hov) hoveredSliderId = id;
        bool dragging = (activeSliderId == id && lmbDown);
        if (lmbClicked && hov) {
            activeSliderId = id;
            dragging = true;
        }
        if (dragging) {
            float trackX = x + 142.0f;
            float trackW = w - 190.0f;
            float newNorm = Clamp((mouseX - trackX) / std::max(trackW, 1.0f), 0.0f, 1.0f);
            val = lo + newNorm * (hi - lo);
            norm = newNorm;
        }

        DrawText(x + 4.0f, y + 1.0f, label, dragging ? 1.0f : 0.80f, dragging ? 1.0f : 0.85f, dragging ? 1.0f : 0.90f, 1.0f, 0.88f);

        float trackX = x + 142.0f;
        float trackW = w - 190.0f;
        float trackY = y + 5.0f;
        float trackH = h - 10.0f;

        // Track background
        DrawRect(trackX, trackY, trackW, trackH, 0.08f, 0.10f, 0.14f, 0.95f);
        // Track active fill
        DrawRect(trackX, trackY, trackW * norm, trackH, dragging ? 0.28f : 0.18f, dragging ? 0.78f : 0.58f, dragging ? 1.0f : 0.92f, 0.95f);
        // Thumb
        float tx = trackX + trackW * norm;
        DrawRect(tx - 2.5f, trackY - 2.0f, 5.0f, trackH + 4.0f, 0.96f, 0.98f, 1.0f, 1.0f);
        DrawBorder(trackX, trackY, trackW, trackH, 0.30f, 0.36f, 0.46f, 0.75f, 1.0f);

        // Value readout
        std::wstring valStr = FormatFixedW(val, (wcscmp(fmt, L"%.0f") == 0 || wcscmp(fmt, L"%.0f%%") == 0) ? 0 :
                                                (wcscmp(fmt, L"%.1f") == 0 ? 1 :
                                                (wcscmp(fmt, L"%.3f") == 0 ? 3 : 2)),
                                           wcscmp(fmt, L"%.0f%%") == 0);
        DrawText(trackX + trackW + 6.0f, y + 1.0f, valStr, 0.72f, 0.92f, 1.0f, 1.0f, 0.86f);
    }

    void FlushDraw(ID3D11DeviceContext* ctx, ID3D11ShaderResourceView* texSRV,
                   ID3D11SamplerState* sampLinear, ID3D11RasterizerState* rsScissor,
                   ID3D11BlendState* blendAlpha, ID3D11DepthStencilState* dsNone,
                   const D3D11_RECT* scissorRect, bool hasScissor) {
        if (verts.empty()) return;
        D3D11_MAPPED_SUBRESOURCE mapped{};
        if (SUCCEEDED(ctx->Map(vb, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
            std::memcpy(mapped.pData, verts.data(), verts.size() * sizeof(UIVertex));
            ctx->Unmap(vb, 0);
        }

        float cbData[4] = {
            static_cast<float>(screenW), static_cast<float>(screenH),
            1.0f / std::max(static_cast<float>(screenW), 1.0f),
            1.0f / std::max(static_cast<float>(screenH), 1.0f)
        };
        ctx->UpdateSubresource(cb, 0, nullptr, cbData, 0, 0);

        UINT stride = sizeof(UIVertex), offset = 0;
        ctx->IASetInputLayout(inputLayout);
        ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
        ctx->IASetVertexBuffers(0, 1, &vb, &stride, &offset);
        ctx->VSSetShader(vs, nullptr, 0);
        ctx->VSSetConstantBuffers(2, 1, &cb);
        ctx->PSSetShader(ps, nullptr, 0);
        ctx->PSSetConstantBuffers(2, 1, &cb);
        ctx->PSSetShaderResources(0, 1, &texSRV);
        ctx->PSSetSamplers(1, 1, &sampLinear);
        ctx->OMSetBlendState(blendAlpha, nullptr, 0xFFFFFFFF);
        ctx->OMSetDepthStencilState(dsNone, 0);
        ctx->RSSetState(rsScissor);
        if (hasScissor) {
            ctx->RSSetScissorRects(1, scissorRect);
        }
        ctx->Draw(static_cast<UINT>(verts.size()), 0);

        if (hasScissor) {
            D3D11_RECT fullRect{ 0, 0, screenW, screenH };
            ctx->RSSetScissorRects(1, &fullRect);
        }
        verts.clear();
    }

    void Render(ID3D11DeviceContext* ctx, EngineSettings& cfg, Camera& cam, Scene& scene,
                const std::string& gpuName, float fps, float frameMs, int drawCalls, int triCount,
                ID3D11SamplerState* sampLinear,
                ID3D11RasterizerState* rsScissor, ID3D11BlendState* blendAlpha, ID3D11DepthStencilState* dsNone) {
        screenW = std::max(1, screenW);
        screenH = std::max(1, screenH);

        D3D11_RECT fullRect{ 0, 0, screenW, screenH };
        cfgHoverPanel = cfg.showHUD && IsHover(static_cast<float>(screenW) - std::min(378.0f, static_cast<float>(screenW) - 24.0f) - 12.0f,
                                               12.0f, std::min(378.0f, static_cast<float>(screenW) - 24.0f), static_cast<float>(screenH) - 24.0f);

        // --- TOP-LEFT ENGINE TELEMETRY BAR ---
        {
            float bx = 14.0f, by = 12.0f, bw = 438.0f, bh = 56.0f;
            DrawRect(bx, by, bw, bh, 0.05f, 0.065f, 0.095f, 0.80f);
            DrawBorder(bx, by, bw, bh, 0.22f, 0.56f, 0.88f, 0.65f, 1.0f);
            DrawText(bx + 12.0f, by + 6.0f, L"AETHER ENGINE v1.0  ·  C++17 / Direct3D 11 PBR", 0.48f, 0.88f, 1.0f, 1.0f, 1.02f);

            std::wstring stats = L"FPS: " + FormatFixedW(fps, 0) + L" (" + FormatFixedW(frameMs, 2) +
                                 L" ms)  |  Draws: " + std::to_wstring(drawCalls) +
                                 L"  |  Tris: " + std::to_wstring(triCount);
            DrawText(bx + 12.0f, by + 26.0f, stats, 0.88f, 0.94f, 0.98f, 1.0f, 0.88f);

            std::wstring gpuW(gpuName.begin(), gpuName.end());
            if (gpuW.size() > 48) gpuW = gpuW.substr(0, 48) + L"...";
            DrawText(bx + 12.0f, by + 41.0f, L"GPU: " + gpuW, 0.56f, 0.68f, 0.80f, 0.95f, 0.80f);
        }

        // --- BOTTOM-LEFT CONTROLS LEGEND ---
        {
            float bx = 14.0f, bh = 28.0f, by = static_cast<float>(screenH) - bh - 12.0f;
            float bw = std::min(760.0f, static_cast<float>(screenW) - (cfg.showHUD ? panelW + 40.0f : 28.0f));
            DrawRect(bx, by, bw, bh, 0.05f, 0.065f, 0.095f, 0.76f);
            DrawBorder(bx, by, bw, bh, 0.24f, 0.34f, 0.48f, 0.55f, 1.0f);
            DrawText(bx + 10.0f, by + 5.0f,
                     L"ЛКМ/ПКМ: Орбита | Колесо: Зум | WASD/QE: Полёт | F1-F4: Камеры | O: Авто-орбита | G: Сетка | Space: Пауза | H: HUD | F12: Скрин",
                     0.82f, 0.90f, 0.96f, 0.98f, 0.82f);
        }

        // --- TOAST NOTIFICATION ---
        if (toastTimer > 0.0f && !toastMsg.empty()) {
            float alpha = Clamp(toastTimer, 0.0f, 1.0f);
            float tw = MeasureText(toastMsg, 1.0f) + 28.0f;
            float tx = (static_cast<float>(screenW) - tw) * 0.5f;
            float ty = 18.0f;
            DrawRect(tx, ty, tw, 30.0f, 0.08f, 0.22f, 0.36f, 0.90f * alpha);
            DrawBorder(tx, ty, tw, 30.0f, 0.32f, 0.82f, 1.0f, 0.95f * alpha, 1.0f);
            DrawText(tx + 14.0f, ty + 5.0f, toastMsg, 0.96f, 0.99f, 1.0f, alpha, 1.0f);
        }

        // --- RIGHT INTERACTIVE CONTROL PANEL (ALL 12 RENDERING FEATURES) ---
        if (!cfg.showHUD) {
            float bx = static_cast<float>(screenW) - 134.0f, by = 12.0f;
            if (Button(bx, by, 120.0f, 28.0f, L"Показать HUD [H]", false)) {
                cfg.showHUD = true;
            }
            FlushDraw(ctx, whiteTex, sampLinear, rsScissor, blendAlpha, dsNone, &fullRect, false);
            FlushDraw(ctx, font.srv, sampLinear, rsScissor, blendAlpha, dsNone, &fullRect, false);
            lmbClicked = false;
            wheelDelta = 0.0f;
            return;
        }

        panelW = std::min(378.0f, static_cast<float>(screenW) - 24.0f);
        panelX = static_cast<float>(screenW) - panelW - 12.0f;
        panelY = 12.0f;
        panelH = static_cast<float>(screenH) - 24.0f;

        const float headerH = 92.0f;
        const float listTop = panelY + headerH;
        const float listBottom = panelY + panelH - 8.0f;
        const float listVisibleH = std::max(60.0f, listBottom - listTop);

        // Handle scroll wheel inside panel
        if (IsHover(panelX, panelY, panelW, panelH) && wheelDelta != 0.0f) {
            scrollY = Clamp(scrollY - (wheelDelta / 120.0f) * 44.0f, 0.0f, maxScrollY);
        }

        // Draw translucent glass panel background & accent border
        DrawRect(panelX, panelY, panelW, panelH, 0.045f, 0.055f, 0.082f, 0.86f);
        DrawBorder(panelX, panelY, panelW, panelH, 0.20f, 0.56f, 0.90f, 0.72f, 1.0f);

        // Fixed Header Controls
        float cx = panelX + 10.0f;
        float cw = panelW - 20.0f;
        DrawText(cx, panelY + 6.0f, L"РЕНДЕР-ПАССЫ И ШЕЙДЕРЫ (12 ЭФФЕКТОВ)", 0.48f, 0.86f, 1.0f, 1.0f, 0.94f);

        float y = panelY + 26.0f;
        float bw4 = (cw - 12.0f) / 4.0f;
        if (Button(cx, y, bw4, 22.0f, L"Все ВКЛ", false, 0.14f, 0.58f, 0.36f)) {
            cfg.enableNoise = cfg.enableNormalMaps = cfg.enableRoughnessMap = cfg.enableAO = true;
            cfg.enableHDRI = cfg.enableSoftShadows = cfg.enablePlanarRefl = cfg.enableSSS = true;
            cfg.enableParticles = cfg.enableVolumetric = cfg.enableMotionBlur = cfg.enableColorCorr = true;
            ShowToast(L"Все 12 рендер-эффектов включены");
        }
        if (Button(cx + bw4 + 4.0f, y, bw4, 22.0f, L"Все ВЫКЛ", false, 0.58f, 0.24f, 0.24f)) {
            cfg.enableNoise = cfg.enableNormalMaps = cfg.enableRoughnessMap = cfg.enableAO = false;
            cfg.enableHDRI = cfg.enableSoftShadows = cfg.enablePlanarRefl = cfg.enableSSS = false;
            cfg.enableParticles = cfg.enableVolumetric = cfg.enableMotionBlur = cfg.enableColorCorr = false;
            ShowToast(L"Все 12 рендер-эффектов отключены (базовый рендер)");
        }
        if (Button(cx + (bw4 + 4.0f) * 2.0f, y, bw4, 22.0f, cfg.autoOrbit ? L"Орбита: ВКЛ" : L"Орбита [O]", cfg.autoOrbit)) {
            cfg.autoOrbit = !cfg.autoOrbit;
        }
        if (Button(cx + (bw4 + 4.0f) * 3.0f, y, bw4, 22.0f, L"Сброс [R]", false)) {
            cfg.ResetDefaults();
            ShowToast(L"Настройки движка сброшены");
        }

        // Sky & Camera Preset Bar
        y = panelY + 52.0f;
        const wchar_t* skyNames[4] = { L"Закат", L"Полдень", L"Ночь", L"Студия" };
        for (int i = 0; i < 4; ++i) {
            if (Button(cx + static_cast<float>(i) * (bw4 + 4.0f), y, bw4, 21.0f, skyNames[i], cfg.skyPreset == i)) {
                cfg.ApplySkyPreset(i);
                ShowToast(std::wstring(L"HDRI Небо: ") + skyNames[i]);
            }
        }
        y = panelY + 76.0f;
        const wchar_t* camNames[4] = { L"F1 Общий", L"F2 SSS/PBR", L"F3 Вода", L"F4 Лучи" };
        for (int i = 0; i < 4; ++i) {
            if (Button(cx + static_cast<float>(i) * (bw4 + 4.0f), y, bw4, 20.0f, camNames[i], false)) {
                cam.SetPreset(i);
            }
        }
        DrawRect(panelX + 8.0f, listTop - 3.0f, panelW - 16.0f, 1.0f, 0.25f, 0.45f, 0.68f, 0.65f);

        // Flush panel chrome BEFORE drawing clipped scrollable feature list
        FlushDraw(ctx, whiteTex, sampLinear, rsScissor, blendAlpha, dsNone, &fullRect, false);
        FlushDraw(ctx, font.srv, sampLinear, rsScissor, blendAlpha, dsNone, &fullRect, false);

        // --- SCROLLABLE FEATURE LIST (clipped cleanly to panel interior!) ---
        float cy = listTop + 4.0f - scrollY;
        float listStartY = cy;
        float innerW = cw - 10.0f;
        auto SectionGap = [&]() { cy += 6.0f; };
        auto RowGap = [&]() { cy += 24.0f; };
        auto SliderGap = [&]() { cy += 20.0f; };

        // 1. Procedural Noise
        Checkbox(cx, cy, innerW, 22.0f, L"1. Процедурный шум (Noise)", cfg.enableNoise, L"[1]"); RowGap();
        if (cfg.enableNoise) {
            Slider(101, cx, cy, innerW, 18.0f, L"Масштаб (Scale)", cfg.noiseScale, 0.1f, 2.0f); SliderGap();
            Slider(102, cx, cy, innerW, 18.0f, L"Сила (Strength)", cfg.noiseStrength, 0.0f, 1.5f); SliderGap();
        }
        SectionGap();

        // 2. Normal Maps
        Checkbox(cx, cy, innerW, 22.0f, L"2. Карты нормалей (Normal Maps)", cfg.enableNormalMaps, L"[2]"); RowGap();
        if (cfg.enableNormalMaps) {
            Slider(201, cx, cy, innerW, 18.0f, L"Глубина рельефа", cfg.normalStrength, 0.0f, 2.5f); SliderGap();
        }
        SectionGap();

        // 3. Roughness Map
        Checkbox(cx, cy, innerW, 22.0f, L"3. Карта шероховатости (Roughness)", cfg.enableRoughnessMap, L"[3]"); RowGap();
        if (cfg.enableRoughnessMap) {
            Slider(301, cx, cy, innerW, 18.0f, L"Масштаб Roughness", cfg.roughnessScale, 0.2f, 1.8f); SliderGap();
            Slider(302, cx, cy, innerW, 18.0f, L"Влажность (Wetness)", cfg.wetnessBias, -0.5f, 0.5f); SliderGap();
        }
        SectionGap();

        // 4. Ambient Occlusion
        Checkbox(cx, cy, innerW, 22.0f, L"4. Фоновое затенение (SSAO)", cfg.enableAO, L"[4]"); RowGap();
        if (cfg.enableAO) {
            Slider(401, cx, cy, innerW, 18.0f, L"Интенсивность AO", cfg.aoIntensity, 0.0f, 2.5f); SliderGap();
            Slider(402, cx, cy, innerW, 18.0f, L"Радиус AO (м)", cfg.aoRadius, 0.2f, 2.2f); SliderGap();
        }
        SectionGap();

        // 5. HDRI Sky & IBL
        Checkbox(cx, cy, innerW, 22.0f, L"5. Небо HDRI + IBL (Environment)", cfg.enableHDRI, L"[5]"); RowGap();
        if (cfg.enableHDRI) {
            Slider(501, cx, cy, innerW, 18.0f, L"Высота солнца (°)", cfg.sunElevationDeg, 2.0f, 82.0f, L"%.0f"); SliderGap();
            Slider(502, cx, cy, innerW, 18.0f, L"Азимут солнца (°)", cfg.sunAzimuthDeg, 0.0f, 360.0f, L"%.0f"); SliderGap();
            Slider(503, cx, cy, innerW, 18.0f, L"Яркость HDR солнца", cfg.sunIntensity, 0.5f, 9.0f); SliderGap();
        }
        SectionGap();

        // 6. Soft Shadows
        Checkbox(cx, cy, innerW, 22.0f, L"6. Мягкие тени (Soft PCF Shadows)", cfg.enableSoftShadows, L"[6]"); RowGap();
        if (cfg.enableSoftShadows) {
            Slider(601, cx, cy, innerW, 18.0f, L"Мягкость (PCF радиус)", cfg.shadowSoftness, 0.5f, 8.0f, L"%.1f"); SliderGap();
            Slider(602, cx, cy, innerW, 18.0f, L"Плотность теней", cfg.shadowStrength, 0.0f, 1.0f); SliderGap();
        }
        SectionGap();

        // 7. Planar Reflection
        Checkbox(cx, cy, innerW, 22.0f, L"7. Планарное отражение (Water)", cfg.enablePlanarRefl, L"[7]"); RowGap();
        if (cfg.enablePlanarRefl) {
            Slider(701, cx, cy, innerW, 18.0f, L"Сила отражения", cfg.reflStrength, 0.0f, 1.2f); SliderGap();
            Slider(702, cx, cy, innerW, 18.0f, L"Рябь воды (Ripples)", cfg.waterRipple, 0.0f, 1.4f); SliderGap();
        }
        SectionGap();

        // 8. Subsurface Scattering (SSS)
        Checkbox(cx, cy, innerW, 22.0f, L"8. Подповерхн. рассеяние (SSS)", cfg.enableSSS, L"[8]"); RowGap();
        if (cfg.enableSSS) {
            const wchar_t* sssNames[4] = { L"Нефрит", L"Воск", L"Кожа", L"Магма" };
            for (int i = 0; i < 4; ++i) {
                if (Button(cx + 140.0f + static_cast<float>(i) * 52.0f, cy, 48.0f, 19.0f, sssNames[i], cfg.sssMaterialPreset == i)) {
                    cfg.sssMaterialPreset = i;
                    scene.ApplySSSMaterialPreset(i);
                    ShowToast(std::wstring(L"SSS материал: ") + sssNames[i]);
                }
            }
            DrawText(cx + 4.0f, cy + 1.0f, L"Материал SSS", 0.80f, 0.85f, 0.90f, 1.0f, 0.88f);
            cy += 22.0f;
            Slider(801, cx, cy, innerW, 18.0f, L"Интенсивность SSS", cfg.sssIntensity, 0.0f, 3.0f); SliderGap();
            Slider(802, cx, cy, innerW, 18.0f, L"Искажение (Distort)", cfg.sssDistortion, 0.0f, 1.2f); SliderGap();
        }
        SectionGap();

        // 9. Particles
        Checkbox(cx, cy, innerW, 22.0f, L"9. Частицы (3D Particles)", cfg.enableParticles, L"[9]"); RowGap();
        if (cfg.enableParticles) {
            float pct = cfg.particleDensity * 100.0f;
            Slider(901, cx, cy, innerW, 18.0f, L"Количество (%)", pct, 0.0f, 100.0f, L"%.0f%%");
            cfg.particleDensity = Clamp(pct / 100.0f, 0.0f, 1.0f);
            SliderGap();
            Slider(902, cx, cy, innerW, 18.0f, L"Свечение (Glow)", cfg.particleGlow, 0.2f, 5.0f); SliderGap();
        }
        SectionGap();

        // 10. Volumetric Light
        Checkbox(cx, cy, innerW, 22.0f, L"10. Объёмный свет (Volumetric)", cfg.enableVolumetric, L"[0]"); RowGap();
        if (cfg.enableVolumetric) {
            Slider(1001, cx, cy, innerW, 18.0f, L"Плотность тумана", cfg.volDensity, 0.0f, 0.12f, L"%.3f"); SliderGap();
            Slider(1002, cx, cy, innerW, 18.0f, L"Анизотропия (HG g)", cfg.volAnisotropy, -0.5f, 0.92f); SliderGap();
            Slider(1003, cx, cy, innerW, 18.0f, L"Яркость лучей", cfg.volStrength, 0.0f, 2.5f); SliderGap();
        }
        SectionGap();

        // 11. Motion Blur
        Checkbox(cx, cy, innerW, 22.0f, L"11. Размытие в движении (Blur)", cfg.enableMotionBlur, L"[-]"); RowGap();
        if (cfg.enableMotionBlur) {
            Slider(1101, cx, cy, innerW, 18.0f, L"Выдержка (Shutter)", cfg.motionBlurStrength, 0.0f, 2.5f); SliderGap();
        }
        SectionGap();

        // 12. Color Correction & Bloom
        Checkbox(cx, cy, innerW, 22.0f, L"12. Цветокоррекция + Bloom", cfg.enableColorCorr, L"[=]"); RowGap();
        if (cfg.enableColorCorr) {
            const wchar_t* tmNames[3] = { L"ACES", L"AgX", L"Neutral" };
            DrawText(cx + 4.0f, cy + 1.0f, L"Tone Mapping", 0.80f, 0.85f, 0.90f, 1.0f, 0.88f);
            for (int i = 0; i < 3; ++i) {
                if (Button(cx + 140.0f + static_cast<float>(i) * 69.0f, cy, 65.0f, 19.0f, tmNames[i], cfg.toneMapMode == i)) {
                    cfg.toneMapMode = i;
                }
            }
            cy += 22.0f;
            const wchar_t* grNames[4] = { L"Нейтр", L"Кино", L"Тёплый", L"Нуар" };
            DrawText(cx + 4.0f, cy + 1.0f, L"Грейдинг (LUT)", 0.80f, 0.85f, 0.90f, 1.0f, 0.88f);
            for (int i = 0; i < 4; ++i) {
                if (Button(cx + 140.0f + static_cast<float>(i) * 52.0f, cy, 48.0f, 19.0f, grNames[i], cfg.gradingPreset == i)) {
                    cfg.ApplyGradingPreset(i);
                    ShowToast(std::wstring(L"Грейдинг: ") + grNames[i]);
                }
            }
            cy += 22.0f;
            Slider(1201, cx, cy, innerW, 18.0f, L"Экспозиция (EV)", cfg.exposure, -1.5f, 1.8f); SliderGap();
            Slider(1202, cx, cy, innerW, 18.0f, L"Контраст (Contrast)", cfg.contrast, 0.5f, 1.8f); SliderGap();
            Slider(1203, cx, cy, innerW, 18.0f, L"Насыщенность", cfg.saturation, 0.0f, 2.0f); SliderGap();
            Slider(1204, cx, cy, innerW, 18.0f, L"Температура (K)", cfg.temperature, -0.6f, 0.6f); SliderGap();
            Slider(1205, cx, cy, innerW, 18.0f, L"HDR Bloom", cfg.bloomStrength, 0.0f, 1.2f); SliderGap();
        }

        float listEndY = cy + scrollY + 12.0f;
        float contentH = listEndY - listStartY;
        maxScrollY = std::max(0.0f, contentH - listVisibleH);
        scrollY = Clamp(scrollY, 0.0f, maxScrollY);

        // Draw clipped scrollable feature list
        D3D11_RECT listClip{
            static_cast<LONG>(panelX + 1.0f),
            static_cast<LONG>(listTop),
            static_cast<LONG>(panelX + panelW - 1.0f),
            static_cast<LONG>(listBottom)
        };
        FlushDraw(ctx, whiteTex, sampLinear, rsScissor, blendAlpha, dsNone, &listClip, true);
        FlushDraw(ctx, font.srv, sampLinear, rsScissor, blendAlpha, dsNone, &listClip, true);

        // Draw crisp scrollbar track & thumb if scrollable
        if (maxScrollY > 1.0f) {
            float sbX = panelX + panelW - 8.0f;
            float sbY = listTop + 2.0f;
            float sbH = listVisibleH - 4.0f;
            DrawRect(sbX, sbY, 4.0f, sbH, 0.12f, 0.16f, 0.22f, 0.75f);
            float thumbH = std::max(28.0f, sbH * (listVisibleH / std::max(contentH, 1.0f)));
            float thumbY = sbY + (sbH - thumbH) * (scrollY / maxScrollY);
            DrawRect(sbX, thumbY, 4.0f, thumbH, 0.34f, 0.76f, 1.0f, 0.92f);
            FlushDraw(ctx, whiteTex, sampLinear, rsScissor, blendAlpha, dsNone, &fullRect, false);
        }

        lmbClicked = false;
        wheelDelta = 0.0f;
    }
};