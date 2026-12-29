
#pragma once
#ifndef NOMINMAX
#define NOMINMAX
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <dxgi.h>
#include <d3dcompiler.h>
#include <vector>
#include <string>
#include <cstdio>
#include <cstring>
#include <cmath>
#include <algorithm>
#include <memory>

#ifdef _MSC_VER
#pragma comment(lib, "d3d11.lib")
#pragma comment(lib, "dxgi.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "gdi32.lib")
#endif

#include "math3d.hpp"
#include "mesh.hpp"
#include "textures.hpp"
#include "shaders_hlsl.hpp"
#include "scene.hpp"
#include "ui.hpp"

// Dynamic D3DCompile loader (guarantees linking on MSVC, MinGW-w64, and Clang without d3dcompiler.lib issues!)
using D3DCompileFn = HRESULT(WINAPI*)(
    LPCVOID pSrcData, SIZE_T SrcDataSize, LPCSTR pSourceName,
    const D3D_SHADER_MACRO* pDefines, ID3DInclude* pInclude,
    LPCSTR pEntrypoint, LPCSTR pTarget, UINT Flags1, UINT Flags2,
    ID3DBlob** ppCode, ID3DBlob** ppErrorMsgs);

struct alignas(16) FrameCB {
    Mat4 viewProj;
    Mat4 prevViewProj;
    Mat4 view;
    Mat4 proj;
    Mat4 invViewProj;
    Mat4 invView;
    Mat4 lightVP;

    Vec4 camPosTime;
    Vec4 sunDirInt;
    Vec4 sunColor;
    Vec4 ambientColor;
    Vec4 screenRes;
    Vec4 clipParams;
    Vec4 pointLight0;
    Vec4 pointLight1;
    Vec4 pointColor0;
    Vec4 pointColor1;
    Vec4 noiseParams;
    Vec4 surfaceParams;
    Vec4 shadowParams;
    Vec4 aoParams;
    Vec4 waterParams;
    Vec4 sssParams;
    Vec4 volParams;
    Vec4 postParams;
    Vec4 gradeParams0;
    Vec4 gradeParams1;
    Vec4 lift;
    Vec4 gamma;
    Vec4 gain;
};

struct alignas(16) ObjectCB {
    Mat4 world;
    Mat4 prevWorld;
    Mat4 normalMat;

    Vec4 baseColorMet;
    Vec4 matParams;
    Vec4 sssColor;
    Vec4 extraParams;
};

struct MeshGPU {
    ID3D11Buffer* vb = nullptr;
    ID3D11Buffer* ib = nullptr;
    UINT indexCount = 0;
    void Release() {
        if (vb) { vb->Release(); vb = nullptr; }
        if (ib) { ib->Release(); ib = nullptr; }
    }
};

struct TexRT {
    ID3D11Texture2D* tex = nullptr;
    ID3D11RenderTargetView* rtv = nullptr;
    ID3D11ShaderResourceView* srv = nullptr;
    int w = 0, h = 0;
    void Release() {
        if (srv) { srv->Release(); srv = nullptr; }
        if (rtv) { rtv->Release(); rtv = nullptr; }
        if (tex) { tex->Release(); tex = nullptr; }
        w = h = 0;
    }
};

struct DepthRT {
    ID3D11Texture2D* tex = nullptr;
    ID3D11DepthStencilView* dsv = nullptr;
    ID3D11ShaderResourceView* srv = nullptr;
    int w = 0, h = 0;
    void Release() {
        if (srv) { srv->Release(); srv = nullptr; }
        if (dsv) { dsv->Release(); dsv = nullptr; }
        if (tex) { tex->Release(); tex = nullptr; }
        w = h = 0;
    }
};

struct InputState {
    int mouseX = 0, mouseY = 0;
    int lastMouseX = 0, lastMouseY = 0;
    bool lmbDown = false;
    bool rmbDown = false;
    bool lmbClicked = false;
    float wheelDelta = 0.0f;
    bool keys[256] = {};
    bool keyPressed[256] = {};
};

class AetherEngine {
public:
    EngineSettings cfg;
    Scene scene;
    Camera cam;
    UIContext ui;

    std::string gpuName = "Direct3D 11 GPU";
    float fpsSmooth = 60.0f;
    float frameMsSmooth = 16.6f;
    int lastDrawCalls = 0;
    int lastTriCount = 0;
    bool quitRequested = false;

    bool Init(HWND hwnd, int width, int height) {
        hwnd_ = hwnd;
        width_ = std::max(320, width);
        height_ = std::max(240, height);

        // Load D3DCompile dynamically
        HMODULE hD3DC = LoadLibraryA("d3dcompiler_47.dll");
        if (!hD3DC) hD3DC = LoadLibraryA("d3dcompiler_46.dll");
        if (!hD3DC) {
            ShowError(L"Не удалось загрузить d3dcompiler_47.dll (требуется Windows 10/11).");
            return false;
        }
#if defined(__MINGW32__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wcast-function-type"
#endif
        d3dCompile_ = reinterpret_cast<D3DCompileFn>(GetProcAddress(hD3DC, "D3DCompile"));
#if defined(__MINGW32__)
#pragma GCC diagnostic pop
#endif
        if (!d3dCompile_) {
            ShowError(L"Не найдена функция D3DCompile в d3dcompiler_47.dll.");
            return false;
        }

        if (!InitD3D(hwnd)) return false;
        InitRenderStates();
        if (!InitShaders()) return false;
        InitBuffers();
        InitProceduralTextures();

        scene.Init();
        UploadSceneMeshes();
        ui.Init(dev_, ctx_, uiVSBlob_, uiPSBlob_, sampLinear_);

        CreateShadowTarget();
        CreateIBLTargets();
        CreateWindowTargets(width_, height_);
        skyDirty_ = true;

        return true;
    }

    void Resize(int w, int h) {
        w = std::max(320, w);
        h = std::max(240, h);
        if (w == width_ && h == height_ && backRTV_ != nullptr) return;
        width_ = w;
        height_ = h;
        CreateWindowTargets(width_, height_);
    }

    void Shutdown() {
        if (ctx_) ctx_->ClearState();
        ui.Shutdown();
        for (auto& m : meshesGPU_) m.Release();
        meshesGPU_.clear();

        auto relRT = [](TexRT& t) { t.Release(); };
        auto relD = [](DepthRT& d) { d.Release(); };
        relD(shadowRT_);
        relD(mainDepth_);
        relD(reflDepth_);
        relRT(viewNormRT_);
        relRT(thicknessRT0_);
        relRT(thicknessRT1_);
        relRT(ssaoRT0_);
        relRT(ssaoRT1_);
        relRT(reflRT_);
        relRT(hdrRT_);
        relRT(velRT_);
        relRT(volRT_);
        relRT(sceneVolRT_);
        relRT(motionRT_);
        relRT(bloomRT0_);
        relRT(bloomRT1_);

        for (int i = 0; i < 6; ++i) {
            if (iblDiffRTV_[i]) { iblDiffRTV_[i]->Release(); iblDiffRTV_[i] = nullptr; }
            for (int m = 0; m < 6; ++m) {
                if (iblSpecRTV_[i][m]) { iblSpecRTV_[i][m]->Release(); iblSpecRTV_[i][m] = nullptr; }
            }
        }
        if (iblDiffTex_) { iblDiffTex_->Release(); iblDiffTex_ = nullptr; }
        if (iblDiffSRV_) { iblDiffSRV_->Release(); iblDiffSRV_ = nullptr; }
        if (iblSpecTex_) { iblSpecTex_->Release(); iblSpecTex_ = nullptr; }
        if (iblSpecSRV_) { iblSpecSRV_->Release(); iblSpecSRV_ = nullptr; }

        auto safeRel = [](auto*& p) { if (p) { p->Release(); p = nullptr; } };
        safeRel(backRTV_);
        safeRel(swapChain_);
        safeRel(ctx_);
        safeRel(dev_);

        safeRel(rsCullBack_); safeRel(rsCullFront_); safeRel(rsCullNone_);
        safeRel(rsWireframe_); safeRel(rsScissor_);
        safeRel(dsDefault_); safeRel(dsReadOnly_); safeRel(dsNone_);
        safeRel(blendOpaque_); safeRel(blendAlpha_); safeRel(blendAdditive_);
        safeRel(sampPoint_); safeRel(sampLinear_); safeRel(sampWrap_); safeRel(sampAniso_);

        safeRel(texStoneNorm_); safeRel(texStoneRMA_);
        safeRel(texMetalNorm_); safeRel(texMetalRMA_);
        safeRel(texBasaltNorm_); safeRel(texBasaltRMA_);
        safeRel(texWaterNorm_); safeRel(texSSAONoise_);

        safeRel(cbFrame_); safeRel(cbObject_); safeRel(cbScreen_); safeRel(particleQuadVB_); safeRel(particleInstVB_);
        safeRel(vsShadow_); safeRel(psShadow_);
        safeRel(shadowLayout_); safeRel(prepassLayout_); safeRel(thicknessLayout_);
        safeRel(vsPrepass_); safeRel(psPrepass_);
        safeRel(vsThickness_); safeRel(psThickness_); safeRel(psThicknessBlur_);
        safeRel(psSSAO_); safeRel(psSSAOBlur_);
        safeRel(vsSkybox_); safeRel(psSkybox_);
        safeRel(psIBLDiff_); safeRel(psIBLSpec_);
        safeRel(vsPBR_); safeRel(psPBR_);
        safeRel(vsParticle_); safeRel(psParticle_);
        safeRel(psVolumetric_); safeRel(psComposite_);
        safeRel(psMotionBlur_);
        safeRel(psBloomThresh_); safeRel(psBloomBlur_);
        safeRel(psPost_);
        safeRel(uiVSBlob_); safeRel(uiPSBlob_);
    }

    void OnKeyDown(WPARAM vk) {
        if (vk < 256) {
            input_.keys[vk] = true;
            input_.keyPressed[vk] = true;
        }
    }
    void OnKeyUp(WPARAM vk) {
        if (vk < 256) input_.keys[vk] = false;
    }
    void OnMouseMove(int x, int y) { input_.mouseX = x; input_.mouseY = y; }
    void OnMouseDown(bool right) { if (right) input_.rmbDown = true; else { input_.lmbDown = true; input_.lmbClicked = true; } }
    void OnMouseUp(bool right) { if (right) input_.rmbDown = false; else input_.lmbDown = false; }
    void OnMouseWheel(float delta) { input_.wheelDelta += delta; }

    void RenderFrame(float dt, float elapsed) {
        int drawCalls = 0;
        int triCount = 0;

        ui.Tick(dt);
        ui.SetInput(input_.mouseX, input_.mouseY, input_.lmbDown, input_.lmbClicked, input_.wheelDelta);

        // Process keyboard shortcuts
        HandleShortcuts();

        // Handle camera input (only orbit with LMB if cursor is NOT inside the HUD panel!)
        bool overPanel = ui.IsMouseOverPanel();
        float mdx = static_cast<float>(input_.mouseX - input_.lastMouseX);
        float mdy = static_cast<float>(input_.mouseY - input_.lastMouseY);
        input_.lastMouseX = input_.mouseX;
        input_.lastMouseY = input_.mouseY;

        if (input_.rmbDown || (input_.lmbDown && !overPanel)) {
            cam.Orbit(mdx, mdy);
        }
        if (!overPanel && input_.wheelDelta != 0.0f) {
            cam.Zoom(input_.wheelDelta);
        }
        {
            float fwd = (input_.keys['W'] ? 1.0f : 0.0f) - (input_.keys['S'] ? 1.0f : 0.0f);
            float rgt = (input_.keys['D'] ? 1.0f : 0.0f) - (input_.keys['A'] ? 1.0f : 0.0f);
            float up  = (input_.keys['E'] ? 1.0f : 0.0f) - (input_.keys['Q'] ? 1.0f : 0.0f);
            if (fwd != 0.0f || rgt != 0.0f || up != 0.0f) {
                cam.Fly(fwd, rgt, up, dt, input_.keys[VK_SHIFT]);
            }
        }

        float aspect = static_cast<float>(width_) / std::max(1.0f, static_cast<float>(height_));
        cam.Update(dt, aspect, cfg);
        scene.Update(dt, elapsed, cfg);

        // Auto-detect HDRI / sun changes from UI sliders or presets
        if (cfg.enableHDRI &&
            (cfg.skyPreset != lastSkyPreset_ || cfg.enableHDRI != lastHDRI_ ||
             std::fabs(cfg.sunElevationDeg - lastSunEl_) > 0.05f ||
             std::fabs(cfg.sunAzimuthDeg - lastSunAz_) > 0.05f)) {
            skyDirty_ = true;
        }
        lastSkyPreset_ = cfg.skyPreset;
        lastSunEl_     = cfg.sunElevationDeg;
        lastSunAz_     = cfg.sunAzimuthDeg;
        lastHDRI_      = cfg.enableHDRI;

        // Bind ScreenCB (b3) once for all shaders; SetViewport() updates it per render target!
        ctx_->VSSetConstantBuffers(3, 1, &cbScreen_);
        ctx_->PSSetConstantBuffers(3, 1, &cbScreen_);

        // Compute directional sun light ViewProj with texel snapping (prevents shadow edge shimmer!)
        Vec3 sunDir = cfg.GetSunDirection();
        Vec3 lightCenter = { 0.0f, 1.8f, -1.5f };
        float lightDist = 28.0f;
        Mat4 lView = Mat4::LookAtLH(lightCenter + sunDir * lightDist, lightCenter, { 0.0f, 1.0f, 0.0f });
        float orthoSize = 26.0f;
        // Snap origin to shadow texel grid
        float texelWorld = orthoSize / 2048.0f;
        Vec4 lc = lView.Mul({ lightCenter.x, lightCenter.y, lightCenter.z, 1.0f });
        float snapX = std::floor(lc.x / texelWorld) * texelWorld - lc.x;
        float snapY = std::floor(lc.y / texelWorld) * texelWorld - lc.y;
        lView.m[12] += snapX;
        lView.m[13] += snapY;
        Mat4 lProj = Mat4::OrthoLH(orthoSize, orthoSize, 1.0f, 62.0f);
        Mat4 lightVP = lView * lProj;

        // Flickering HDR brazier lights
        float flick0 = 1.0f + 0.14f * std::sin(elapsed * 11.3f) + 0.08f * std::sin(elapsed * 23.7f);
        float flick1 = 1.0f + 0.14f * std::sin(elapsed * 9.7f + 2.1f) + 0.08f * std::sin(elapsed * 19.3f + 1.1f);
        float brazierInt = (cfg.skyPreset == 2) ? 11.5f : 6.2f;

        // Build Master FrameCB
        FrameCB fcb{};
        fcb.viewProj     = cam.viewProj;
        fcb.prevViewProj = cam.prevViewProj;
        fcb.view         = cam.view;
        fcb.proj         = cam.proj;
        fcb.invViewProj  = Mat4::Inverse(cam.viewProj);
        fcb.invView      = Mat4::Inverse(cam.view);
        fcb.lightVP      = lightVP;

        fcb.camPosTime   = { cam.position.x, cam.position.y, cam.position.z, elapsed };
        fcb.sunDirInt    = { sunDir.x, sunDir.y, sunDir.z, cfg.sunIntensity };

        Vec3 sunCol = { 1.0f, 0.68f, 0.36f };
        Vec3 ambCol = { 1.0f, 0.92f, 0.85f };
        if (cfg.skyPreset == 1)      { sunCol = { 1.0f, 0.96f, 0.88f }; ambCol = { 0.92f, 0.96f, 1.05f }; }
        else if (cfg.skyPreset == 2) { sunCol = { 0.42f, 0.68f, 1.25f }; ambCol = { 0.55f, 0.68f, 1.05f }; }
        else if (cfg.skyPreset == 3) { sunCol = { 1.0f, 0.96f, 0.90f }; ambCol = { 1.0f, 1.0f, 1.0f }; }

        fcb.sunColor     = { sunCol.x, sunCol.y, sunCol.z, static_cast<float>(cfg.skyPreset) };
        fcb.ambientColor = { ambCol.x, ambCol.y, ambCol.z, cfg.enableHDRI ? 1.0f : 0.0f };
        fcb.screenRes    = { static_cast<float>(width_), static_cast<float>(height_),
                             1.0f / static_cast<float>(width_), 1.0f / static_cast<float>(height_) };
        fcb.clipParams   = { 0.0f, 0.002f, cam.zNear, cam.zFar };
        fcb.pointLight0  = { scene.brazierPos0.x, scene.brazierPos0.y + 0.25f, scene.brazierPos0.z, brazierInt * flick0 };
        fcb.pointLight1  = { scene.brazierPos1.x, scene.brazierPos1.y + 0.25f, scene.brazierPos1.z, 1.0f };
        fcb.pointColor0  = { 1.0f, 0.56f, 0.18f, brazierInt * flick1 };
        fcb.pointColor1  = { 1.0f, 0.52f, 0.16f, 15.0f };

        fcb.noiseParams   = { cfg.enableNoise ? 1.0f : 0.0f, cfg.noiseScale, cfg.noiseStrength, cfg.enableNormalMaps ? 1.0f : 0.0f };
        fcb.surfaceParams = { cfg.normalStrength, cfg.enableRoughnessMap ? 1.0f : 0.0f, cfg.roughnessScale, cfg.wetnessBias };
        fcb.shadowParams  = { cfg.enableSoftShadows ? 1.0f : 0.0f, cfg.shadowSoftness, cfg.enableSoftShadows ? cfg.shadowStrength : 0.0f, cfg.enableAO ? 1.0f : 0.0f };
        fcb.aoParams      = { cfg.aoIntensity, cfg.aoRadius, cfg.enablePlanarRefl ? 1.0f : 0.0f, cfg.reflStrength };
        fcb.waterParams   = { cfg.waterRipple, cfg.enableSSS ? 1.0f : 0.0f, cfg.sssIntensity, cfg.sssDistortion };
        fcb.sssParams     = { cfg.sssPower, cfg.sssRadius, cfg.enableVolumetric ? 1.0f : 0.0f, cfg.volDensity };
        fcb.volParams     = { cfg.volAnisotropy, cfg.volStrength, cfg.enableParticles ? 1.0f : 0.0f, cfg.particleGlow };
        fcb.postParams    = { cfg.enableMotionBlur ? 1.0f : 0.0f, cfg.motionBlurStrength, cfg.enableColorCorr ? 1.0f : 0.0f, static_cast<float>(cfg.toneMapMode) };
        fcb.gradeParams0  = { cfg.exposure, cfg.contrast, cfg.saturation, cfg.temperature };
        fcb.gradeParams1  = { cfg.tint, cfg.bloomStrength, cfg.vignette, static_cast<float>(cfg.gradingPreset) };

        // Lift / Gamma / Gain subtle preset offsets
        Vec3 lift = { 1.0f, 1.0f, 1.0f }, gamma = { 1.0f, 1.0f, 1.0f }, gain = { 1.0f, 1.0f, 1.0f };
        if (cfg.gradingPreset == 1) { lift = { 0.96f, 1.00f, 1.04f }; gain = { 1.04f, 1.01f, 0.96f }; }
        else if (cfg.gradingPreset == 2) { lift = { 1.02f, 0.99f, 0.94f }; gain = { 1.06f, 1.00f, 0.92f }; }
        else if (cfg.gradingPreset == 3) { lift = { 0.94f, 0.98f, 1.06f }; gain = { 0.98f, 1.00f, 1.05f }; }
        fcb.lift  = { lift.x, lift.y, lift.z, cfg.bloomThreshold };
        fcb.gamma = { gamma.x, gamma.y, gamma.z, dt };
        fcb.gain  = { gain.x, gain.y, gain.z, cfg.wireframe ? 1.0f : 0.0f };

        // Pass 0: Bake GPU HDRI IBL Cubemaps whenever sky/sun changes
        if (cfg.enableHDRI && skyDirty_) {
            BakeIBLCubemaps(fcb);
            skyDirty_ = false;
        }

        // ================================================================
        // PASS 1: Directional Shadow Map (2048x2048 D32_FLOAT) [#6]
        // ================================================================
        {
            ID3D11ShaderResourceView* nullSRV = nullptr;
            ctx_->PSSetShaderResources(0, 1, &nullSRV);
            ctx_->OMSetRenderTargets(0, nullptr, shadowRT_.dsv);
            ctx_->ClearDepthStencilView(shadowRT_.dsv, D3D11_CLEAR_DEPTH, 1.0f, 0);
            SetViewport(shadowRT_.w, shadowRT_.h);
            ctx_->RSSetState(rsCullBack_);
            ctx_->OMSetDepthStencilState(dsDefault_, 0);
            ctx_->OMSetBlendState(blendOpaque_, nullptr, 0xFFFFFFFF);
            ctx_->IASetInputLayout(shadowLayout_);
            ctx_->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
            ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->VSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->VSSetShader(vsShadow_, nullptr, 0);
            ctx_->PSSetShader(psShadow_, nullptr, 0);

            for (const auto& obj : scene.objects) {
                if (!obj.mat.castShadow) continue;
                UpdateObjectCB(obj, obj.world, obj.prevWorld);
                BindMesh(obj.meshIdx);
                ctx_->DrawIndexed(meshesGPU_[obj.meshIdx].indexCount, 0, 0);
                drawCalls++;
            }
        }

        // ================================================================
        // PASS 2: Depth + View-Space Normal Pre-Pass
        // ================================================================
        {
            float zero4[4] = { 0.0f, 0.0f, 1.0f, 0.0f };
            ctx_->OMSetRenderTargets(1, &viewNormRT_.rtv, mainDepth_.dsv);
            ctx_->ClearRenderTargetView(viewNormRT_.rtv, zero4);
            ctx_->ClearDepthStencilView(mainDepth_.dsv, D3D11_CLEAR_DEPTH, 1.0f, 0);
            SetViewport(width_, height_);
            ctx_->RSSetState(rsCullBack_);
            ctx_->OMSetDepthStencilState(dsDefault_, 0);
            ctx_->IASetInputLayout(prepassLayout_);
            ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->VSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->VSSetShader(vsPrepass_, nullptr, 0);
            ctx_->PSSetShader(psPrepass_, nullptr, 0);

            for (const auto& obj : scene.objects) {
                UpdateObjectCB(obj, obj.world, obj.prevWorld);
                BindMesh(obj.meshIdx);
                ctx_->DrawIndexed(meshesGPU_[obj.meshIdx].indexCount, 0, 0);
            }
        }

        // ================================================================
        // PASS 3: Subsurface Scattering Thickness Pass + Separable Blur [#8]
        // ================================================================
        {
            float white4[4] = { 0.0f, 0.0f, 0.0f, 1.0f };
            // 3a: Back-face thickness pass reading mainDepth_.srv (read-only!)
            ctx_->OMSetRenderTargets(1, &thicknessRT0_.rtv, nullptr);
            ctx_->ClearRenderTargetView(thicknessRT0_.rtv, white4);
            SetViewport(thicknessRT0_.w, thicknessRT0_.h);
            ctx_->RSSetState(rsCullFront_); // render back-faces!
            ctx_->OMSetDepthStencilState(dsNone_, 0);
            ctx_->IASetInputLayout(thicknessLayout_);
            ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->VSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->VSSetShader(vsThickness_, nullptr, 0);
            ctx_->PSSetShader(psThickness_, nullptr, 0);
            ctx_->PSSetSamplers(0, 1, &sampPoint_);
            ctx_->PSSetShaderResources(0, 1, &mainDepth_.srv);

            for (const auto& obj : scene.objects) {
                if (obj.mat.matType != 2) continue;
                UpdateObjectCB(obj, obj.world, obj.prevWorld);
                BindMesh(obj.meshIdx);
                ctx_->DrawIndexed(meshesGPU_[obj.meshIdx].indexCount, 0, 0);
            }
            ClearPSResources(0, 1);

            // 3b & 3c: Separable blur into thicknessRT0_
            ctx_->RSSetState(rsCullNone_);
            ctx_->IASetInputLayout(nullptr);
            ctx_->VSSetShader(nullptr, nullptr, 0);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->PSSetShader(psThicknessBlur_, nullptr, 0);
            ctx_->PSSetSamplers(1, 1, &sampLinear_);

            float dirs[2][2] = { { 1.0f, 0.0f }, { 0.0f, 1.0f } };
            for (int pass = 0; pass < 2; ++pass) {
                ObjectCB ocb{};
                ocb.matParams = { dirs[pass][0], dirs[pass][1], 0.0f, 0.0f };
                ctx_->UpdateSubresource(cbObject_, 0, nullptr, &ocb, 0, 0);
                TexRT& src = (pass == 0) ? thicknessRT0_ : thicknessRT1_;
                TexRT& dst = (pass == 0) ? thicknessRT1_ : thicknessRT0_;
                ctx_->OMSetRenderTargets(1, &dst.rtv, nullptr);
                SetViewport(dst.w, dst.h);
                ctx_->PSSetShaderResources(0, 1, &src.srv);
                ctx_->Draw(3, 0);
                ClearPSResources(0, 1);
            }
        }

        // ================================================================
        // PASS 4: Screen-Space Ambient Occlusion (SSAO + Depth-Aware Blur) [#4]
        // ================================================================
        if (cfg.enableAO) {
            // 4a: 16-tap Hemisphere SSAO
            float one4[4] = { 1.0f, 1.0f, 1.0f, 1.0f };
            ctx_->OMSetRenderTargets(1, &ssaoRT0_.rtv, nullptr);
            ctx_->ClearRenderTargetView(ssaoRT0_.rtv, one4);
            SetViewport(ssaoRT0_.w, ssaoRT0_.h);
            ctx_->RSSetState(rsCullNone_);
            ctx_->OMSetDepthStencilState(dsNone_, 0);
            ctx_->IASetInputLayout(nullptr);
            ctx_->VSSetShader(nullptr, nullptr, 0);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetShader(psSSAO_, nullptr, 0);
            ctx_->PSSetSamplers(0, 1, &sampPoint_);
            ctx_->PSSetSamplers(2, 1, &sampWrap_);
            ID3D11ShaderResourceView* ssaoIn[3] = { viewNormRT_.srv, texSSAONoise_, mainDepth_.srv };
            ctx_->PSSetShaderResources(0, 3, ssaoIn);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 3);

            // 4b: Depth-aware 5x5 bilateral blur
            ctx_->OMSetRenderTargets(1, &ssaoRT1_.rtv, nullptr);
            SetViewport(ssaoRT1_.w, ssaoRT1_.h);
            ctx_->PSSetShader(psSSAOBlur_, nullptr, 0);
            ID3D11ShaderResourceView* blurIn[2] = { ssaoRT0_.srv, mainDepth_.srv };
            ctx_->PSSetShaderResources(0, 2, blurIn);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 2);
        }

        // ================================================================
        // PASS 5: Planar Reflection Pass (Mirrored Camera across y=0) [#7]
        // ================================================================
        if (cfg.enablePlanarRefl) {
            // Exact row-vector mirror matrix: Scale(1,-1,1) * View * Proj
            // Every point on y=0 projects to the EXACT same screen UV!
            Mat4 reflScale = Mat4::Scale(1.0f, -1.0f, 1.0f);
            Mat4 reflVP = reflScale * cam.viewProj;
            FrameCB rcb = fcb;
            rcb.viewProj    = reflVP;
            rcb.prevViewProj = reflScale * cam.prevViewProj;
            rcb.invViewProj = Mat4::Inverse(reflVP);
            rcb.camPosTime  = { cam.position.x, -cam.position.y, cam.position.z, elapsed };
            rcb.clipParams  = { 1.0f, 0.002f, cam.zNear, cam.zFar };
            rcb.screenRes   = { static_cast<float>(reflRT_.w), static_cast<float>(reflRT_.h),
                                1.0f / static_cast<float>(reflRT_.w), 1.0f / static_cast<float>(reflRT_.h) };
            ctx_->UpdateSubresource(cbFrame_, 0, nullptr, &rcb, 0, 0);

            float skyClear[4] = { 0.04f, 0.05f, 0.08f, 1.0f };
            ctx_->OMSetRenderTargets(1, &reflRT_.rtv, reflDepth_.dsv);
            ctx_->ClearRenderTargetView(reflRT_.rtv, skyClear);
            ctx_->ClearDepthStencilView(reflDepth_.dsv, D3D11_CLEAR_DEPTH, 1.0f, 0);
            SetViewport(reflRT_.w, reflRT_.h);
            ctx_->OMSetBlendState(blendOpaque_, nullptr, 0xFFFFFFFF);

            // 5a: Reflected HDRI Skybox
            ctx_->RSSetState(rsCullNone_);
            ctx_->OMSetDepthStencilState(dsDefault_, 0);
            ctx_->IASetInputLayout(nullptr);
            ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->VSSetShader(vsSkybox_, nullptr, 0);
            ctx_->PSSetShader(psSkybox_, nullptr, 0);
            ctx_->Draw(3, 0);
            drawCalls++;

            // 5b: Reflected 3D scene geometry (CullFront because mirror matrix has det = -1!)
            ctx_->RSSetState(rsCullFront_);
            ctx_->IASetInputLayout(pbrLayout_);
            ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->VSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->VSSetShader(vsPBR_, nullptr, 0);
            ctx_->PSSetShader(psPBR_, nullptr, 0);
            BindPBRResources(/*bindPlanarRefl=*/false, /*bindSSAO=*/false, /*bindThickness=*/false);

            for (const auto& obj : scene.objects) {
                if (obj.mat.matType == 1) continue; // skip water floor itself
                UpdateObjectCB(obj, obj.world, obj.prevWorld);
                BindMesh(obj.meshIdx);
                ctx_->DrawIndexed(meshesGPU_[obj.meshIdx].indexCount, 0, 0);
                drawCalls++;
                triCount += static_cast<int>(meshesGPU_[obj.meshIdx].indexCount / 3);
            }
            ClearPSResources(0, 13);
        }

        // ================================================================
        // PASS 6: Main HDR PBR Forward+ + Planar Reflection + Velocity MRT
        // ================================================================
        {
            ctx_->UpdateSubresource(cbFrame_, 0, nullptr, &fcb, 0, 0);
            float zero4[4] = { 0.0f, 0.0f, 0.0f, 0.0f };
            ID3D11RenderTargetView* mrts[2] = { hdrRT_.rtv, velRT_.rtv };
            ctx_->OMSetRenderTargets(2, mrts, mainDepth_.dsv);
            ctx_->ClearRenderTargetView(hdrRT_.rtv, zero4);
            ctx_->ClearRenderTargetView(velRT_.rtv, zero4);
            ctx_->ClearDepthStencilView(mainDepth_.dsv, D3D11_CLEAR_DEPTH, 1.0f, 0);
            SetViewport(width_, height_);
            ctx_->OMSetBlendState(blendOpaque_, nullptr, 0xFFFFFFFF);
            ctx_->OMSetDepthStencilState(dsDefault_, 0);

            // 6a: HDRI Skybox
            ctx_->RSSetState(rsCullNone_);
            ctx_->IASetInputLayout(nullptr);
            ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->VSSetShader(vsSkybox_, nullptr, 0);
            ctx_->PSSetShader(psSkybox_, nullptr, 0);
            ctx_->Draw(3, 0);
            drawCalls++;

            // 6b: Main PBR Scene Objects (with all 12 features + MRT Velocity!)
            ctx_->RSSetState(cfg.wireframe ? rsWireframe_ : rsCullBack_);
            ctx_->IASetInputLayout(pbrLayout_);
            ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->VSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->VSSetShader(vsPBR_, nullptr, 0);
            ctx_->PSSetShader(psPBR_, nullptr, 0);
            BindPBRResources(/*bindPlanarRefl=*/cfg.enablePlanarRefl, /*bindSSAO=*/cfg.enableAO, /*bindThickness=*/cfg.enableSSS);

            for (const auto& obj : scene.objects) {
                UpdateObjectCB(obj, obj.world, obj.prevWorld);
                BindMesh(obj.meshIdx);
                ctx_->DrawIndexed(meshesGPU_[obj.meshIdx].indexCount, 0, 0);
                drawCalls++;
                triCount += static_cast<int>(meshesGPU_[obj.meshIdx].indexCount / 3);
            }
            ClearPSResources(0, 13);
        }

        // ================================================================
        // PASS 8: Volumetric Light Raymarching + Composite [#10]
        // ================================================================
        if (cfg.enableVolumetric) {
            ctx_->UpdateSubresource(cbFrame_, 0, nullptr, &fcb, 0, 0);
            float zero4[4] = { 0.0f, 0.0f, 0.0f, 1.0f };
            ctx_->OMSetRenderTargets(1, &volRT_.rtv, nullptr);
            ctx_->ClearRenderTargetView(volRT_.rtv, zero4);
            SetViewport(volRT_.w, volRT_.h);
            ctx_->RSSetState(rsCullNone_);
            ctx_->OMSetDepthStencilState(dsNone_, 0);
            ctx_->OMSetBlendState(blendOpaque_, nullptr, 0xFFFFFFFF);
            ctx_->IASetInputLayout(nullptr);
            ctx_->VSSetShader(nullptr, nullptr, 0);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetShader(psVolumetric_, nullptr, 0);
            ctx_->PSSetSamplers(0, 1, &sampPoint_);
            ctx_->PSSetSamplers(1, 1, &sampLinear_);
            ID3D11ShaderResourceView* volIn[2] = { mainDepth_.srv, shadowRT_.srv };
            ctx_->PSSetShaderResources(0, 2, volIn);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 2);

            // Composite Scene HDR * VolTransmittance + VolScattering -> sceneVolRT_
            ctx_->OMSetRenderTargets(1, &sceneVolRT_.rtv, nullptr);
            SetViewport(width_, height_);
            ctx_->PSSetShader(psComposite_, nullptr, 0);
            ID3D11ShaderResourceView* compIn[2] = { hdrRT_.srv, volRT_.srv };
            ctx_->PSSetShaderResources(0, 2, compIn);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 2);

            // Copy sceneVolRT_ back into hdrRT_ so Pass 7 particles can draw directly onto hdrRT_ with depth test
            ctx_->OMSetRenderTargets(1, &hdrRT_.rtv, nullptr);
            ctx_->PSSetShader(psComposite_, nullptr, 0);
            // Simply blit using BloomBlur? Even cleaner: use hdrRT_ via MotionBlur? Wait — we have psComposite_,
            // let's make sure we don't double-multiply vol! So let's use psBlit_ (or BloomBlur with step=0)!
            // Actually, we can just run Pass 7 particles into hdrRT_ BEFORE Volumetric? Wait: Pass 7 needs mainDepth_!
            // Let's use psBloomBlur_ with uMatParams.xy = (0,0)? No, bloomBlur multiplies stepUV by 1.65!
            // Let's add a tiny 4-line psBlit_ shader! (Declared right below in engine!)
            ctx_->PSSetShader(psBlit_, nullptr, 0);
            ID3D11ShaderResourceView* blitIn = sceneVolRT_.srv;
            ctx_->PSSetShaderResources(0, 1, &blitIn);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 1);
        }

        // ================================================================
        // PASS 7: 3D Soft-Depth Glowing Particles (Instanced Additive) [#9]
        // ================================================================
        if (cfg.enableParticles && cfg.particleDensity > 0.01f) {
            int activeParticles = static_cast<int>(scene.particles.size() * Clamp(cfg.particleDensity, 0.0f, 1.0f));
            std::vector<ParticleInstanceGPU> instData;
            instData.reserve(activeParticles);
            for (int i = 0; i < activeParticles; ++i) {
                const Particle& p = scene.particles[i];
                float lifeNorm = Clamp(p.life / std::max(p.maxLife, 0.01f), 0.0f, 1.0f);
                float fade = std::sin(lifeNorm * PI);
                float twinkle = p.isEmber ? (0.7f + 0.3f * std::sin(elapsed * 18.0f + p.phase))
                                          : (0.55f + 0.45f * std::sin(elapsed * 2.4f + p.phase));
                ParticleInstanceGPU g{};
                g.posX = p.pos.x; g.posY = p.pos.y; g.posZ = p.pos.z; g.size = p.size;
                g.colR = p.color.x; g.colG = p.color.y; g.colB = p.color.z;
                g.alpha = p.alpha * fade * twinkle;
                instData.push_back(g);
            }

            if (!instData.empty()) {
                // Update dynamic instance buffer (grow if needed)
                if (instData.size() > particleInstCap_) {
                    if (particleInstVB_) { particleInstVB_->Release(); particleInstVB_ = nullptr; }
                    particleInstCap_ = std::max<size_t>(instData.size(), 1500);
                    D3D11_BUFFER_DESC bd{};
                    bd.ByteWidth = static_cast<UINT>(particleInstCap_ * sizeof(ParticleInstanceGPU));
                    bd.Usage = D3D11_USAGE_DYNAMIC;
                    bd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
                    bd.CPUAccessFlags = D3D11_CPU_ACCESS_WRITE;
                    dev_->CreateBuffer(&bd, nullptr, &particleInstVB_);
                }
                D3D11_MAPPED_SUBRESOURCE mapped{};
                if (SUCCEEDED(ctx_->Map(particleInstVB_, 0, D3D11_MAP_WRITE_DISCARD, 0, &mapped))) {
                    std::memcpy(mapped.pData, instData.data(), instData.size() * sizeof(ParticleInstanceGPU));
                    ctx_->Unmap(particleInstVB_, 0);
                }

                // Draw onto hdrRT_ while depth-testing against mainDepth_.dsv (ReadOnly) and soft-fading with mainDepth_.srv!
                ctx_->OMSetRenderTargets(1, &hdrRT_.rtv, mainDepth_.dsv);
                SetViewport(width_, height_);
                ctx_->RSSetState(rsCullNone_);
                ctx_->OMSetDepthStencilState(dsReadOnly_, 0);
                ctx_->OMSetBlendState(blendAdditive_, nullptr, 0xFFFFFFFF);

                UINT strides[2] = { sizeof(float) * 2, sizeof(ParticleInstanceGPU) };
                UINT offsets[2] = { 0, 0 };
                ID3D11Buffer* vbs[2] = { particleQuadVB_, particleInstVB_ };
                ctx_->IASetVertexBuffers(0, 2, vbs, strides, offsets);
                ctx_->IASetInputLayout(particleLayout_);
                ctx_->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST);
                ctx_->VSSetConstantBuffers(0, 1, &cbFrame_);
                ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
                ctx_->VSSetShader(vsParticle_, nullptr, 0);
                ctx_->PSSetShader(psParticle_, nullptr, 0);
                ctx_->PSSetSamplers(0, 1, &sampPoint_);
                ctx_->PSSetShaderResources(0, 1, &mainDepth_.srv);
                ctx_->DrawInstanced(6, static_cast<UINT>(instData.size()), 0, 0);
                ClearPSResources(0, 1);
                drawCalls++;
            }
        }

        // ================================================================
        // PASS 10: 15-Tap Depth-Aware Velocity Motion Blur [#11]
        // ================================================================
        {
            ctx_->UpdateSubresource(cbFrame_, 0, nullptr, &fcb, 0, 0);
            ctx_->OMSetRenderTargets(1, &motionRT_.rtv, nullptr);
            SetViewport(width_, height_);
            ctx_->RSSetState(rsCullNone_);
            ctx_->OMSetDepthStencilState(dsNone_, 0);
            ctx_->OMSetBlendState(blendOpaque_, nullptr, 0xFFFFFFFF);
            ctx_->IASetVertexBuffers(0, 0, nullptr, nullptr, nullptr);
            ctx_->IASetInputLayout(nullptr);
            ctx_->VSSetShader(nullptr, nullptr, 0);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetShader(psMotionBlur_, nullptr, 0);
            ctx_->PSSetSamplers(0, 1, &sampPoint_);
            ctx_->PSSetSamplers(1, 1, &sampLinear_);
            ID3D11ShaderResourceView* mbIn[3] = { hdrRT_.srv, velRT_.srv, mainDepth_.srv };
            ctx_->PSSetShaderResources(0, 3, mbIn);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 3);
        }

        // ================================================================
        // PASS 9: HDR Multi-Pass Separable Bloom
        // ================================================================
        if (cfg.enableColorCorr && cfg.bloomStrength > 0.001f) {
            // 9a: Threshold
            ctx_->OMSetRenderTargets(1, &bloomRT0_.rtv, nullptr);
            SetViewport(bloomRT0_.w, bloomRT0_.h);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetShader(psBloomThresh_, nullptr, 0);
            ctx_->PSSetSamplers(1, 1, &sampLinear_);
            ctx_->PSSetShaderResources(0, 1, &motionRT_.srv);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 1);

            // 9b: 2 iterations of separable H/V Gaussian blur
            ctx_->PSSetConstantBuffers(1, 1, &cbObject_);
            ctx_->PSSetShader(psBloomBlur_, nullptr, 0);
            for (int iter = 0; iter < 2; ++iter) {
                float spread = (iter == 0) ? 1.0f : 1.8f;
                // Horizontal
                ObjectCB ocbH{};
                ocbH.matParams = { spread, 0.0f, 0.0f, 0.0f };
                ctx_->UpdateSubresource(cbObject_, 0, nullptr, &ocbH, 0, 0);
                ctx_->OMSetRenderTargets(1, &bloomRT1_.rtv, nullptr);
                SetViewport(bloomRT1_.w, bloomRT1_.h);
                ctx_->PSSetShaderResources(0, 1, &bloomRT0_.srv);
                ctx_->Draw(3, 0);
                ClearPSResources(0, 1);
                // Vertical
                ObjectCB ocbV{};
                ocbV.matParams = { 0.0f, spread, 0.0f, 0.0f };
                ctx_->UpdateSubresource(cbObject_, 0, nullptr, &ocbV, 0, 0);
                ctx_->OMSetRenderTargets(1, &bloomRT0_.rtv, nullptr);
                SetViewport(bloomRT0_.w, bloomRT0_.h);
                ctx_->PSSetShaderResources(0, 1, &bloomRT1_.srv);
                ctx_->Draw(3, 0);
                ClearPSResources(0, 1);
            }
        }

        // ================================================================
        // PASS 11: ACES/AgX Tone Mapping + Color Correction + FXAA -> Backbuffer [#12]
        // ================================================================
        {
            ctx_->UpdateSubresource(cbFrame_, 0, nullptr, &fcb, 0, 0);
            ctx_->OMSetRenderTargets(1, &backRTV_, nullptr);
            SetViewport(width_, height_);
            ctx_->RSSetState(rsCullNone_);
            ctx_->OMSetDepthStencilState(dsNone_, 0);
            ctx_->OMSetBlendState(blendOpaque_, nullptr, 0xFFFFFFFF);
            ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
            ctx_->PSSetShader(psPost_, nullptr, 0);
            ctx_->PSSetSamplers(1, 1, &sampLinear_);
            ID3D11ShaderResourceView* postIn[2] = { motionRT_.srv, bloomRT0_.srv };
            ctx_->PSSetShaderResources(0, 2, postIn);
            ctx_->Draw(3, 0);
            ClearPSResources(0, 2);
        }

        // ================================================================
        // PASS 12: Native Direct3D 11 Interactive Engine HUD & Controls
        // ================================================================
        ui.Render(ctx_, cfg, cam, scene, gpuName, fpsSmooth, frameMsSmooth, drawCalls, triCount,
                  sampLinear_, rsScissor_, blendAlpha_, dsNone_);

        // Save screenshot if requested (F12)
        if (input_.keyPressed[VK_F12]) {
            SaveScreenshotBMP();
        }

        // Clear per-frame one-shot inputs & advance previous-frame matrices for Motion Blur
        std::memset(input_.keyPressed, 0, sizeof(input_.keyPressed));
        input_.lmbClicked = false;
        input_.wheelDelta = 0.0f;
        cam.AdvancePrevMatrix();
    }

private:
    HWND hwnd_ = nullptr;
    int width_ = 1280, height_ = 720;
    InputState input_;
    D3DCompileFn d3dCompile_ = nullptr;

    ID3D11Device* dev_ = nullptr;
    ID3D11DeviceContext* ctx_ = nullptr;
    IDXGISwapChain* swapChain_ = nullptr;
    ID3D11RenderTargetView* backRTV_ = nullptr;

    // Render states
    ID3D11RasterizerState* rsCullBack_ = nullptr;
    ID3D11RasterizerState* rsCullFront_ = nullptr;
    ID3D11RasterizerState* rsCullNone_ = nullptr;
    ID3D11RasterizerState* rsWireframe_ = nullptr;
    ID3D11RasterizerState* rsScissor_ = nullptr;
    ID3D11DepthStencilState* dsDefault_ = nullptr;
    ID3D11DepthStencilState* dsReadOnly_ = nullptr;
    ID3D11DepthStencilState* dsNone_ = nullptr;
    ID3D11BlendState* blendOpaque_ = nullptr;
    ID3D11BlendState* blendAlpha_ = nullptr;
    ID3D11BlendState* blendAdditive_ = nullptr;
    ID3D11SamplerState* sampPoint_ = nullptr;
    ID3D11SamplerState* sampLinear_ = nullptr;
    ID3D11SamplerState* sampWrap_ = nullptr;
    ID3D11SamplerState* sampAniso_ = nullptr;

    // Shaders & Input Layouts
    ID3D11InputLayout* pbrLayout_ = nullptr;
    ID3D11InputLayout* shadowLayout_ = nullptr;
    ID3D11InputLayout* prepassLayout_ = nullptr;
    ID3D11InputLayout* thicknessLayout_ = nullptr;
    ID3D11InputLayout* particleLayout_ = nullptr;
    ID3D11VertexShader* vsShadow_ = nullptr;
    ID3D11PixelShader* psShadow_ = nullptr;
    ID3D11VertexShader* vsPrepass_ = nullptr;
    ID3D11PixelShader* psPrepass_ = nullptr;
    ID3D11VertexShader* vsThickness_ = nullptr;
    ID3D11PixelShader* psThickness_ = nullptr;
    ID3D11PixelShader* psThicknessBlur_ = nullptr;
    ID3D11PixelShader* psSSAO_ = nullptr;
    ID3D11PixelShader* psSSAOBlur_ = nullptr;
    ID3D11VertexShader* vsSkybox_ = nullptr;
    ID3D11PixelShader* psSkybox_ = nullptr;
    ID3D11PixelShader* psIBLDiff_ = nullptr;
    ID3D11PixelShader* psIBLSpec_ = nullptr;
    ID3D11VertexShader* vsPBR_ = nullptr;
    ID3D11PixelShader* psPBR_ = nullptr;
    ID3D11VertexShader* vsParticle_ = nullptr;
    ID3D11PixelShader* psParticle_ = nullptr;
    ID3D11PixelShader* psVolumetric_ = nullptr;
    ID3D11PixelShader* psComposite_ = nullptr;
    ID3D11PixelShader* psBlit_ = nullptr;
    ID3D11PixelShader* psMotionBlur_ = nullptr;
    ID3D11PixelShader* psBloomThresh_ = nullptr;
    ID3D11PixelShader* psBloomBlur_ = nullptr;
    ID3D11PixelShader* psPost_ = nullptr;
    ID3DBlob* uiVSBlob_ = nullptr;
    ID3DBlob* uiPSBlob_ = nullptr;

    // Constant & Geometry Buffers
    ID3D11Buffer* cbFrame_ = nullptr;
    ID3D11Buffer* cbObject_ = nullptr;
    ID3D11Buffer* cbScreen_ = nullptr;
    ID3D11Buffer* particleQuadVB_ = nullptr;
    ID3D11Buffer* particleInstVB_ = nullptr;
    size_t particleInstCap_ = 0;
    std::vector<MeshGPU> meshesGPU_;

    // Procedural PBR Textures
    ID3D11ShaderResourceView* texStoneNorm_ = nullptr;
    ID3D11ShaderResourceView* texStoneRMA_ = nullptr;
    ID3D11ShaderResourceView* texMetalNorm_ = nullptr;
    ID3D11ShaderResourceView* texMetalRMA_ = nullptr;
    ID3D11ShaderResourceView* texBasaltNorm_ = nullptr;
    ID3D11ShaderResourceView* texBasaltRMA_ = nullptr;
    ID3D11ShaderResourceView* texWaterNorm_ = nullptr;
    ID3D11ShaderResourceView* texSSAONoise_ = nullptr;

    // Render Targets
    DepthRT shadowRT_;
    DepthRT mainDepth_;
    DepthRT reflDepth_;
    TexRT viewNormRT_;
    TexRT thicknessRT0_, thicknessRT1_;
    TexRT ssaoRT0_, ssaoRT1_;
    TexRT reflRT_;
    TexRT hdrRT_, velRT_;
    TexRT volRT_, sceneVolRT_;
    TexRT motionRT_;
    TexRT bloomRT0_, bloomRT1_;

    // HDRI IBL Cubemaps
    ID3D11Texture2D* iblDiffTex_ = nullptr;
    ID3D11RenderTargetView* iblDiffRTV_[6] = {};
    ID3D11ShaderResourceView* iblDiffSRV_ = nullptr;
    ID3D11Texture2D* iblSpecTex_ = nullptr;
    ID3D11RenderTargetView* iblSpecRTV_[6][6] = {};
    ID3D11ShaderResourceView* iblSpecSRV_ = nullptr;
    bool skyDirty_ = true;
    int   lastSkyPreset_ = -1;
    float lastSunEl_ = -999.0f;
    float lastSunAz_ = -999.0f;
    bool  lastHDRI_ = false;

    static void ShowError(const std::wstring& msg) {
        MessageBoxW(nullptr, msg.c_str(), L"AetherEngine Error", MB_ICONERROR | MB_OK);
    }

    ID3DBlob* CompileHLSL(const std::string& src, const char* entry, const char* target) {
        ID3DBlob* code = nullptr;
        ID3DBlob* err = nullptr;
        UINT flags = D3DCOMPILE_OPTIMIZATION_LEVEL3;
        HRESULT hr = d3dCompile_(src.data(), src.size(), nullptr, nullptr, nullptr,
                                 entry, target, flags, 0, &code, &err);
        if (FAILED(hr)) {
            std::string msg = "HLSL Compile Error (";
            msg += entry; msg += " / "; msg += target; msg += "):\n";
            if (err && err->GetBufferPointer()) {
                msg += static_cast<const char*>(err->GetBufferPointer());
            }
            std::wstring wmsg(msg.begin(), msg.end());
            ShowError(wmsg);
            if (err) err->Release();
            if (code) code->Release();
            return nullptr;
        }
        if (err) err->Release();
        return code;
    }

    bool InitD3D(HWND hwnd) {
        DXGI_SWAP_CHAIN_DESC scd{};
        scd.BufferCount = 1;
        scd.BufferDesc.Width = static_cast<UINT>(width_);
        scd.BufferDesc.Height = static_cast<UINT>(height_);
        scd.BufferDesc.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
        scd.BufferDesc.RefreshRate.Numerator = 60;
        scd.BufferDesc.RefreshRate.Denominator = 1;
        scd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
        scd.OutputWindow = hwnd;
        scd.SampleDesc.Count = 1;
        scd.Windowed = TRUE;
        scd.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;

        D3D_FEATURE_LEVEL flOut{};
        D3D_FEATURE_LEVEL fls[] = { D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_1 };

        UINT flags = 0;
        HRESULT hr = D3D11CreateDeviceAndSwapChain(
            nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, flags,
            fls, 2, D3D11_SDK_VERSION, &scd, &swapChain_, &dev_, &flOut, &ctx_);
        if (FAILED(hr)) {
            // Graceful fallback to WARP software renderer (e.g. VM without 3D acceleration)
            hr = D3D11CreateDeviceAndSwapChain(
                nullptr, D3D_DRIVER_TYPE_WARP, nullptr, flags,
                fls, 2, D3D11_SDK_VERSION, &scd, &swapChain_, &dev_, &flOut, &ctx_);
        }
        if (FAILED(hr)) {
            ShowError(L"Не удалось инициализировать Direct3D 11 (Hardware / WARP).");
            return false;
        }

        // Query GPU adapter name for HUD
        IDXGIDevice* dxgiDev = nullptr;
        if (SUCCEEDED(dev_->QueryInterface(__uuidof(IDXGIDevice), reinterpret_cast<void**>(&dxgiDev))) && dxgiDev) {
            IDXGIAdapter* adapter = nullptr;
            if (SUCCEEDED(dxgiDev->GetAdapter(&adapter)) && adapter) {
                DXGI_ADAPTER_DESC ad{};
                if (SUCCEEDED(adapter->GetDesc(&ad))) {
                    char buf[128] = {};
                    WideCharToMultiByte(CP_UTF8, 0, ad.Description, -1, buf, sizeof(buf) - 1, nullptr, nullptr);
                    gpuName = buf[0] ? buf : "Direct3D 11 GPU";
                }
                adapter->Release();
            }
            dxgiDev->Release();
        }
        return true;
    }

    void InitRenderStates() {
        auto makeRS = [&](D3D11_FILL_MODE fill, D3D11_CULL_MODE cull, bool scissor, ID3D11RasterizerState** out) {
            D3D11_RASTERIZER_DESC d{};
            d.FillMode = fill;
            d.CullMode = cull;
            d.FrontCounterClockwise = FALSE;
            d.DepthClipEnable = TRUE;
            d.ScissorEnable = scissor ? TRUE : FALSE;
            dev_->CreateRasterizerState(&d, out);
        };
        makeRS(D3D11_FILL_SOLID,     D3D11_CULL_BACK,  false, &rsCullBack_);
        makeRS(D3D11_FILL_SOLID,     D3D11_CULL_FRONT, false, &rsCullFront_);
        makeRS(D3D11_FILL_SOLID,     D3D11_CULL_NONE,  false, &rsCullNone_);
        makeRS(D3D11_FILL_WIREFRAME, D3D11_CULL_NONE,  false, &rsWireframe_);
        makeRS(D3D11_FILL_SOLID,     D3D11_CULL_NONE,  true,  &rsScissor_);

        auto makeDS = [&](bool enable, D3D11_DEPTH_WRITE_MASK mask, ID3D11DepthStencilState** out) {
            D3D11_DEPTH_STENCIL_DESC d{};
            d.DepthEnable = enable ? TRUE : FALSE;
            d.DepthWriteMask = mask;
            d.DepthFunc = D3D11_COMPARISON_LESS_EQUAL;
            dev_->CreateDepthStencilState(&d, out);
        };
        makeDS(true,  D3D11_DEPTH_WRITE_MASK_ALL,  &dsDefault_);
        makeDS(true,  D3D11_DEPTH_WRITE_MASK_ZERO, &dsReadOnly_);
        makeDS(false, D3D11_DEPTH_WRITE_MASK_ZERO, &dsNone_);

        auto makeBlend = [&](bool enable, D3D11_BLEND src, D3D11_BLEND dst, ID3D11BlendState** out) {
            D3D11_BLEND_DESC d{};
            d.RenderTarget[0].BlendEnable = enable ? TRUE : FALSE;
            d.RenderTarget[0].SrcBlend = src;
            d.RenderTarget[0].DestBlend = dst;
            d.RenderTarget[0].BlendOp = D3D11_BLEND_OP_ADD;
            d.RenderTarget[0].SrcBlendAlpha = D3D11_BLEND_ONE;
            d.RenderTarget[0].DestBlendAlpha = D3D11_BLEND_INV_SRC_ALPHA;
            d.RenderTarget[0].BlendOpAlpha = D3D11_BLEND_OP_ADD;
            d.RenderTarget[0].RenderTargetWriteMask = D3D11_COLOR_WRITE_ENABLE_ALL;
            dev_->CreateBlendState(&d, out);
        };
        makeBlend(false, D3D11_BLEND_ONE,          D3D11_BLEND_ZERO, &blendOpaque_);
        makeBlend(true,  D3D11_BLEND_SRC_ALPHA,    D3D11_BLEND_INV_SRC_ALPHA, &blendAlpha_);
        makeBlend(true,  D3D11_BLEND_ONE,          D3D11_BLEND_ONE, &blendAdditive_); // HDR pre-multiplied additive

        auto makeSamp = [&](D3D11_FILTER f, D3D11_TEXTURE_ADDRESS_MODE addr, float maxAniso, ID3D11SamplerState** out) {
            D3D11_SAMPLER_DESC d{};
            d.Filter = f;
            d.AddressU = addr; d.AddressV = addr; d.AddressW = addr;
            d.MaxAnisotropy = maxAniso;
            d.ComparisonFunc = D3D11_COMPARISON_ALWAYS;
            d.MinLOD = 0.0f; d.MaxLOD = D3D11_FLOAT32_MAX;
            dev_->CreateSamplerState(&d, out);
        };
        makeSamp(D3D11_FILTER_MIN_MAG_MIP_POINT,                 D3D11_TEXTURE_ADDRESS_CLAMP, 1.0f, &sampPoint_);
        makeSamp(D3D11_FILTER_MIN_MAG_MIP_LINEAR,                D3D11_TEXTURE_ADDRESS_CLAMP, 1.0f, &sampLinear_);
        makeSamp(D3D11_FILTER_MIN_MAG_MIP_LINEAR,                D3D11_TEXTURE_ADDRESS_WRAP,  1.0f, &sampWrap_);
        makeSamp(D3D11_FILTER_ANISOTROPIC,                       D3D11_TEXTURE_ADDRESS_WRAP,  8.0f, &sampAniso_);
    }

    bool InitShaders() {
        std::string common = Shaders::CommonHLSL;

        auto buildVS = [&](const std::string& src, const char* entry, ID3D11VertexShader** out, ID3DBlob** blobOut = nullptr) -> bool {
            ID3DBlob* b = CompileHLSL(src, entry, "vs_5_0");
            if (!b) return false;
            HRESULT hr = dev_->CreateVertexShader(b->GetBufferPointer(), b->GetBufferSize(), nullptr, out);
            if (blobOut) *blobOut = b; else b->Release();
            return SUCCEEDED(hr);
        };
        auto buildPS = [&](const std::string& src, const char* entry, ID3D11PixelShader** out, ID3DBlob** blobOut = nullptr) -> bool {
            ID3DBlob* b = CompileHLSL(src, entry, "ps_5_0");
            if (!b) return false;
            HRESULT hr = dev_->CreatePixelShader(b->GetBufferPointer(), b->GetBufferSize(), nullptr, out);
            if (blobOut) *blobOut = b; else b->Release();
            return SUCCEEDED(hr);
        };

        ID3DBlob* shVSBlob = CompileHLSL(common + Shaders::ShadowVS, "main", "vs_5_0");
        if (!shVSBlob) return false;
        HRESULT hrShVS = dev_->CreateVertexShader(shVSBlob->GetBufferPointer(), shVSBlob->GetBufferSize(), nullptr, &vsShadow_);
        ID3DBlob* ppVSBlob = nullptr;
        ID3DBlob* thVSBlob = nullptr;
        if (FAILED(hrShVS) ||
            !buildPS(common + Shaders::ShadowPS, "main", &psShadow_) ||
            !buildVS(common + Shaders::PrepassVS, "main", &vsPrepass_, &ppVSBlob) ||
            !buildPS(common + Shaders::PrepassPS, "main", &psPrepass_) ||
            !buildVS(common + Shaders::ThicknessVS, "main", &vsThickness_, &thVSBlob) ||
            !buildPS(common + Shaders::ThicknessPS, "main", &psThickness_) ||
            !buildPS(common + Shaders::ThicknessBlurPS, "main", &psThicknessBlur_) ||
            !buildPS(common + Shaders::SSAO_PS, "main", &psSSAO_) ||
            !buildPS(common + Shaders::SSAOBlur_PS, "main", &psSSAOBlur_) ||
            !buildVS(common + Shaders::SkyboxVS, "main", &vsSkybox_) ||
            !buildPS(common + Shaders::SkyboxPS, "main", &psSkybox_) ||
            !buildPS(common + Shaders::CubeFaceDirHLSL + Shaders::IBLDiffusePS, "main", &psIBLDiff_) ||
            !buildPS(common + Shaders::CubeFaceDirHLSL + Shaders::IBLSpecularPS, "main", &psIBLSpec_)) {
            shVSBlob->Release();
            if (ppVSBlob) ppVSBlob->Release();
            if (thVSBlob) thVSBlob->Release();
            return false;
        }
        ID3DBlob* pbrVSBlob = nullptr;
        if (!buildVS(common + Shaders::PBR_VS, "main", &vsPBR_, &pbrVSBlob)) return false;
        if (!buildPS(common + Shaders::PBR_PS, "main", &psPBR_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildVS(common + Shaders::ParticleVS, "main", &vsParticle_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildPS(common + Shaders::ParticlePS, "main", &psParticle_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildPS(common + Shaders::VolumetricPS, "main", &psVolumetric_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildPS(common + Shaders::CompositeVolPS, "main", &psComposite_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }

        const char* blitSrc = R"HLSL(
Texture2D texSrc : register(t0);
SamplerState sampLinear : register(s1);
float4 main(float4 pos : SV_Position) : SV_Target {
    return texSrc.SampleLevel(sampLinear, pos.xy * uTargetSize.zw, 0);
}
)HLSL";
        if (!buildPS(common + blitSrc, "main", &psBlit_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }

        if (!buildPS(common + Shaders::MotionBlurPS, "main", &psMotionBlur_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildPS(common + Shaders::BloomThresholdPS, "main", &psBloomThresh_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildPS(common + Shaders::BloomBlurPS, "main", &psBloomBlur_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildPS(common + Shaders::PostProcessPS, "main", &psPost_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }

        if (!buildVS(Shaders::UIVS, "main", nullptr, &uiVSBlob_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }
        if (!buildPS(Shaders::UIPS, "main", nullptr, &uiPSBlob_)) { if (pbrVSBlob) pbrVSBlob->Release(); return false; }

        D3D11_INPUT_ELEMENT_DESC pbrIED[] = {
            { "POSITION", 0, DXGI_FORMAT_R32G32B32_FLOAT,    0, 0,                            D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "NORMAL",   0, DXGI_FORMAT_R32G32B32_FLOAT,    0, D3D11_APPEND_ALIGNED_ELEMENT, D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "TANGENT",  0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, D3D11_APPEND_ALIGNED_ELEMENT, D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT,       0, D3D11_APPEND_ALIGNED_ELEMENT, D3D11_INPUT_PER_VERTEX_DATA, 0 }
        };
        D3D11_INPUT_ELEMENT_DESC posOnlyIED[] = {
            { "POSITION", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0 }
        };
        D3D11_INPUT_ELEMENT_DESC posNormIED[] = {
            { "POSITION", 0, DXGI_FORMAT_R32G32B32_FLOAT, 0, 0,                            D3D11_INPUT_PER_VERTEX_DATA, 0 },
            { "NORMAL",   0, DXGI_FORMAT_R32G32B32_FLOAT, 0, D3D11_APPEND_ALIGNED_ELEMENT, D3D11_INPUT_PER_VERTEX_DATA, 0 }
        };
        HRESULT hrLayout = dev_->CreateInputLayout(pbrIED, 4, pbrVSBlob->GetBufferPointer(), pbrVSBlob->GetBufferSize(), &pbrLayout_);
        HRESULT hrShLay  = dev_->CreateInputLayout(posOnlyIED, 1, shVSBlob->GetBufferPointer(), shVSBlob->GetBufferSize(), &shadowLayout_);
        HRESULT hrPpLay  = dev_->CreateInputLayout(posNormIED, 2, ppVSBlob->GetBufferPointer(), ppVSBlob->GetBufferSize(), &prepassLayout_);
        HRESULT hrThLay  = dev_->CreateInputLayout(posOnlyIED, 1, thVSBlob->GetBufferPointer(), thVSBlob->GetBufferSize(), &thicknessLayout_);
        shVSBlob->Release();
        ppVSBlob->Release();
        thVSBlob->Release();
        pbrVSBlob->Release();
        if (FAILED(hrLayout) || FAILED(hrShLay) || FAILED(hrPpLay) || FAILED(hrThLay)) return false;

        D3D11_INPUT_ELEMENT_DESC partIED[] = {
            { "POSITION", 0, DXGI_FORMAT_R32G32_FLOAT,       0, 0,                            D3D11_INPUT_PER_VERTEX_DATA,   0 },
            { "TEXCOORD", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 1, 0,                            D3D11_INPUT_PER_INSTANCE_DATA, 1 },
            { "TEXCOORD", 1, DXGI_FORMAT_R32G32B32A32_FLOAT, 1, 16,                           D3D11_INPUT_PER_INSTANCE_DATA, 1 }
        };
        ID3DBlob* partVSBlob = CompileHLSL(common + Shaders::ParticleVS, "main", "vs_5_0");
        if (!partVSBlob) return false;
        dev_->CreateInputLayout(partIED, 3, partVSBlob->GetBufferPointer(), partVSBlob->GetBufferSize(), &particleLayout_);
        partVSBlob->Release();

        return true;
    }

    void InitBuffers() {
        auto makeCB = [&](UINT bytes, ID3D11Buffer** out) {
            D3D11_BUFFER_DESC d{};
            d.ByteWidth = bytes;
            d.Usage = D3D11_USAGE_DEFAULT;
            d.BindFlags = D3D11_BIND_CONSTANT_BUFFER;
            dev_->CreateBuffer(&d, nullptr, out);
        };
        makeCB(sizeof(FrameCB), &cbFrame_);
        makeCB(sizeof(ObjectCB), &cbObject_);
        makeCB(16, &cbScreen_);

        // Particle billboard quad (6 vertices)
        const float quad[12] = {
            -1.0f, -1.0f,   1.0f, -1.0f,   1.0f,  1.0f,
            -1.0f, -1.0f,   1.0f,  1.0f,  -1.0f,  1.0f
        };
        D3D11_BUFFER_DESC qd{};
        qd.ByteWidth = sizeof(quad);
        qd.Usage = D3D11_USAGE_IMMUTABLE;
        qd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
        D3D11_SUBRESOURCE_DATA qsd{ quad, 0, 0 };
        dev_->CreateBuffer(&qd, &qsd, &particleQuadVB_);
    }

    void InitProceduralTextures() {
        TexGen::GenerateStoneTileMaps(dev_, ctx_, &texStoneNorm_, &texStoneRMA_);
        TexGen::GenerateMetalMaps(dev_, ctx_, &texMetalNorm_, &texMetalRMA_);
        TexGen::GenerateBasaltMaps(dev_, ctx_, &texBasaltNorm_, &texBasaltRMA_);
        TexGen::GenerateWaterNormalMap(dev_, ctx_, &texWaterNorm_);
        TexGen::GenerateSSAONoiseTexture(dev_, ctx_, &texSSAONoise_);
    }

    void UploadSceneMeshes() {
        meshesGPU_.resize(scene.meshes.size());
        for (size_t i = 0; i < scene.meshes.size(); ++i) {
            const MeshData& md = scene.meshes[i];
            MeshGPU& mg = meshesGPU_[i];
            D3D11_BUFFER_DESC vbd{};
            vbd.ByteWidth = static_cast<UINT>(md.vertices.size() * sizeof(Vertex));
            vbd.Usage = D3D11_USAGE_IMMUTABLE;
            vbd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
            D3D11_SUBRESOURCE_DATA vsd{ md.vertices.data(), 0, 0 };
            dev_->CreateBuffer(&vbd, &vsd, &mg.vb);

            D3D11_BUFFER_DESC ibd{};
            ibd.ByteWidth = static_cast<UINT>(md.indices.size() * sizeof(uint32_t));
            ibd.Usage = D3D11_USAGE_IMMUTABLE;
            ibd.BindFlags = D3D11_BIND_INDEX_BUFFER;
            D3D11_SUBRESOURCE_DATA isd{ md.indices.data(), 0, 0 };
            dev_->CreateBuffer(&ibd, &isd, &mg.ib);
            mg.indexCount = static_cast<UINT>(md.indices.size());
        }
    }

    void CreateTexRT(int w, int h, DXGI_FORMAT fmt, TexRT& rt) {
        rt.Release();
        rt.w = std::max(1, w);
        rt.h = std::max(1, h);
        D3D11_TEXTURE2D_DESC td{};
        td.Width = static_cast<UINT>(rt.w);
        td.Height = static_cast<UINT>(rt.h);
        td.MipLevels = 1;
        td.ArraySize = 1;
        td.Format = fmt;
        td.SampleDesc.Count = 1;
        td.Usage = D3D11_USAGE_DEFAULT;
        td.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
        dev_->CreateTexture2D(&td, nullptr, &rt.tex);
        dev_->CreateRenderTargetView(rt.tex, nullptr, &rt.rtv);
        dev_->CreateShaderResourceView(rt.tex, nullptr, &rt.srv);
    }

    void CreateDepthRT(int w, int h, DepthRT& dt) {
        dt.Release();
        dt.w = std::max(1, w);
        dt.h = std::max(1, h);
        D3D11_TEXTURE2D_DESC td{};
        td.Width = static_cast<UINT>(dt.w);
        td.Height = static_cast<UINT>(dt.h);
        td.MipLevels = 1;
        td.ArraySize = 1;
        td.Format = DXGI_FORMAT_R32_TYPELESS;
        td.SampleDesc.Count = 1;
        td.Usage = D3D11_USAGE_DEFAULT;
        td.BindFlags = D3D11_BIND_DEPTH_STENCIL | D3D11_BIND_SHADER_RESOURCE;
        dev_->CreateTexture2D(&td, nullptr, &dt.tex);

        D3D11_DEPTH_STENCIL_VIEW_DESC dsvd{};
        dsvd.Format = DXGI_FORMAT_D32_FLOAT;
        dsvd.ViewDimension = D3D11_DSV_DIMENSION_TEXTURE2D;
        dev_->CreateDepthStencilView(dt.tex, &dsvd, &dt.dsv);

        D3D11_SHADER_RESOURCE_VIEW_DESC srvd{};
        srvd.Format = DXGI_FORMAT_R32_FLOAT;
        srvd.ViewDimension = D3D11_SRV_DIMENSION_TEXTURE2D;
        srvd.Texture2D.MipLevels = 1;
        dev_->CreateShaderResourceView(dt.tex, &srvd, &dt.srv);
    }

    void CreateShadowTarget() { CreateDepthRT(2048, 2048, shadowRT_); }

    void CreateIBLTargets() {
        // Diffuse Irradiance Cubemap (32x32 x 6, RGBA16F)
        {
            D3D11_TEXTURE2D_DESC td{};
            td.Width = 32; td.Height = 32;
            td.MipLevels = 1; td.ArraySize = 6;
            td.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
            td.SampleDesc.Count = 1;
            td.Usage = D3D11_USAGE_DEFAULT;
            td.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
            td.MiscFlags = D3D11_RESOURCE_MISC_TEXTURECUBE;
            dev_->CreateTexture2D(&td, nullptr, &iblDiffTex_);

            for (UINT f = 0; f < 6; ++f) {
                D3D11_RENDER_TARGET_VIEW_DESC rtvd{};
                rtvd.Format = td.Format;
                rtvd.ViewDimension = D3D11_RTV_DIMENSION_TEXTURE2DARRAY;
                rtvd.Texture2DArray.FirstArraySlice = f;
                rtvd.Texture2DArray.ArraySize = 1;
                rtvd.Texture2DArray.MipSlice = 0;
                dev_->CreateRenderTargetView(iblDiffTex_, &rtvd, &iblDiffRTV_[f]);
            }
            D3D11_SHADER_RESOURCE_VIEW_DESC srvd{};
            srvd.Format = td.Format;
            srvd.ViewDimension = D3D11_SRV_DIMENSION_TEXTURECUBE;
            srvd.TextureCube.MipLevels = 1;
            dev_->CreateShaderResourceView(iblDiffTex_, &srvd, &iblDiffSRV_);
        }
        // Specular Prefiltered Cubemap (128x128 x 6 x 6 mips, RGBA16F)
        {
            D3D11_TEXTURE2D_DESC td{};
            td.Width = 128; td.Height = 128;
            td.MipLevels = 6; td.ArraySize = 6;
            td.Format = DXGI_FORMAT_R16G16B16A16_FLOAT;
            td.SampleDesc.Count = 1;
            td.Usage = D3D11_USAGE_DEFAULT;
            td.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE;
            td.MiscFlags = D3D11_RESOURCE_MISC_TEXTURECUBE | D3D11_RESOURCE_MISC_GENERATE_MIPS;
            dev_->CreateTexture2D(&td, nullptr, &iblSpecTex_);

            for (UINT f = 0; f < 6; ++f) {
                for (UINT m = 0; m < 6; ++m) {
                    D3D11_RENDER_TARGET_VIEW_DESC rtvd{};
                    rtvd.Format = td.Format;
                    rtvd.ViewDimension = D3D11_RTV_DIMENSION_TEXTURE2DARRAY;
                    rtvd.Texture2DArray.FirstArraySlice = f;
                    rtvd.Texture2DArray.ArraySize = 1;
                    rtvd.Texture2DArray.MipSlice = m;
                    dev_->CreateRenderTargetView(iblSpecTex_, &rtvd, &iblSpecRTV_[f][m]);
                }
            }
            D3D11_SHADER_RESOURCE_VIEW_DESC srvd{};
            srvd.Format = td.Format;
            srvd.ViewDimension = D3D11_SRV_DIMENSION_TEXTURECUBE;
            srvd.TextureCube.MipLevels = 6;
            dev_->CreateShaderResourceView(iblSpecTex_, &srvd, &iblSpecSRV_);
        }
    }

    void CreateWindowTargets(int w, int h) {
        if (backRTV_) { backRTV_->Release(); backRTV_ = nullptr; }
        if (swapChain_) {
            ctx_->OMSetRenderTargets(0, nullptr, nullptr);
            swapChain_->ResizeBuffers(1, static_cast<UINT>(w), static_cast<UINT>(h), DXGI_FORMAT_R8G8B8A8_UNORM, 0);
            ID3D11Texture2D* bb = nullptr;
            swapChain_->GetBuffer(0, __uuidof(ID3D11Texture2D), reinterpret_cast<void**>(&bb));
            if (bb) {
                dev_->CreateRenderTargetView(bb, nullptr, &backRTV_);
                bb->Release();
            }
        }
        int hw = std::max(1, w / 2);
        int hh = std::max(1, h / 2);

        CreateDepthRT(w, h, mainDepth_);
        CreateDepthRT(hw, hh, reflDepth_);
        CreateTexRT(w, h, DXGI_FORMAT_R16G16B16A16_FLOAT, viewNormRT_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, thicknessRT0_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, thicknessRT1_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, ssaoRT0_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, ssaoRT1_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, reflRT_);
        CreateTexRT(w, h, DXGI_FORMAT_R16G16B16A16_FLOAT, hdrRT_);
        CreateTexRT(w, h, DXGI_FORMAT_R16G16_FLOAT, velRT_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, volRT_);
        CreateTexRT(w, h, DXGI_FORMAT_R16G16B16A16_FLOAT, sceneVolRT_);
        CreateTexRT(w, h, DXGI_FORMAT_R16G16B16A16_FLOAT, motionRT_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, bloomRT0_);
        CreateTexRT(hw, hh, DXGI_FORMAT_R16G16B16A16_FLOAT, bloomRT1_);
    }

    void BakeIBLCubemaps(const FrameCB& baseCB) {
        ID3D11ShaderResourceView* nullSRV = nullptr;
        ctx_->PSSetShaderResources(0, 1, &nullSRV);
        ctx_->RSSetState(rsCullNone_);
        ctx_->OMSetDepthStencilState(dsNone_, 0);
        ctx_->OMSetBlendState(blendOpaque_, nullptr, 0xFFFFFFFF);
        ctx_->IASetInputLayout(nullptr);
        ctx_->VSSetShader(nullptr, nullptr, 0);
        ctx_->PSSetConstantBuffers(0, 1, &cbFrame_);
        ctx_->PSSetConstantBuffers(1, 1, &cbObject_);

        // 1. Diffuse Irradiance (32x32 x 6)
        ctx_->PSSetShader(psIBLDiff_, nullptr, 0);
        for (int f = 0; f < 6; ++f) {
            FrameCB fcb = baseCB;
            fcb.screenRes = { 32.0f, 32.0f, 1.0f / 32.0f, 1.0f / 32.0f };
            ObjectCB ocb{};
            ocb.matParams = { static_cast<float>(f), 0.0f, 0.0f, 0.0f };
            ctx_->UpdateSubresource(cbFrame_, 0, nullptr, &fcb, 0, 0);
            ctx_->UpdateSubresource(cbObject_, 0, nullptr, &ocb, 0, 0);
            ctx_->OMSetRenderTargets(1, &iblDiffRTV_[f], nullptr);
            SetViewport(32, 32);
            ctx_->Draw(3, 0);
        }

        // 2. Specular Prefiltered Mips 0..4 (128..8 x 6)
        ctx_->PSSetShader(psIBLSpec_, nullptr, 0);
        for (int m = 0; m < 5; ++m) {
            int sz = 128 >> m;
            for (int f = 0; f < 6; ++f) {
                FrameCB fcb = baseCB;
                fcb.screenRes = { static_cast<float>(sz), static_cast<float>(sz), 1.0f / sz, 1.0f / sz };
                ObjectCB ocb{};
                ocb.matParams = { static_cast<float>(f), static_cast<float>(m), 0.0f, 0.0f };
                ctx_->UpdateSubresource(cbFrame_, 0, nullptr, &fcb, 0, 0);
                ctx_->UpdateSubresource(cbObject_, 0, nullptr, &ocb, 0, 0);
                ctx_->OMSetRenderTargets(1, &iblSpecRTV_[f][m], nullptr);
                SetViewport(sz, sz);
                ctx_->Draw(3, 0);
            }
        }
        ctx_->OMSetRenderTargets(0, nullptr, nullptr);
        ctx_->GenerateMips(iblSpecSRV_);
    }

    void SetViewport(int w, int h) {
        int sw = std::max(1, w), sh = std::max(1, h);
        D3D11_VIEWPORT vp{ 0.0f, 0.0f, static_cast<float>(sw), static_cast<float>(sh), 0.0f, 1.0f };
        ctx_->RSSetViewports(1, &vp);
        float sz[4] = { static_cast<float>(sw), static_cast<float>(sh), 1.0f / static_cast<float>(sw), 1.0f / static_cast<float>(sh) };
        ctx_->UpdateSubresource(cbScreen_, 0, nullptr, sz, 0, 0);
    }

    void ClearPSResources(UINT startSlot, UINT count) {
        ID3D11ShaderResourceView* nulls[16] = {};
        count = std::min<UINT>(count, 16);
        ctx_->PSSetShaderResources(startSlot, count, nulls);
    }

    void BindMesh(int meshIdx) {
        UINT stride = sizeof(Vertex), offset = 0;
        ctx_->IASetVertexBuffers(0, 1, &meshesGPU_[meshIdx].vb, &stride, &offset);
        ctx_->IASetIndexBuffer(meshesGPU_[meshIdx].ib, DXGI_FORMAT_R32_UINT, 0);
    }

    void UpdateObjectCB(const SceneObject& obj, const Mat4& world, const Mat4& prevWorld) {
        ObjectCB ocb{};
        ocb.world = world;
        ocb.prevWorld = prevWorld;
        ocb.normalMat = Mat4::NormalMatrix(world);
        ocb.baseColorMet = { obj.mat.baseColor.x, obj.mat.baseColor.y, obj.mat.baseColor.z, obj.mat.metallic };
        ocb.matParams    = { obj.mat.baseRoughness, static_cast<float>(obj.mat.matType),
                             static_cast<float>(obj.mat.texSet), obj.mat.uvScale };
        ocb.sssColor     = { obj.mat.sssColor.x, obj.mat.sssColor.y, obj.mat.sssColor.z, obj.mat.emissive };
        ocb.extraParams  = { obj.mat.noiseMix, obj.mat.noiseShift, obj.mat.castShadow ? 1.0f : 0.0f, 0.0f };
        ctx_->UpdateSubresource(cbObject_, 0, nullptr, &ocb, 0, 0);
    }

    void BindPBRResources(bool bindPlanarRefl, bool bindSSAO, bool bindThickness) {
        ID3D11ShaderResourceView* texs[13] = {
            texStoneNorm_,
            texStoneRMA_,
            texMetalNorm_,
            texMetalRMA_,
            texBasaltNorm_,
            texBasaltRMA_,
            texWaterNorm_,
            bindSSAO ? ssaoRT1_.srv : texSSAONoise_,
            iblDiffSRV_,
            iblSpecSRV_,
            shadowRT_.srv,
            bindPlanarRefl ? reflRT_.srv : texWaterNorm_,
            bindThickness ? thicknessRT0_.srv : texSSAONoise_
        };
        ctx_->PSSetShaderResources(0, 13, texs);
        ID3D11SamplerState* samps[4] = { sampPoint_, sampLinear_, sampWrap_, sampAniso_ };
        ctx_->PSSetSamplers(0, 4, samps);
    }

    void HandleShortcuts() {
        if (input_.keyPressed[VK_ESCAPE]) quitRequested = true;
        if (input_.keyPressed[VK_F1]) { cam.SetPreset(0); ui.ShowToast(L"Камера F1: Общий вид"); }
        if (input_.keyPressed[VK_F2]) { cam.SetPreset(1); ui.ShowToast(L"Камера F2: SSS и PBR-материалы"); }
        if (input_.keyPressed[VK_F3]) { cam.SetPreset(2); ui.ShowToast(L"Камера F3: Планарное отражение и тени"); }
        if (input_.keyPressed[VK_F4]) { cam.SetPreset(3); ui.ShowToast(L"Камера F4: Объёмный свет и частицы"); }
        if (input_.keyPressed['O'])   { cfg.autoOrbit = !cfg.autoOrbit; ui.ShowToast(cfg.autoOrbit ? L"Авто-орбита ВКЛ" : L"Авто-орбита ВЫКЛ"); }
        if (input_.keyPressed['G'])   { cfg.wireframe = !cfg.wireframe; ui.ShowToast(cfg.wireframe ? L"Каркас (Wireframe): ВКЛ" : L"Каркас (Wireframe): ВЫКЛ"); }
        if (input_.keyPressed[VK_SPACE]) { cfg.paused = !cfg.paused; ui.ShowToast(cfg.paused ? L"Анимация на паузе" : L"Анимация запущена"); }
        if (input_.keyPressed['H'] || input_.keyPressed[VK_TAB]) cfg.showHUD = !cfg.showHUD;
        if (input_.keyPressed['R'])   { cfg.ResetDefaults(); skyDirty_ = true; ui.ShowToast(L"Настройки сброшены"); }

        // Toggle individual features 1..12 with keys 1..9, 0, -, =
        auto toggle = [&](bool& flag, const wchar_t* name) {
            flag = !flag;
            ui.ShowToast(std::wstring(name) + (flag ? L": ВКЛ" : L": ВЫКЛ"));
        };
        if (input_.keyPressed['1']) toggle(cfg.enableNoise,        L"1. Процедурный шум");
        if (input_.keyPressed['2']) toggle(cfg.enableNormalMaps,   L"2. Карты нормалей");
        if (input_.keyPressed['3']) toggle(cfg.enableRoughnessMap, L"3. Карта шероховатости");
        if (input_.keyPressed['4']) toggle(cfg.enableAO,           L"4. Фоновое затенение (SSAO)");
        if (input_.keyPressed['5']) { skyDirty_ = true; toggle(cfg.enableHDRI, L"5. Небо HDRI"); }
        if (input_.keyPressed['6']) toggle(cfg.enableSoftShadows,  L"6. Мягкие тени");
        if (input_.keyPressed['7']) toggle(cfg.enablePlanarRefl,   L"7. Планарное отражение");
        if (input_.keyPressed['8']) toggle(cfg.enableSSS,          L"8. Подповерхностное рассеяние");
        if (input_.keyPressed['9']) toggle(cfg.enableParticles,    L"9. Частицы");
        if (input_.keyPressed['0']) toggle(cfg.enableVolumetric,   L"10. Объёмный свет");
        if (input_.keyPressed[VK_OEM_MINUS])  toggle(cfg.enableMotionBlur, L"11. Размытие в движении");
        if (input_.keyPressed[VK_OEM_PLUS])   toggle(cfg.enableColorCorr,  L"12. Цветокоррекция");
    }

    void SaveScreenshotBMP() {
        ID3D11Texture2D* bb = nullptr;
        if (FAILED(swapChain_->GetBuffer(0, __uuidof(ID3D11Texture2D), reinterpret_cast<void**>(&bb))) || !bb) return;
        D3D11_TEXTURE2D_DESC desc{};
        bb->GetDesc(&desc);
        desc.Usage = D3D11_USAGE_STAGING;
        desc.BindFlags = 0;
        desc.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
        desc.MiscFlags = 0;

        ID3D11Texture2D* staging = nullptr;
        if (SUCCEEDED(dev_->CreateTexture2D(&desc, nullptr, &staging)) && staging) {
            ctx_->CopyResource(staging, bb);
            D3D11_MAPPED_SUBRESOURCE mapped{};
            if (SUCCEEDED(ctx_->Map(staging, 0, D3D11_MAP_READ, 0, &mapped))) {
                static int shotCounter = 1;
                char fname[64];
                std::snprintf(fname, sizeof(fname), "AetherEngine_Shot_%02d.bmp", shotCounter++);

                int w = static_cast<int>(desc.Width);
                int h = static_cast<int>(desc.Height);
                int rowBytes = w * 3;
                int pad = (4 - (rowBytes % 4)) % 4;
                int imgSize = (rowBytes + pad) * h;
                int fileSize = 54 + imgSize;

                std::vector<uint8_t> hdr(54, 0);
                hdr[0] = 'B'; hdr[1] = 'M';
                std::memcpy(&hdr[2], &fileSize, 4);
                int offset = 54; std::memcpy(&hdr[10], &offset, 4);
                int biSize = 40; std::memcpy(&hdr[14], &biSize, 4);
                std::memcpy(&hdr[18], &w, 4);
                std::memcpy(&hdr[22], &h, 4);
                short planes = 1; std::memcpy(&hdr[26], &planes, 2);
                short bpp = 24;   std::memcpy(&hdr[28], &bpp, 2);
                std::memcpy(&hdr[34], &imgSize, 4);

                FILE* fp = nullptr;
#ifdef _MSC_VER
                bool opened = (fopen_s(&fp, fname, "wb") == 0 && fp != nullptr);
#else
                fp = std::fopen(fname, "wb");
                bool opened = (fp != nullptr);
#endif
                if (opened) {
                    std::fwrite(hdr.data(), 1, 54, fp);
                    std::vector<uint8_t> row(rowBytes + pad, 0);
                    const uint8_t* src = static_cast<const uint8_t*>(mapped.pData);
                    for (int y = 0; y < h; ++y) {
                        const uint8_t* srow = src + static_cast<size_t>(y) * mapped.RowPitch;
                        for (int x = 0; x < w; ++x) {
                            row[x * 3 + 0] = srow[x * 4 + 0]; // B
                            row[x * 3 + 1] = srow[x * 4 + 1]; // G
                            row[x * 3 + 2] = srow[x * 4 + 2]; // R
                        }
                        std::fwrite(row.data(), 1, row.size(), fp);
                    }
                    std::fclose(fp);
                    ui.ShowToast(std::wstring(L"Скриншот сохранён: ") + std::wstring(fname, fname + std::strlen(fname)));
                }
                ctx_->Unmap(staging, 0);
            }
            staging->Release();
        }
        bb->Release();
    }

public:
    void Present() {
        if (swapChain_) swapChain_->Present(1, 0);
    }
    void NotifySkyChanged() { skyDirty_ = true; }
    void UpdateMetrics(float dt) {
        if (dt > 0.0001f) {
            fpsSmooth = Lerp(fpsSmooth, 1.0f / dt, 0.12f);
            frameMsSmooth = Lerp(frameMsSmooth, dt * 1000.0f, 0.12f);
        }
    }
};