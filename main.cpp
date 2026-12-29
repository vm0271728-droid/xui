
#ifndef NOMINMAX
#define NOMINMAX
#endif
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <windowsx.h>
#include <chrono>
#include <algorithm>
#include "engine.hpp"

static AetherEngine* g_engine = nullptr;

static LRESULT CALLBACK WndProc(HWND hwnd, UINT msg, WPARAM wParam, LPARAM lParam) {
    switch (msg) {
        case WM_SIZE:
            if (g_engine && wParam != SIZE_MINIMIZED) {
                int w = static_cast<int>(LOWORD(lParam));
                int h = static_cast<int>(HIWORD(lParam));
                if (w > 0 && h > 0) g_engine->Resize(w, h);
            }
            return 0;

        case WM_KEYDOWN:
            if (g_engine && !((lParam >> 30) & 1)) {
                g_engine->OnKeyDown(wParam);
            }
            return 0;

        case WM_KEYUP:
            if (g_engine) g_engine->OnKeyUp(wParam);
            return 0;

        case WM_MOUSEMOVE:
            if (g_engine) {
                g_engine->OnMouseMove(GET_X_LPARAM(lParam), GET_Y_LPARAM(lParam));
            }
            return 0;

        case WM_LBUTTONDOWN:
            SetCapture(hwnd);
            if (g_engine) g_engine->OnMouseDown(false);
            return 0;

        case WM_LBUTTONUP:
            ReleaseCapture();
            if (g_engine) g_engine->OnMouseUp(false);
            return 0;

        case WM_RBUTTONDOWN:
            SetCapture(hwnd);
            if (g_engine) g_engine->OnMouseDown(true);
            return 0;

        case WM_RBUTTONUP:
            ReleaseCapture();
            if (g_engine) g_engine->OnMouseUp(true);
            return 0;

        case WM_MOUSEWHEEL:
            if (g_engine) g_engine->OnMouseWheel(static_cast<float>(GET_WHEEL_DELTA_WPARAM(wParam)));
            return 0;

        case WM_KILLFOCUS:
            if (g_engine) {
                for (int k = 0; k < 256; ++k) g_engine->OnKeyUp(k);
                g_engine->OnMouseUp(false);
                g_engine->OnMouseUp(true);
            }
            return 0;

        case WM_DESTROY:
            PostQuitMessage(0);
            return 0;
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam);
}

int WINAPI WinMain(HINSTANCE hInst, HINSTANCE, LPSTR, int nCmdShow) {
    // Enable crisp per-monitor/system DPI scaling
    SetProcessDPIAware();

    WNDCLASSEXW wc{};
    wc.cbSize        = sizeof(WNDCLASSEXW);
    wc.style         = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc   = WndProc;
    wc.hInstance     = hInst;
    wc.hCursor       = LoadCursorW(nullptr, IDC_ARROW);
    wc.hbrBackground = nullptr;
    wc.lpszClassName = L"AetherEngineD3D11WindowClass";
    if (!RegisterClassExW(&wc)) return 1;

    // Fit comfortably inside monitor work area (1440x860 target, auto-scales on smaller displays)
    RECT work{};
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &work, 0);
    int monW = std::max(800, static_cast<int>(work.right - work.left));
    int monH = std::max(600, static_cast<int>(work.bottom - work.top));
    int winW = std::min(1440, static_cast<int>(monW * 0.90f));
    int winH = std::min(860,  static_cast<int>(monH * 0.90f));

    RECT rc{ 0, 0, winW, winH };
    AdjustWindowRectEx(&rc, WS_OVERLAPPEDWINDOW, FALSE, 0);
    int outerW = rc.right - rc.left;
    int outerH = rc.bottom - rc.top;
    int posX = work.left + (monW - outerW) / 2;
    int posY = work.top  + (monH - outerH) / 2;

    HWND hwnd = CreateWindowExW(
        0, wc.lpszClassName,
        L"AetherEngine v1.0 — C++17 / Direct3D 11 PBR Render Engine (12 Technologies)",
        WS_OVERLAPPEDWINDOW,
        posX, posY, outerW, outerH,
        nullptr, nullptr, hInst, nullptr);
    if (!hwnd) return 1;

    AetherEngine engine;
    g_engine = &engine;

    if (!engine.Init(hwnd, winW, winH)) {
        g_engine = nullptr;
        engine.Shutdown();
        DestroyWindow(hwnd);
        return 1;
    }

    ShowWindow(hwnd, nCmdShow);
    UpdateWindow(hwnd);

    using Clock = std::chrono::steady_clock;
    auto prevTime = Clock::now();
    auto startTime = prevTime;

    MSG msg{};
    while (true) {
        while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) {
            if (msg.message == WM_QUIT) goto done;
            TranslateMessage(&msg);
            DispatchMessageW(&msg);
        }
        if (engine.quitRequested) break;

        auto now = Clock::now();
        float dt = std::chrono::duration<float>(now - prevTime).count();
        float elapsed = std::chrono::duration<float>(now - startTime).count();
        prevTime = now;
        dt = Clamp(dt, 0.0001f, 0.05f);

        engine.UpdateMetrics(dt);
        engine.RenderFrame(dt, elapsed);
        engine.Present();
    }

done:
    g_engine = nullptr;
    engine.Shutdown();
    return 0;
}
