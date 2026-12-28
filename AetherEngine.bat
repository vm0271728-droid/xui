@echo off
setlocal EnableExtensions
chcp 65001 >nul
title AetherEngine v1.0 — C++17 / Direct3D 11 PBR Engine Builder

echo ============================================================================
echo   AETHER ENGINE v1.0 — C++17 / Direct3D 11 Native 3D PBR Render Engine
echo   12 Real-Time Graphics Technologies in a Single Standalone .BAT Builder
echo ============================================================================
echo.

set "ROOT_DIR=%~dp0"
set "BUILD_DIR=%ROOT_DIR%AetherEngine_Build"
set "SRC_DIR=%BUILD_DIR%\src"
set "OBJ_DIR=%BUILD_DIR%\obj"
set "EXE_OUT=%BUILD_DIR%\AetherEngine.exe"
set "TC_DIR=%BUILD_DIR%\toolchain"
set "BAT_SELF=%~f0"

if not exist "%BUILD_DIR%" mkdir "%BUILD_DIR%"
if not exist "%SRC_DIR%"   mkdir "%SRC_DIR%"
if not exist "%OBJ_DIR%"   mkdir "%OBJ_DIR%"

:: ============================================================================
:: STEP 1: Lossless extraction of embedded C++17 & HLSL engine source files
:: ============================================================================
echo [1/4] Extracting C++17 / Direct3D 11 / HLSL source files...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop';$c=[IO.File]::ReadAllText($env:BAT_SELF,[Text.Encoding]::UTF8);$m='::===PAYLOAD_START===';$i=$c.LastIndexOf($m);if($i -lt 0){Write-Error 'Payload marker not found';exit 1};$src=$env:SRC_DIR;$raw=$c.Substring($i+$m.Length);$parts=[regex]::Split($raw,'(?m)^// ===FILE:([^\r\n]+)===[\r\n]+');for($k=1;$k -lt $parts.Length;$k+=2){$rel=$parts[$k].Trim();$body=$parts[$k+1];$full=Join-Path $src ($rel -replace '/','\');$dir=Split-Path -Parent $full;New-Item -ItemType Directory -Force -Path $dir | Out-Null;[IO.File]::WriteAllText($full,$body,(New-Object Text.UTF8Encoding $false));Write-Host ('  + src\' + ($rel -replace '/','\'))}"
if errorlevel 1 (
    echo [ERROR] Failed to extract source files via PowerShell.
    pause
    exit /b 1
)
echo.

:: ============================================================================
:: STEP 2: Auto-detect C++17 compiler (MSVC -> vswhere -> MinGW -> Clang -> Auto-Install)
:: ============================================================================
echo [2/4] Detecting native C++17 compiler toolchain...
set "COMPILER="

:: 2a. Check MSVC cl.exe already in PATH
where cl.exe >nul 2>&1
if not errorlevel 1 (
    set "COMPILER=MSVC"
    goto :compiler_found
)

:: 2b. Search Visual Studio via vswhere.exe
set "VSWHERE=%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe"
if exist "%VSWHERE%" (
    for /f "usebackq tokens=*" %%i in (`"%VSWHERE%" -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath`) do (
        if exist "%%i\VC\Auxiliary\Build\vcvars64.bat" (
            echo   Found Visual Studio: %%i
            call "%%i\VC\Auxiliary\Build\vcvars64.bat" >nul 2>&1
            where cl.exe >nul 2>&1
            if not errorlevel 1 (
                set "COMPILER=MSVC"
                goto :compiler_found
            )
        )
    )
)

:: 2c. Search MinGW-w64 g++.exe in PATH and standard Windows directories
where g++.exe >nul 2>&1
if not errorlevel 1 (
    set "COMPILER=MINGW"
    goto :compiler_found
)
for %%p in (
    "%TC_DIR%\mingw64\bin"
    "C:\msys64\mingw64\bin"
    "C:\msys64\ucrt64\bin"
    "C:\mingw64\bin"
    "C:\w64devkit\bin"
    "C:\TDM-GCC-64\bin"
    "%LOCALAPPDATA%\Programs\WinLibs\mingw64\bin"
) do (
    if exist "%%~p\g++.exe" (
        set "PATH=%%~p;%PATH%"
        set "COMPILER=MINGW"
        goto :compiler_found
    )
)

:: 2d. Search LLVM Clang clang++.exe
where clang++.exe >nul 2>&1
if not errorlevel 1 (
    set "COMPILER=CLANG"
    goto :compiler_found
)
if exist "C:\Program Files\LLVM\bin\clang++.exe" (
    set "PATH=C:\Program Files\LLVM\bin;%PATH%"
    set "COMPILER=CLANG"
    goto :compiler_found
)

:: 2e. Auto-install portable MinGW-w64 GCC if no compiler is present on this PC
echo   [!] No local C++17 compiler (MSVC / MinGW / Clang) was found.
echo       AetherEngine can auto-download portable MinGW-w64 GCC into:
echo       %TC_DIR%
echo.
set "DO_INSTALL=Y"
set /p "DO_INSTALL=  Auto-download portable MinGW-w64 GCC now? [Y/N] (Enter = Yes): "
if /i not "%DO_INSTALL%"=="Y" (
    echo   Cancelled by user. Install Visual Studio Build Tools or MinGW-w64 and re-run this .bat.
    pause
    exit /b 1
)

echo   Downloading portable WinLibs MinGW-w64 GCC (POSIX UCRT)...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop';New-Item -ItemType Directory -Force -Path $env:TC_DIR | Out-Null;$rel=Invoke-RestMethod -Uri 'https://api.github.com/repos/brechtsanders/winlibs_mingw/releases/latest' -Headers @{'User-Agent'='AetherEngine'};$asset=$rel.assets | Where-Object { $_.name -match 'x86_64.*posix.*ucrt.*\.zip$' -and $_.name -notmatch 'llvm' } | Select-Object -First 1;if(-not $asset){$asset=$rel.assets | Where-Object { $_.name -match 'x86_64.*\.zip$' } | Select-Object -First 1};if(-not $asset){Write-Error 'No WinLibs ZIP found';exit 1};$zip=Join-Path $env:TC_DIR $asset.name;Write-Host ('  URL: ' + $asset.browser_download_url);Invoke-WebRequest -Uri $asset.browser_download_url -OutFile $zip -UseBasicParsing;Write-Host '  Extracting toolchain...';Expand-Archive -Path $zip -DestinationPath $env:TC_DIR -Force;Remove-Item $zip -Force"
if errorlevel 1 (
    echo   [ERROR] Auto-download failed. Please install MinGW-w64 or VS Build Tools manually.
    pause
    exit /b 1
)
if exist "%TC_DIR%\mingw64\bin\g++.exe" (
    set "PATH=%TC_DIR%\mingw64\bin;%PATH%"
    set "COMPILER=MINGW"
    goto :compiler_found
)
for /d %%d in ("%TC_DIR%\*") do (
    if exist "%%~d\bin\g++.exe" (
        set "PATH=%%~d\bin;%PATH%"
        set "COMPILER=MINGW"
        goto :compiler_found
    )
)
echo   [ERROR] Extracted toolchain did not contain g++.exe.
pause
exit /b 1

:compiler_found
echo   Selected compiler: %COMPILER%
echo.

:: ============================================================================
:: STEP 3: Compile native Windows x64 AetherEngine.exe
:: ============================================================================
echo [3/4] Compiling AetherEngine.exe (Release x64 / C++17 / Direct3D 11)...
if exist "%EXE_OUT%" del /f /q "%EXE_OUT%"

if "%COMPILER%"=="MSVC" (
    cl.exe /nologo /std:c++17 /O2 /EHsc /utf-8 /W3 /D_CRT_SECURE_NO_WARNINGS /DUNICODE /D_UNICODE /Fo"%OBJ_DIR%\main.obj" "%SRC_DIR%\main.cpp" /Fe"%EXE_OUT%" /link /SUBSYSTEM:WINDOWS d3d11.lib dxgi.lib user32.lib gdi32.lib
) else if "%COMPILER%"=="MINGW" (
    g++.exe -std=c++17 -O2 -Wall -Wextra -finput-charset=UTF-8 -fexec-charset=UTF-8 -DUNICODE -D_UNICODE -mwindows "%SRC_DIR%\main.cpp" -o "%EXE_OUT%" -ld3d11 -ldxgi -luser32 -lgdi32
) else if "%COMPILER%"=="CLANG" (
    clang++.exe -std=c++17 -O2 -Wall -Wextra -finput-charset=UTF-8 -fexec-charset=UTF-8 -DUNICODE -D_UNICODE -mwindows "%SRC_DIR%\main.cpp" -o "%EXE_OUT%" -ld3d11 -ldxgi -luser32 -lgdi32
)

if errorlevel 1 (
    echo.
    echo [ERROR] Build failed! Check compiler messages above.
    pause
    exit /b 1
)

if not exist "%EXE_OUT%" (
    echo [ERROR] Output executable was not produced: %EXE_OUT%
    pause
    exit /b 1
)

:: Clean intermediate obj folder
if exist "%OBJ_DIR%" rmdir /s /q "%OBJ_DIR%" >nul 2>&1

for %%F in ("%EXE_OUT%") do set "EXE_SIZE=%%~zF"
echo.
echo ============================================================================
echo   BUILD SUCCESSFUL!
echo   Executable : %EXE_OUT%
echo   Size       : %EXE_SIZE% bytes
echo ============================================================================
echo.

:: ============================================================================
:: STEP 4: Open output folder in Explorer & offer immediate launch
:: ============================================================================
echo [4/4] Opening build folder in Windows Explorer...
explorer.exe "%BUILD_DIR%"

set "LAUNCH_NOW=Y"
set /p "LAUNCH_NOW=Launch AetherEngine.exe now? [Y/N] (Enter = Yes): "
if /i "%LAUNCH_NOW%"=="Y" (
    start "" "%EXE_OUT%"
)

exit /b 0

::===PAYLOAD_START===
// ===FILE:src/math3d.hpp===
#pragma once
#define NOMINMAX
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
// ===FILE:src/mesh.hpp===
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
// ===FILE:src/textures.hpp===
#pragma once
#define NOMINMAX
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
// ===FILE:src/shaders_hlsl.hpp===
#pragma once

namespace Shaders {

inline const char* CommonHLSL = R"HLSL(
cbuffer FrameCB : register(b0) {
    float4x4 uViewProj;
    float4x4 uPrevViewProj;
    float4x4 uView;
    float4x4 uProj;
    float4x4 uInvViewProj;
    float4x4 uInvView;
    float4x4 uLightVP;

    float4 uCamPosTime;      // xyz=camPos, w=time
    float4 uSunDirInt;       // xyz=sunDir(to sun), w=sunIntensity
    float4 uSunColor;        // rgb=sunColor, a=skyPreset (0..3)
    float4 uAmbientColor;    // rgb=ambientTint, a=hdriEnabled
    float4 uScreenRes;      // x=w, y=h, z=1/w, w=1/h
    float4 uClipParams;      // x=isReflection, y=waterY, z=zNear, w=zFar
    float4 uPointLight0;     // xyz=pos0, w=intensity0
    float4 uPointLight1;     // xyz=pos1, w=warmth
    float4 uPointColor0;     // rgb=col0, w=intensity1
    float4 uPointColor1;     // rgb=col1, w=radius
    float4 uNoiseParams;     // x=enableNoise, y=scale, z=strength, w=enableNormalMap
    float4 uSurfaceParams;   // x=normalStrength, y=enableRoughMap, z=roughScale, w=wetnessBias
    float4 uShadowParams;    // x=enableSoftShadows, y=softness, z=shadowStrength, w=enableAO
    float4 uAOParams;        // x=aoIntensity, y=aoRadius, z=enablePlanarRefl, w=reflStrength
    float4 uWaterParams;     // x=waterRipple, y=enableSSS, z=sssIntensity, w=sssDistortion
    float4 uSSSParams;       // x=sssPower, y=sssRadius, z=enableVolumetric, w=volDensity
    float4 uVolParams;       // x=volAnisotropy, y=volStrength, z=enableParticles, w=particleGlow
    float4 uPostParams;      // x=enableMotionBlur, y=motionBlurStrength, z=enableColorCorr, w=toneMapMode
    float4 uGradeParams0;    // x=exposure, y=contrast, z=saturation, w=temperature
    float4 uGradeParams1;    // x=tint, y=bloomStrength, z=vignette, w=gradingPreset
    float4 uLift;            // rgb=lift, w=bloomThreshold
    float4 uGamma;           // rgb=gamma, w=deltaTime
    float4 uGain;            // rgb=gain, w=wireframeMode
};

cbuffer ObjectCB : register(b1) {
    float4x4 uWorld;
    float4x4 uPrevWorld;
    float4x4 uNormalMat;

    float4 uBaseColorMet;    // rgb=albedo, a=metallic
    float4 uMatParams;       // x=baseRoughness, y=matType, z=texSet, w=uvScale
    float4 uSSSColor;        // rgb=sssColor, a=emissive
    float4 uExtraParams;     // x=noiseMix, y=noiseShift, z=castShadow, w=unused
};

cbuffer ScreenCB : register(b3) {
    float4 uTargetSize;      // x=targetW, y=targetH, z=1/targetW, w=1/targetH
};

static const float PI = 3.14159265359;
static const float TWO_PI = 6.28318530718;

// Cross-GPU precision-safe hashes (Dave Hoskins)
float hash12(float2 p) {
    float3 p3 = frac(float3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return frac((p3.x + p3.y) * p3.z);
}

float2 hash22(float2 p) {
    float3 p3 = frac(float3(p.xy) * float3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return frac((p3.xx + p3.yz) * p3.zy);
}

float hash13(float3 p3) {
    p3 = frac(p3 * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return frac((p3.x + p3.y) * p3.z);
}

float3 hash33(float3 p3) {
    p3 = frac(p3 * frac(p3.xyx + float3(26.31, 17.19, 41.73)));
    p3 += dot(p3, p3.yxz + 19.19);
    return frac((p3.xxy + p3.yxx) * p3.zyx);
}

// Linearize D3D11 hardware depth [0..1] to view-space Z in meters
float LinearizeDepth(float d) {
    float zNear = uClipParams.z;
    float zFar  = uClipParams.w;
    return (zNear * zFar) / max(zFar - d * (zFar - zNear), 0.0001);
}

float InterleavedGradientNoise(float2 px) {
    return frac(52.9829189 * frac(dot(px, float2(0.06711056, 0.00583715))));
}

// --- FEATURE #1: PROCEDURAL NOISE (2D/3D Value Noise, FBM, Worley Cellular) ---
float Noise2D(float2 p) {
    float2 i = floor(p);
    float2 f = frac(p);
    float2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + float2(1.0, 0.0));
    float c = hash12(i + float2(0.0, 1.0));
    float d = hash12(i + float2(1.0, 1.0));
    return lerp(lerp(a, b, u.x), lerp(c, d, u.x), u.y);
}

float FBM2D(float2 p, int octaves) {
    float v = 0.0;
    float a = 0.5;
    float2x2 rot = float2x2(0.8, -0.6, 0.6, 0.8);
    for (int i = 0; i < 5; ++i) {
        if (i >= octaves) break;
        v += a * Noise2D(p);
        p = mul(p, rot) * 2.03 + float2(17.1, 31.7);
        a *= 0.5;
    }
    return v;
}

float Noise3D(float3 p) {
    float3 i = floor(p);
    float3 f = frac(p);
    float3 u = f * f * (3.0 - 2.0 * f);
    float n000 = hash13(i + float3(0,0,0));
    float n100 = hash13(i + float3(1,0,0));
    float n010 = hash13(i + float3(0,1,0));
    float n110 = hash13(i + float3(1,1,0));
    float n001 = hash13(i + float3(0,0,1));
    float n101 = hash13(i + float3(1,0,1));
    float n011 = hash13(i + float3(0,1,1));
    float n111 = hash13(i + float3(1,1,1));
    float nx00 = lerp(n000, n100, u.x);
    float nx10 = lerp(n010, n110, u.x);
    float nx01 = lerp(n001, n101, u.x);
    float nx11 = lerp(n011, n111, u.x);
    float nxy0 = lerp(nx00, nx10, u.y);
    float nxy1 = lerp(nx01, nx11, u.y);
    return lerp(nxy0, nxy1, u.z);
}

float FBM3D(float3 p, int octaves) {
    float v = 0.0;
    float a = 0.5;
    for (int i = 0; i < 4; ++i) {
        if (i >= octaves) break;
        v += a * Noise3D(p);
        p = p * 2.02 + float3(13.7, 29.3, 7.1);
        a *= 0.5;
    }
    return v;
}

float Worley2D(float2 p) {
    float2 n = floor(p);
    float2 f = frac(p);
    float md = 8.0;
    for (int j = -1; j <= 1; ++j) {
        for (int i = -1; i <= 1; ++i) {
            float2 g = float2(float(i), float(j));
            float2 o = hash22(n + g);
            float2 r = g + o - f;
            float d = dot(r, r);
            md = min(md, d);
        }
    }
    return sqrt(md);
}

// --- FEATURE #5: PROCEDURAL HDRI SKY (Rayleigh/Mie + HDR Sun + FBM Clouds + Studio/Night) ---
float3 EvalHDRISky(float3 dir, float3 sunDir, int preset, float time, bool includeSunDisk) {
    float3 d = normalize(dir);
    float sunDot = saturate(dot(d, sunDir));
    float y = saturate(d.y);

    float3 col = float3(0.0);

    if (preset == 0) {
        // Golden Sunset HDR
        float3 zenith  = float3(0.07, 0.16, 0.42);
        float3 horizon = float3(1.35, 0.56, 0.24);
        float3 ground  = float3(0.06, 0.05, 0.07);
        float hMix = pow(1.0 - y, 3.2);
        col = lerp(zenith, horizon, hMix);
        if (d.y < 0.0) col = lerp(horizon * 0.55, ground, saturate(-d.y * 4.0));
        // Mie forward scattering glow around sun
        float mie = pow(sunDot, 8.0) * 0.65 + pow(sunDot, 64.0) * 2.2;
        col += float3(1.5, 0.72, 0.28) * mie * uSunDirInt.w;
        // Animated procedural HDR clouds
        if (d.y > 0.02) {
            float2 cuv = d.xz / (d.y + 0.18) * 1.4 + float2(time * 0.015, time * 0.006);
            float c1 = FBM2D(cuv, 4);
            float c2 = FBM2D(cuv * 2.4 - float2(time * 0.01, 0.0), 3);
            float cloud = smoothstep(0.46, 0.78, c1 * 0.7 + c2 * 0.3) * smoothstep(0.02, 0.22, d.y);
            float silver = pow(sunDot, 6.0) * 1.8 + 0.35;
            float3 cloudCol = lerp(float3(0.22, 0.16, 0.24), float3(2.4, 1.35, 0.65), saturate(silver));
            col = lerp(col, cloudCol, cloud * 0.78);
        }
    } else if (preset == 1) {
        // Clear Alpine Noon HDR
        float3 zenith  = float3(0.10, 0.32, 0.85);
        float3 horizon = float3(0.72, 0.88, 1.15);
        float3 ground  = float3(0.14, 0.13, 0.12);
        col = lerp(zenith, horizon, pow(1.0 - y, 2.5));
        if (d.y < 0.0) col = lerp(horizon * 0.6, ground, saturate(-d.y * 3.5));
        col += float3(1.1, 0.98, 0.82) * pow(sunDot, 16.0) * 1.2;
        if (d.y > 0.03) {
            float2 cuv = d.xz / (d.y + 0.22) * 1.6 + float2(time * 0.02, time * 0.008);
            float c = FBM2D(cuv, 4);
            float cloud = smoothstep(0.54, 0.82, c) * smoothstep(0.03, 0.20, d.y);
            col = lerp(col, float3(1.45, 1.48, 1.55), cloud * 0.72);
        }
    } else if (preset == 2) {
        // Cyber Twilight / Neon Night HDR
        float3 zenith  = float3(0.012, 0.018, 0.065);
        float3 horizon = float3(0.16, 0.08, 0.28);
        float3 ground  = float3(0.015, 0.012, 0.025);
        col = lerp(zenith, horizon, pow(1.0 - y, 3.8));
        if (d.y < 0.0) col = lerp(horizon * 0.4, ground, saturate(-d.y * 4.5));
        // Subtle aurora / cyan-magenta nebula band
        float neb = FBM2D(d.xz * 2.2 + float2(time * 0.01, -time * 0.008), 4);
        float band = exp(-abs(d.y - 0.28) * 5.5) * smoothstep(0.35, 0.78, neb);
        col += lerp(float3(0.08, 0.75, 1.15), float3(0.95, 0.18, 0.85), sin(d.x * 3.0) * 0.5 + 0.5) * band * 0.85;
        // Twinkling starfield
        if (d.y > 0.04) {
            float2 suv = floor(d.xz / (d.y + 0.3) * 140.0);
            float star = step(0.994, hash12(suv));
            float twinkle = 0.65 + 0.35 * sin(time * 3.5 + hash12(suv + 7.1) * 20.0);
            col += float3(0.85, 0.92, 1.3) * star * twinkle * smoothstep(0.04, 0.3, d.y) * 1.8;
        }
        // Moon / neon rim light
        col += float3(0.45, 0.72, 1.45) * pow(sunDot, 24.0) * 1.2;
    } else {
        // Architectural Studio HDRI (softbox overhead + warm/cool rim panels for PBR look-dev)
        col = lerp(float3(0.12, 0.13, 0.16), float3(0.05, 0.055, 0.07), y);
        if (d.y < 0.0) col = float3(0.04, 0.04, 0.045);
        // Overhead softbox strip
        float topBox = smoothstep(0.68, 0.86, d.y) * smoothstep(0.45, 0.12, abs(d.x));
        col += float3(4.5, 4.4, 4.2) * topBox;
        // Warm key softbox right
        float rightBox = smoothstep(0.45, 0.75, d.x) * smoothstep(0.65, 0.25, abs(d.y - 0.25)) * smoothstep(-0.2, 0.4, d.z);
        col += float3(5.2, 3.6, 2.2) * rightBox;
        // Cool fill strip left
        float leftBox = smoothstep(0.45, 0.75, -d.x) * smoothstep(0.55, 0.20, abs(d.y - 0.20)) * smoothstep(-0.3, 0.5, -d.z);
        col += float3(1.4, 2.6, 4.8) * leftBox;
    }

    // HDR Solar / Lunar Disk (high dynamic range values > 20.0 trigger bloom!)
    if (includeSunDisk) {
        float3 diskCol = (preset == 2) ? float3(2.2, 3.0, 4.8) : float3(16.0, 11.5, 6.5);
        float disk = smoothstep(0.9978, 0.9994, sunDot);
        col += diskCol * disk * min(uSunDirInt.w, 3.0);
    }

    return max(col, 0.0);
}

// --- FEATURE #3 & #5: PBR GGX MICROFACET BRDF + LAZAROV IBL APPROX ---
float D_GGX(float NoH, float roughness) {
    float a = roughness * roughness;
    float a2 = a * a;
    float d = (NoH * NoH) * (a2 - 1.0) + 1.0;
    return a2 / max(PI * d * d, 0.00001);
}

float G_SchlickGGX(float NoV, float k) {
    return NoV / max(NoV * (1.0 - k) + k, 0.00001);
}

float G_Smith(float NoV, float NoL, float roughness) {
    float r = roughness + 1.0;
    float k = (r * r) * 0.125;
    return G_SchlickGGX(NoV, k) * G_SchlickGGX(NoL, k);
}

float3 F_Schlick(float cosTheta, float3 F0) {
    return F0 + (1.0 - F0) * pow(saturate(1.0 - cosTheta), 5.0);
}

float3 F_SchlickRoughness(float cosTheta, float3 F0, float roughness) {
    return F0 + (max(float3(1.0 - roughness, 1.0 - roughness, 1.0 - roughness), F0) - F0) *
           pow(saturate(1.0 - cosTheta), 5.0);
}

float2 EnvBRDFApprox(float roughness, float NoV) {
    const float4 c0 = float4(-1.0, -0.0275, -0.572, 0.022);
    const float4 c1 = float4(1.0, 0.0425, 1.04, -0.04);
    float4 r = roughness * c0 + c1;
    float a004 = min(r.x * r.x, exp2(-9.28 * NoV)) * r.x + r.y;
    return float2(-1.04, 1.04) * a004 + r.zw;
}

// --- FEATURE #6: 16-TAP ROTATED VOGEL DISK SOFT SHADOWS ---
float CalcSoftShadow(Texture2D texShadow, SamplerState sampPoint, float3 worldPos, float3 N, float3 L, float2 px) {
    if (uShadowParams.x < 0.5 && uShadowParams.z <= 0.0) return 1.0;
    if (uShadowParams.z <= 0.001) return 1.0;

    float4 lsPos = mul(float4(worldPos, 1.0), uLightVP);
    float3 proj = lsPos.xyz / lsPos.w;
    float2 uv = float2(proj.x * 0.5 + 0.5, 0.5 - proj.y * 0.5);
    if (uv.x < 0.002 || uv.x > 0.998 || uv.y < 0.002 || uv.y > 0.998 || proj.z > 1.0 || proj.z < 0.0) {
        return 1.0;
    }

    float ndotl = saturate(dot(N, L));
    float bias = max(0.0028 * (1.0 - ndotl), 0.0007);
    float lit = 1.0;

    if (uShadowParams.x < 0.5) {
        // Hard shadow fallback (1-tap)
        float d = texShadow.SampleLevel(sampPoint, uv, 0).r;
        lit = (proj.z - bias <= d) ? 1.0 : 0.0;
    } else {
        // 16-tap Interleaved Gradient Rotated Vogel Disk PCF
        float angle = InterleavedGradientNoise(px) * TWO_PI;
        float sa = sin(angle), ca = cos(angle);
        float radius = uShadowParams.y / 2048.0;
        lit = 0.0;
        const float GOLDEN_ANGLE = 2.39996323;
        [unroll]
        for (int i = 0; i < 16; ++i) {
            float r = sqrt((float(i) + 0.5) / 16.0);
            float th = float(i) * GOLDEN_ANGLE;
            float2 o = float2(cos(th), sin(th)) * r;
            float2 ro = float2(o.x * ca - o.y * sa, o.x * sa + o.y * ca);
            float d = texShadow.SampleLevel(sampPoint, uv + ro * radius, 0).r;
            lit += (proj.z - bias <= d) ? 1.0 : 0.0;
        }
        lit /= 16.0;
    }

    float2 edge = smoothstep(0.002, 0.045, uv) * smoothstep(0.002, 0.045, 1.0 - uv);
    float shadowVis = lerp(1.0, lit, edge.x * edge.y);
    return lerp(1.0, shadowVis, uShadowParams.z);
}

// --- FEATURE #8: SUBSURFACE SCATTERING (RGB Wrap Diffuse + Frostbite Back-Lit Translucency) ---
float3 CalcSubsurface(float3 N, float3 V, float3 L, float3 lightCol, float thickness, float shadow, float3 sssColor) {
    float3 scatterWidth = sssColor * uSSSParams.y;
    float3 wrapped = saturate((dot(N, L) + scatterWidth) / ((1.0 + scatterWidth) * (1.0 + scatterWidth)));
    float3 frontSSS = wrapped * sssColor * lightCol * 0.55 * (0.35 + 0.65 * shadow);

    float3 Htrans = normalize(L + N * uWaterParams.w);
    float VdotH = pow(saturate(dot(V, -Htrans)), uSSSParams.x);
    float3 backSSS = (VdotH * 1.45 + 0.14) * thickness * sssColor * lightCol * uWaterParams.z * max(shadow, 0.25);

    float3 ambientSSS = sssColor * thickness * uAmbientColor.rgb * 0.45 * uWaterParams.z;
    return (frontSSS * uWaterParams.z * 0.65) + backSSS + ambientSSS;
}

// Henyey-Greenstein Phase Function for Volumetric Light
float HenyeyGreenstein(float cosTheta, float g) {
    float g2 = g * g;
    return (1.0 - g2) / max(4.0 * PI * pow(max(1.0 + g2 - 2.0 * g * cosTheta, 0.001), 1.5), 0.0001);
}
)HLSL";

// =========================================================================
// PASS 1: Directional Shadow Map
// =========================================================================
inline const char* ShadowVS = R"HLSL(
struct VSIn  { float3 pos : POSITION; float3 n : NORMAL; float4 t : TANGENT; float2 uv : TEXCOORD0; };
struct VSOut { float4 pos : SV_Position; };
VSOut main(VSIn vin) {
    VSOut o;
    o.pos = mul(mul(float4(vin.pos, 1.0), uWorld), uLightVP);
    return o;
}
)HLSL";

inline const char* ShadowPS = R"HLSL(
float4 main() : SV_Target { return 0; }
)HLSL";

// =========================================================================
// PASS 2: Depth + View-Space Normal Pre-Pass (feeds SSAO, Volumetric, Particles, Motion Blur)
// =========================================================================
inline const char* PrepassVS = R"HLSL(
struct VSIn  { float3 pos : POSITION; float3 n : NORMAL; float4 t : TANGENT; float2 uv : TEXCOORD0; };
struct VSOut {
    float4 pos : SV_Position;
    float3 viewNormal : TEXCOORD0;
    float  viewDepth  : TEXCOORD1;
};
VSOut main(VSIn vin) {
    VSOut o;
    float4 wp = mul(float4(vin.pos, 1.0), uWorld);
    float4 vp = mul(wp, uView);
    o.pos = mul(vp, uProj);
    o.viewNormal = normalize(mul(vin.n, (float3x3)uNormalMat));
    o.viewNormal = normalize(mul(o.viewNormal, (float3x3)uView));
    o.viewDepth = vp.z;
    return o;
}
)HLSL";

inline const char* PrepassPS = R"HLSL(
struct PSIn { float4 pos : SV_Position; float3 viewNormal : TEXCOORD0; float viewDepth : TEXCOORD1; };
float4 main(PSIn pin) : SV_Target {
    return float4(normalize(pin.viewNormal), pin.viewDepth);
}
)HLSL";

// =========================================================================
// PASS 3: Subsurface Scattering Thickness Pass + Separable Blur
// =========================================================================
inline const char* ThicknessVS = R"HLSL(
struct VSIn  { float3 pos : POSITION; float3 n : NORMAL; float4 t : TANGENT; float2 uv : TEXCOORD0; };
struct VSOut {
    float4 pos : SV_Position;
    float  viewDepth : TEXCOORD0;
};
VSOut main(VSIn vin) {
    VSOut o;
    float4 wp = mul(float4(vin.pos, 1.0), uWorld);
    o.pos = mul(wp, uViewProj);
    o.viewDepth = mul(wp, uView).z;
    return o;
}
)HLSL";

inline const char* ThicknessPS = R"HLSL(
Texture2D texMainDepth : register(t0);
SamplerState sampPoint : register(s0);
struct PSIn { float4 pos : SV_Position; float viewDepth : TEXCOORD0; };
float4 main(PSIn pin) : SV_Target {
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float frontDepth = LinearizeDepth(texMainDepth.SampleLevel(sampPoint, uv, 0).r);
    float dist = max(0.0, pin.viewDepth - frontDepth);
    float thickness = saturate(exp(-dist * 0.85) + 0.12);
    return float4(thickness, thickness, thickness, 1.0);
}
)HLSL";

inline const char* ThicknessBlurPS = R"HLSL(
Texture2D texSrc : register(t0);
SamplerState sampLinear : register(s1);
struct PSIn { float4 pos : SV_Position; };
float4 main(PSIn pin) : SV_Target {
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float2 texel = uTargetSize.zw * 2.0;
    float sum = 0.0;
    float wsum = 0.0;
    const float w[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
    sum += texSrc.SampleLevel(sampLinear, uv, 0).r * w[0];
    wsum += w[0];
    for (int i = 1; i < 5; ++i) {
        float2 off = uMatParams.xy * texel * float(i);
        sum += texSrc.SampleLevel(sampLinear, uv + off, 0).r * w[i];
        sum += texSrc.SampleLevel(sampLinear, uv - off, 0).r * w[i];
        wsum += 2.0 * w[i];
    }
    float r = sum / wsum;
    return float4(r, r, r, 1.0);
}
)HLSL";

// =========================================================================
// PASS 4: Screen-Space Ambient Occlusion (16-tap Hemisphere SSAO + Depth-Aware Blur)
// =========================================================================
inline const char* SSAO_PS = R"HLSL(
Texture2D texViewNormal      : register(t0);
Texture2D texNoise           : register(t1);
Texture2D texMainDepth       : register(t2);
SamplerState sampPoint        : register(s0);
SamplerState sampWrap         : register(s2);

struct PSIn { float4 pos : SV_Position; };

float4 main(PSIn pin) : SV_Target {
    if (uShadowParams.w < 0.5) return float4(1.0, 1.0, 1.0, 1.0);
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float rawD = texMainDepth.SampleLevel(sampPoint, uv, 0).r;
    if (rawD >= 0.9999) {
        return float4(1.0, 1.0, 1.0, 1.0);
    }
    float linearZ = LinearizeDepth(rawD);
    float3 N = normalize(texViewNormal.SampleLevel(sampPoint, uv, 0).xyz);
    float2 noiseUV = fmod(pin.pos.xy, 4.0) / 4.0;
    float3 randVec = normalize(float3(texNoise.SampleLevel(sampWrap, noiseUV, 0).xy * 2.0 - 1.0, 0.0));
    float3 T = normalize(randVec - N * dot(randVec, N));
    float3 B = cross(N, T);
    float3x3 tbn = float3x3(T, B, N);

    float radius = uAOParams.y;
    float bias = 0.028;
    float occ = 0.0;
    const float GOLDEN = 2.39996323;

    [unroll]
    for (int i = 0; i < 16; ++i) {
        float fi = (float(i) + 0.5) / 16.0;
        float r = sqrt(fi);
        float th = float(i) * GOLDEN;
        // Accelerating scale distribution for crisp contact + corner occlusion
        float scale = lerp(0.12, 1.0, fi * fi);
        float3 k = float3(cos(th) * r, sin(th) * r, sqrt(max(0.0, 1.0 - fi))) * scale;
        float3 samplePos = fragPos + mul(k, tbn) * radius;

        float4 clip = mul(float4(samplePos, 1.0), uProj);
        float2 ndc = clip.xy / max(clip.w, 0.0001);
        float2 suv = float2(ndc.x * 0.5 + 0.5, 0.5 - ndc.y * 0.5);
        if (suv.x < 0.0 || suv.x > 1.0 || suv.y < 0.0 || suv.y > 1.0) continue;

        float sRawD = texMainDepth.SampleLevel(sampPoint, suv, 0).r;
        float sampleZ = (sRawD >= 0.9999) ? uClipParams.w : LinearizeDepth(sRawD);
        float rangeCheck = smoothstep(0.0, 1.0, radius / (abs(linearZ - sampleZ) + 0.0001));
        occ += (sampleZ <= samplePos.z - bias ? 1.0 : 0.0) * rangeCheck;
    }

    float ao = saturate(1.0 - (occ / 16.0) * uAOParams.x);
    return float4(ao, ao, ao, 1.0);
}
)HLSL";

inline const char* SSAOBlur_PS = R"HLSL(
Texture2D texAO        : register(t0);
Texture2D texMainDepth : register(t1);
SamplerState sampPoint : register(s0);
struct PSIn { float4 pos : SV_Position; };

float4 main(PSIn pin) : SV_Target {
    if (uShadowParams.w < 0.5) return float4(1.0, 1.0, 1.0, 1.0);
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float cRawD = texMainDepth.SampleLevel(sampPoint, uv, 0).r;
    if (cRawD >= 0.9999) return float4(1.0, 1.0, 1.0, 1.0);
    float centerZ = LinearizeDepth(cRawD);

    float2 texel = uTargetSize.zw * 1.5;
    float sum = 0.0;
    float wsum = 0.0;
    for (int y = -2; y <= 2; ++y) {
        for (int x = -2; x <= 2; ++x) {
            float2 suv = uv + float2(float(x), float(y)) * texel;
            float sAO = texAO.SampleLevel(sampPoint, suv, 0).r;
            float sRawD = texMainDepth.SampleLevel(sampPoint, suv, 0).r;
            float sZ  = (sRawD >= 0.9999) ? uClipParams.w : LinearizeDepth(sRawD);
            float w = exp(-abs(centerZ - sZ) * 6.0);
            sum += sAO * w;
            wsum += w;
        }
    }
    float ao = (wsum > 0.0001) ? (sum / wsum) : 1.0;
    return float4(ao, ao, ao, 1.0);
}
)HLSL";

// =========================================================================
// PASS 0 & 6: HDRI Skybox + GPU IBL Diffuse Irradiance & Specular Prefilter
// =========================================================================
inline const char* SkyboxVS = R"HLSL(
struct VSOut { float4 pos : SV_Position; float3 rayDir : TEXCOORD0; };
VSOut main(uint vid : SV_VertexID) {
    float2 uv = float2((vid << 1) & 2, vid & 2);
    VSOut o;
    o.pos = float4(uv * float2(2.0, -2.0) + float2(-1.0, 1.0), 0.99999, 1.0);
    float2 ndc = float2(o.pos.x, -o.pos.y);
    float4 worldFar = mul(float4(ndc, 1.0, 1.0), uInvViewProj);
    worldFar.xyz /= worldFar.w;
    o.rayDir = normalize(worldFar.xyz - uCamPosTime.xyz);
    return o;
}
)HLSL";

inline const char* SkyboxPS = R"HLSL(
struct PSIn { float4 pos : SV_Position; float3 rayDir : TEXCOORD0; };
float4 main(PSIn pin) : SV_Target {
    if (uAmbientColor.a < 0.5) {
        float y = saturate(pin.rayDir.y * 0.5 + 0.5);
        return float4(lerp(float3(0.04, 0.045, 0.055), float3(0.10, 0.11, 0.13), y), 1.0);
    }
    int preset = int(uSunColor.a + 0.5);
    float3 col = EvalHDRISky(pin.rayDir, normalize(uSunDirInt.xyz), preset, uCamPosTime.w, true);
    return float4(col, 1.0);
}
)HLSL";

// Helper for Cubemap face UV -> 3D direction (+X,-X,+Y,-Y,+Z,-Z in D3D11)
inline const char* CubeFaceDirHLSL = R"HLSL(
float3 CubeFaceToDir(int face, float2 uv) {
    float u = uv.x * 2.0 - 1.0;
    float v = 1.0 - uv.y * 2.0;
    if (face == 0) return normalize(float3( 1.0,  v, -u)); // +X
    if (face == 1) return normalize(float3(-1.0,  v,  u)); // -X
    if (face == 2) return normalize(float3( u,  1.0, -v)); // +Y
    if (face == 3) return normalize(float3( u, -1.0,  v)); // -Y
    if (face == 4) return normalize(float3( u,  v,  1.0)); // +Z
    return normalize(float3(-u,  v, -1.0));               // -Z
}
)HLSL";

inline const char* IBLDiffusePS = R"HLSL(
struct PSIn { float4 pos : SV_Position; };
float4 main(PSIn pin) : SV_Target {
    int face = int(uMatParams.x + 0.5);
    int preset = int(uSunColor.a + 0.5);
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float3 N = CubeFaceToDir(face, uv);
    float3 up = abs(N.y) < 0.99 ? float3(0, 1, 0) : float3(1, 0, 0);
    float3 T = normalize(cross(up, N));
    float3 B = cross(N, T);

    float3 irradiance = float3(0.0);
    const int SAMPLES = 48;
    const float GOLDEN = 2.39996323;
    for (int i = 0; i < SAMPLES; ++i) {
        float fi = (float(i) + 0.5) / float(SAMPLES);
        float r = sqrt(fi);
        float th = float(i) * GOLDEN;
        float3 local = float3(cos(th) * r, sin(th) * r, sqrt(max(0.0, 1.0 - fi)));
        float3 dir = normalize(T * local.x + B * local.y + N * local.z);
        irradiance += EvalHDRISky(dir, normalize(uSunDirInt.xyz), preset, 0.0, false);
    }
    irradiance /= float(SAMPLES);
    return float4(irradiance, 1.0);
}
)HLSL";

inline const char* IBLSpecularPS = R"HLSL(
struct PSIn { float4 pos : SV_Position; };
float4 main(PSIn pin) : SV_Target {
    int face = int(uMatParams.x + 0.5);
    int mip  = int(uMatParams.y + 0.5);
    int preset = int(uSunColor.a + 0.5);
    float roughness = saturate(float(mip) / 4.0);
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float3 N = CubeFaceToDir(face, uv);
    float3 R = N;
    float3 V = R;
    float3 L = normalize(uSunDirInt.xyz);

    float3 up = abs(N.y) < 0.99 ? float3(0, 1, 0) : float3(1, 0, 0);
    float3 T = normalize(cross(up, N));
    float3 B = cross(N, T);

    float3 prefiltered = float3(0.0);
    float totalW = 0.0;
    const int SAMPLES = (mip == 0) ? 1 : 48;
    const float GOLDEN = 2.39996323;
    for (int i = 0; i < SAMPLES; ++i) {
        float3 H = N;
        if (mip > 0) {
            float fi = (float(i) + 0.5) / float(SAMPLES);
            float r = sqrt(fi);
            float th = float(i) * GOLDEN + roughness * 7.0;
            float phi = th;
            float cosTheta = sqrt((1.0 - fi) / max(1.0 + (roughness * roughness - 1.0) * fi, 0.001));
            float sinTheta = sqrt(max(0.0, 1.0 - cosTheta * cosTheta));
            float3 localH = float3(cos(phi) * sinTheta, sin(phi) * sinTheta, cosTheta);
            H = normalize(T * localH.x + B * localH.y + N * localH.z);
        }
        float3 dir = normalize(2.0 * dot(V, H) * H - V);
        float NoL = saturate(dot(N, dir));
        if (NoL > 0.0) {
            prefiltered += EvalHDRISky(dir, L, preset, 0.0, mip == 0) * NoL;
            totalW += NoL;
        }
    }
    prefiltered = (totalW > 0.0001) ? (prefiltered / totalW) : float3(0.0, 0.0, 0.0);
    return float4(prefiltered, 1.0);
}
)HLSL";

// =========================================================================
// PASS 6: Main HDR PBR + Planar Reflection + Normal/Roughness/Noise/AO/Shadows/SSS + Velocity MRT
// =========================================================================
inline const char* PBR_VS = R"HLSL(
struct VSIn {
    float3 pos : POSITION;
    float3 normal : NORMAL;
    float4 tangent : TANGENT;
    float2 uv : TEXCOORD0;
};
struct VSOut {
    float4 pos       : SV_Position;
    float3 worldPos  : TEXCOORD0;
    float3 worldNorm : TEXCOORD1;
    float3 worldTan  : TEXCOORD2;
    float  tanSign   : TEXCOORD3;
    float2 uv        : TEXCOORD4;
    float4 currClip  : TEXCOORD5;
    float4 prevClip  : TEXCOORD6;
};
VSOut main(VSIn vin) {
    VSOut o;
    float4 wp = mul(float4(vin.pos, 1.0), uWorld);
    float4 prevWP = mul(float4(vin.pos, 1.0), uPrevWorld);
    o.worldPos = wp.xyz;
    o.worldNorm = normalize(mul(vin.normal, (float3x3)uNormalMat));
    o.worldTan  = normalize(mul(vin.tangent.xyz, (float3x3)uWorld));
    o.tanSign   = vin.tangent.w;
    o.uv        = vin.uv * uMatParams.w;
    o.currClip  = mul(wp, uViewProj);
    o.prevClip  = mul(prevWP, uPrevViewProj);
    o.pos       = o.currClip;
    return o;
}
)HLSL";

inline const char* PBR_PS = R"HLSL(
Texture2D texStoneNorm  : register(t0);
Texture2D texStoneRMA   : register(t1);
Texture2D texMetalNorm  : register(t2);
Texture2D texMetalRMA   : register(t3);
Texture2D texBasaltNorm : register(t4);
Texture2D texBasaltRMA  : register(t5);
Texture2D texWaterNorm  : register(t6);
Texture2D texSSAO       : register(t7);
TextureCube texIBLDiff  : register(t8);
TextureCube texIBLSpec  : register(t9);
Texture2D texShadow     : register(t10);
Texture2D texPlanarRefl : register(t11);
Texture2D texThickness  : register(t12);

SamplerState sampPoint   : register(s0);
SamplerState sampLinear  : register(s1);
SamplerState sampWrap    : register(s2);
SamplerState sampAniso   : register(s3);

struct PSIn {
    float4 pos       : SV_Position;
    float3 worldPos  : TEXCOORD0;
    float3 worldNorm : TEXCOORD1;
    float3 worldTan  : TEXCOORD2;
    float  tanSign   : TEXCOORD3;
    float2 uv        : TEXCOORD4;
    float4 currClip  : TEXCOORD5;
    float4 prevClip  : TEXCOORD6;
};

struct PSOut {
    float4 color    : SV_Target0;
    float2 velocity : SV_Target1;
};

PSOut main(PSIn pin) {
    // Planar reflection clip plane: discard geometry below water surface y=0
    if (uClipParams.x > 0.5) {
        clip(pin.worldPos.y - uClipParams.y);
    }

    PSOut o;
    float2 screenUV = pin.pos.xy * uTargetSize.zw;

    float3 N0 = normalize(pin.worldNorm);
    float3 T0 = normalize(pin.worldTan - N0 * dot(pin.worldTan, N0));
    float3 B0 = cross(N0, T0) * pin.tanSign;

    float metallic = saturate(uBaseColorMet.a);
    float roughness = clamp(uMatParams.x, 0.04, 1.0);
    float3 albedo = uBaseColorMet.rgb;
    int matType = int(uMatParams.y + 0.5);
    int texSet  = int(uMatParams.z + 0.5);
    float3 emissive = albedo * uSSSColor.a;

    // --- Sample Tangent-Space Normal Map (#2) & PBR Roughness Map (#3) ---
    float3 tn = float3(0.0, 0.0, 1.0);
    float texRough = roughness;
    float microAO = 1.0;

    if (matType == 1) {
        // Reflective Courtyard Water / Wet Polished Stone Floor
        float2 uv1 = pin.worldPos.xz * 0.22 + float2(uCamPosTime.w * 0.025, uCamPosTime.w * 0.018);
        float2 uv2 = pin.worldPos.xz * 0.34 - float2(uCamPosTime.w * 0.019, -uCamPosTime.w * 0.028);
        float3 wn1 = texWaterNorm.SampleLevel(sampWrap, uv1, 0).xyz * 2.0 - 1.0;
        float3 wn2 = texWaterNorm.SampleLevel(sampWrap, uv2, 0).xyz * 2.0 - 1.0;
        float3 wn = normalize(float3((wn1.xy + wn2.xy) * uWaterParams.x, 1.0));
        tn = wn;

        // Procedural wet stone tile pattern under shallow water
        float2 tileUV = pin.worldPos.xz * 0.28;
        float4 rma = texStoneRMA.SampleLevel(sampAniso, tileUV, 0);
        float puddleNoise = FBM2D(pin.worldPos.xz * 0.16 + 4.2, 3);
        float puddleMask = smoothstep(0.32, 0.65, puddleNoise);
        texRough = lerp(rma.r, 0.045, puddleMask);
        microAO = lerp(rma.g, 1.0, puddleMask * 0.8);
        float3 stoneBase = float3(0.16, 0.17, 0.19) * (0.75 + 0.5 * rma.g);
        albedo = lerp(stoneBase, float3(0.035, 0.055, 0.075), puddleMask * 0.85);
    } else if (texSet == 0) {
        float3 sn = texStoneNorm.SampleLevel(sampAniso, pin.uv, 0).xyz * 2.0 - 1.0;
        float4 rma = texStoneRMA.SampleLevel(sampAniso, pin.uv, 0);
        tn = sn;
        texRough = rma.r;
        microAO = rma.g;
    } else if (texSet == 1) {
        float3 mn = texMetalNorm.SampleLevel(sampAniso, pin.uv, 0).xyz * 2.0 - 1.0;
        float4 rma = texMetalRMA.SampleLevel(sampAniso, pin.uv, 0);
        tn = mn;
        texRough = rma.r;
        microAO = rma.g;
    } else if (texSet == 2) {
        float3 bn = texBasaltNorm.SampleLevel(sampAniso, pin.uv, 0).xyz * 2.0 - 1.0;
        float4 rma = texBasaltRMA.SampleLevel(sampAniso, pin.uv, 0);
        tn = bn;
        texRough = rma.r;
        microAO = rma.g;
    }

    // Apply Feature #2 (Normal Map)
    float3 N = N0;
    if (uNoiseParams.w > 0.5) {
        float ns = (matType == 1) ? 1.0 : uSurfaceParams.x;
        float3 scaledTN = normalize(float3(tn.xy * ns, tn.z));
        float3x3 TBN = float3x3(T0, B0, N0);
        N = normalize(mul(scaledTN, TBN));
    }

    // Apply Feature #3 (Roughness Map)
    if (uSurfaceParams.y > 0.5) {
        roughness = clamp(texRough * uSurfaceParams.z + uSurfaceParams.w, 0.04, 1.0);
    } else {
        roughness = clamp(lerp(uMatParams.x, 0.35, uSurfaceParams.w * 0.5), 0.04, 1.0);
    }

    // Apply Feature #1 (3D Procedural Noise: FBM + Worley marble/stone veining)
    if (uNoiseParams.x > 0.5 && matType != 4) {
        float scale = uNoiseParams.y;
        float3 np = pin.worldPos * scale + float3(uExtraParams.y * 7.3, 0.0, uExtraParams.y * 3.1);
        float f1 = FBM3D(np, 4);
        float f2 = FBM3D(np * 2.1 + float3(f1 * 1.8, f1 * 1.2, 0.0), 3);
        float cell = Worley2D(pin.worldPos.xz * scale * 1.4 + f1 * 1.2);
        float veins = smoothstep(0.38, 0.72, abs(sin((pin.worldPos.y * scale * 2.2 + f2 * 4.5))));
        float3 darkTone  = albedo * float3(0.62, 0.64, 0.70);
        float3 lightTone = min(albedo * 1.38 + float3(0.08, 0.07, 0.05), 1.0);
        float3 procCol = lerp(darkTone, lightTone, saturate(f2 * 0.7 + veins * 0.35));
        procCol *= lerp(0.82, 1.12, saturate(cell));
        float mixAmt = uNoiseParams.z * (0.45 + 0.55 * uExtraParams.x);
        albedo = lerp(albedo, procCol, saturate(mixAmt));
        // Procedural noise also subtly enriches roughness variation
        if (uSurfaceParams.y > 0.5) {
            roughness = clamp(roughness + (f1 - 0.5) * 0.18 * uNoiseParams.z, 0.04, 1.0);
        }
    }

    float3 V = normalize(uCamPosTime.xyz - pin.worldPos);
    float NoV = max(dot(N, V), 0.001);
    float3 F0 = lerp(float3(0.04, 0.04, 0.04), albedo, metallic);

    // --- Direct Directional Sun Lighting + Feature #6 Soft Shadows ---
    float3 L = normalize(uSunDirInt.xyz);
    float3 H = normalize(V + L);
    float NoL = max(dot(N, L), 0.0);
    float NoH = max(dot(N, H), 0.0);
    float HoV = max(dot(H, V), 0.0);

    float shadow = CalcSoftShadow(texShadow, sampPoint, pin.worldPos, N0, L, pin.pos.xy);

    float D = D_GGX(NoH, roughness);
    float G = G_Smith(NoV, max(NoL, 0.001), roughness);
    float3 F = F_Schlick(HoV, F0);
    float3 specDirect = (D * G * F) / max(4.0 * NoV * max(NoL, 0.001), 0.001);
    float3 kD = (1.0 - F) * (1.0 - metallic);
    float3 diffuseDirect = kD * albedo / PI;
    float3 directLight = (diffuseDirect + specDirect) * uSunColor.rgb * uSunDirInt.w * NoL * shadow;

    // --- Two Warm Brazier Point Lights (with realistic inverse-square falloff) ---
    float3 pointLight = float3(0.0);
    float plRadius = uPointColor1.w;
    [unroll]
    for (int pi = 0; pi < 2; ++pi) {
        float3 plPos = (pi == 0) ? uPointLight0.xyz : uPointLight1.xyz;
        float  plInt = (pi == 0) ? uPointLight0.w   : uPointColor0.w;
        float3 plCol = (pi == 0) ? uPointColor0.rgb : uPointColor1.rgb;
        float3 toL = plPos - pin.worldPos;
        float dist = length(toL);
        float3 Lp = toL / max(dist, 0.001);
        float NoLp = max(dot(N, Lp), 0.0);
        if (NoLp > 0.0 && dist < plRadius) {
            float att = pow(saturate(1.0 - dist / plRadius), 2.0) / (1.0 + 0.12 * dist * dist);
            float3 Hp = normalize(V + Lp);
            float NoHp = max(dot(N, Hp), 0.0);
            float HoVp = max(dot(Hp, V), 0.0);
            float Dp = D_GGX(NoHp, roughness);
            float Gp = G_Smith(NoV, NoLp, roughness);
            float3 Fp = F_Schlick(HoVp, F0);
            float3 sp = (Dp * Gp * Fp) / max(4.0 * NoV * NoLp, 0.001);
            float3 kDp = (1.0 - Fp) * (1.0 - metallic);
            pointLight += (kDp * albedo / PI + sp) * plCol * plInt * NoLp * att;
        }
    }

    // --- Feature #4 (SSAO + Cavity + Ground Contact AO) & Feature #5 (HDRI IBL) ---
    float ssao = 1.0;
    if (uShadowParams.w > 0.5 && uClipParams.x < 0.5) {
        ssao = texSSAO.SampleLevel(sampLinear, screenUV, 0).r;
        ssao = lerp(1.0, ssao, uAOParams.x);
    }
    float cavityAO = (uSurfaceParams.y > 0.5) ? lerp(1.0, microAO, 0.75) : 1.0;
    // Subtle analytical ground-plane contact occlusion around base pedestals & columns
    float groundContact = smoothstep(0.0, 0.45, abs(pin.worldPos.y)) * 0.12 + 0.88;
    float totalAO = ssao * cavityAO * groundContact;

    float3 R = reflect(-V, N);
    float3 F_ibl = F_SchlickRoughness(NoV, F0, roughness);
    float3 kD_ibl = (1.0 - F_ibl) * (1.0 - metallic);

    float3 ambient = float3(0.0);
    if (uAmbientColor.a > 0.5) {
        float3 irr = texIBLDiff.SampleLevel(sampLinear, N, 0).rgb * uAmbientColor.rgb;
        float3 pref = texIBLSpec.SampleLevel(sampLinear, R, roughness * 5.0).rgb * uAmbientColor.rgb;
        float2 brdf = EnvBRDFApprox(roughness, NoV);
        ambient = (kD_ibl * irr * albedo + pref * (F_ibl * brdf.x + brdf.y)) * totalAO;
    } else {
        ambient = albedo * float3(0.18, 0.18, 0.20) * (1.0 - metallic * 0.85) * totalAO;
    }

    float3 color = ambient + directLight + pointLight + emissive;

    // --- Feature #7: Planar Reflection on Flooded Courtyard Floor ---
    if (matType == 1 && uAOParams.z > 0.5 && uClipParams.x < 0.5) {
        float2 rippleOff = N.xz * (0.045 * uWaterParams.x);
        float2 reflUV = clamp(screenUV + rippleOff, 0.002, 0.998);
        float3 planarRefl = texPlanarRefl.SampleLevel(sampLinear, reflUV, 0).rgb;
        float fresnelWater = 0.06 + 0.94 * pow(saturate(1.0 - NoV), 4.0);
        float puddleMask = smoothstep(0.28, 0.68, FBM2D(pin.worldPos.xz * 0.16 + 4.2, 3));
        float reflWeight = saturate(lerp(0.28, 0.92, fresnelWater) * (0.45 + 0.55 * (1.0 - roughness)) * uAOParams.w);
        // Subtle water tint in grazing reflections + crisp planar reflection over stone
        float3 waterTint = lerp(float3(0.88, 0.92, 0.96), float3(1.0, 1.0, 1.0), puddleMask);
        color = lerp(color, planarRefl * waterTint, clamp(reflWeight, 0.0, 0.94));
        // Keep direct sun specular glints on water ripples on top!
        color += specDirect * uSunColor.rgb * uSunDirInt.w * shadow * 0.45;
    }

    // --- Feature #8: Subsurface Scattering (Jade / Wax / Skin / Magma) ---
    if (matType == 2 && uWaterParams.y > 0.5 && uClipParams.x < 0.5) {
        float thickness = texThickness.SampleLevel(sampLinear, screenUV, 0).r;
        float3 sssCol = uSSSColor.rgb;
        float3 sssSun = CalcSubsurface(N, V, L, uSunColor.rgb * uSunDirInt.w, thickness, shadow, sssCol);
        // Point-light SSS glow from braziers too!
        float3 sssPoint = float3(0.0);
        float3 toP0 = uPointLight0.xyz - pin.worldPos;
        float d0 = length(toP0);
        float att0 = pow(saturate(1.0 - d0 / uPointColor1.w), 2.0) / (1.0 + 0.12 * d0 * d0);
        sssPoint += CalcSubsurface(N, V, normalize(toP0), uPointColor0.rgb * uPointLight0.w * att0, thickness, 1.0, sssCol) * 0.6;
        // Subtle glossy lacquer / jade clearcoat highlight
        float3 Hclear = normalize(V + L);
        float clearSpec = D_GGX(max(dot(N, Hclear), 0.0), 0.08) * 0.04 * shadow;
        color += sssSun + sssPoint + clearSpec * uSunColor.rgb * uSunDirInt.w;
    }

    // --- Feature #11: Per-Object & Camera Screen-Space Velocity (RG16F) ---
    float2 vel = float2(0.0, 0.0);
    if (uClipParams.x < 0.5) {
        float2 currNDC = pin.currClip.xy / max(pin.currClip.w, 0.0001);
        float2 prevNDC = pin.prevClip.xy / max(pin.prevClip.w, 0.0001);
        // Convert NDC delta to UV delta (note Y inversion!)
        vel = (currNDC - prevNDC) * float2(0.5, -0.5);
        // Clamp extreme velocities (e.g. newly uncovered background pixels)
        float vLen = length(vel);
        if (vLen > 0.08) vel *= (0.08 / vLen);
    }

    o.color = float4(max(color, 0.0), 1.0);
    o.velocity = vel;
    return o;
}
)HLSL";

// =========================================================================
// PASS 7: 3D Instanced Soft-Depth Glowing Particles
// =========================================================================
inline const char* ParticleVS = R"HLSL(
struct VSIn {
    float2 corner   : POSITION;   // quad corner [-1..1]
    float4 posSize  : TEXCOORD0;  // xyz=worldPos, w=size
    float4 colorAlp : TEXCOORD1;  // rgb=HDR color, a=alpha
};
struct VSOut {
    float4 pos      : SV_Position;
    float2 localUV  : TEXCOORD0;
    float4 colorAlp : TEXCOORD1;
    float  viewZ    : TEXCOORD2;
};
VSOut main(VSIn vin) {
    float3 camRight = float3(uView[0][0], uView[1][0], uView[2][0]);
    float3 camUp    = float3(uView[0][1], uView[1][1], uView[2][1]);
    float3 wp = vin.posSize.xyz + (camRight * vin.corner.x + camUp * vin.corner.y) * vin.posSize.w;
    float4 vp = mul(float4(wp, 1.0), uView);
    VSOut o;
    o.pos = mul(vp, uProj);
    o.localUV = vin.corner;
    o.colorAlp = vin.colorAlp;
    o.viewZ = vp.z;
    return o;
}
)HLSL";

inline const char* ParticlePS = R"HLSL(
Texture2D texMainDepth : register(t0);
SamplerState sampPoint  : register(s0);

struct PSIn {
    float4 pos      : SV_Position;
    float2 localUV  : TEXCOORD0;
    float4 colorAlp : TEXCOORD1;
    float  viewZ    : TEXCOORD2;
};

float4 main(PSIn pin) : SV_Target {
    if (uVolParams.z < 0.5) discard;
    float r2 = dot(pin.localUV, pin.localUV);
    if (r2 > 1.0) discard;

    // Soft glowing core + smooth halo
    float core = exp(-r2 * 5.2);
    float halo = pow(saturate(1.0 - r2), 2.2) * 0.45;
    float shape = core + halo;

    // Soft-depth fade against opaque scene geometry
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float sceneZ = LinearizeDepth(texMainDepth.SampleLevel(sampPoint, uv, 0).r);
    float softFade = saturate((sceneZ - pin.viewZ) / 0.45);

    float alpha = pin.colorAlp.a * shape * softFade;
    float3 hdr = pin.colorAlp.rgb * uVolParams.w * (core * 1.6 + halo);
    return float4(hdr * alpha, alpha);
}
)HLSL";

// =========================================================================
// PASS 8: Volumetric Light Raymarching (3D Shadowed God Rays + FBM Mist + Sun Shafts)
// =========================================================================
inline const char* VolumetricPS = R"HLSL(
Texture2D texMainDepth : register(t0);
Texture2D texShadow    : register(t1);
SamplerState sampPoint  : register(s0);
SamplerState sampLinear : register(s1);

struct PSIn { float4 pos : SV_Position; };

float SampleShadowVis(float3 worldPos) {
    float4 ls = mul(float4(worldPos, 1.0), uLightVP);
    float3 p = ls.xyz / ls.w;
    float2 uv = float2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5);
    if (uv.x < 0.002 || uv.x > 0.998 || uv.y < 0.002 || uv.y > 0.998 || p.z > 1.0 || p.z < 0.0) {
        return 1.0;
    }
    float d = texShadow.SampleLevel(sampPoint, uv, 0).r;
    return (p.z - 0.002 <= d) ? 1.0 : 0.0;
}

float4 main(PSIn pin) : SV_Target {
    if (uSSSParams.z < 0.5) return float4(0.0, 0.0, 0.0, 1.0);

    float2 uv = pin.pos.xy * uTargetSize.zw;
    float depthRaw = texMainDepth.SampleLevel(sampPoint, uv, 0).r;
    float sceneDist = (depthRaw >= 0.9999) ? 38.0 : LinearizeDepth(depthRaw);
    float maxDist = min(sceneDist, 34.0);

    // Reconstruct world ray
    float2 ndc = float2(uv.x * 2.0 - 1.0, 1.0 - uv.y * 2.0);
    float4 farWorld = mul(float4(ndc, 1.0, 1.0), uInvViewProj);
    farWorld.xyz /= farWorld.w;
    float3 rayOrigin = uCamPosTime.xyz;
    float3 rayDir = normalize(farWorld.xyz - rayOrigin);

    float3 sunDir = normalize(uSunDirInt.xyz);
    float cosTheta = dot(rayDir, sunDir);
    float phaseSun = HenyeyGreenstein(cosTheta, uVolParams.x);
    float phaseIso = 0.25 / PI;

    const int STEPS = 32;
    float stepLen = maxDist / float(STEPS);
    float jitter = InterleavedGradientNoise(pin.pos.xy);

    float3 accumLight = float3(0.0);
    float transmittance = 1.0;
    float baseDensity = uSSSParams.w;
    float3 sunRadiance = uSunColor.rgb * uSunDirInt.w;

    for (int i = 0; i < STEPS; ++i) {
        float t = (float(i) + jitter) * stepLen;
        float3 pos = rayOrigin + rayDir * t;

        // Ground-hugging volumetric fog + drifting 3D procedural mist wisps
        float heightFalloff = exp(-max(pos.y, 0.0) * 0.19);
        float mistNoise = 0.55 + 0.90 * FBM3D(pos * 0.22 + float3(uCamPosTime.w * 0.16, -uCamPosTime.w * 0.05, uCamPosTime.w * 0.11), 3);
        float localSigma = baseDensity * heightFalloff * mistNoise;

        float vis = SampleShadowVis(pos);
        // Volumetric sunlight shafts where not occluded by columns/arch/orb!
        float3 scatter = sunRadiance * (phaseSun * 1.45 + phaseIso * 0.35) * vis;

        // Warm local volumetric halos around the two temple braziers
        float d0 = length(pos - uPointLight0.xyz);
        float d1 = length(pos - uPointLight1.xyz);
        float r = uPointColor1.w * 0.42;
        float a0 = pow(saturate(1.0 - d0 / r), 2.4);
        float a1 = pow(saturate(1.0 - d1 / r), 2.4);
        scatter += (uPointColor0.rgb * uPointLight0.w * a0 + uPointColor1.rgb * uPointColor0.w * a1) * 0.055;

        // Ambient atmospheric veil
        scatter += uAmbientColor.rgb * 0.12;

        float stepExt = localSigma * stepLen;
        float stepTrans = exp(-stepExt);
        // Energy-conserving integration (Frostbite / Schneider)
        float3 stepScatter = scatter * (1.0 - stepTrans);
        accumLight += transmittance * stepScatter;
        transmittance *= stepTrans;
        if (transmittance < 0.02) break;
    }

    // Screen-space radial crepuscular god-rays when looking near the sun behind architecture
    float sunScreenVis = 0.0;
    float4 sunClip = mul(float4(rayOrigin + sunDir * 80.0, 1.0), uViewProj);
    if (sunClip.w > 0.0) {
        float2 sunUV = float2(sunClip.x / sunClip.w * 0.5 + 0.5, 0.5 - sunClip.y / sunClip.w * 0.5);
        float2 deltaUV = (uv - sunUV) * (0.86 / 12.0);
        float2 curUV = uv;
        float decay = 1.0;
        float shaftAccum = 0.0;
        for (int s = 0; s < 12; ++s) {
            curUV -= deltaUV;
            if (curUV.x >= 0.0 && curUV.x <= 1.0 && curUV.y >= 0.0 && curUV.y <= 1.0) {
                float sd = texMainDepth.SampleLevel(sampPoint, curUV, 0).r;
                float isSky = step(0.9995, sd);
                float radialFalloff = exp(-length(curUV - sunUV) * 3.8);
                shaftAccum += isSky * radialFalloff * decay;
            }
            decay *= 0.90;
        }
        float sunAlign = saturate(cosTheta * 0.5 + 0.5);
        sunScreenVis = shaftAccum * 0.055 * sunAlign;
        accumLight += sunRadiance * sunScreenVis;
    }

    float strength = uVolParams.y;
    accumLight *= strength;
    float finalTrans = lerp(1.0, transmittance, saturate(strength));
    return float4(accumLight, finalTrans);
}
)HLSL";

inline const char* CompositeVolPS = R"HLSL(
Texture2D texHDR : register(t0);
Texture2D texVol : register(t1);
SamplerState sampLinear : register(s1);
struct PSIn { float4 pos : SV_Position; };
float4 main(PSIn pin) : SV_Target {
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float3 hdr = texHDR.SampleLevel(sampLinear, uv, 0).rgb;
    float4 vol = texVol.SampleLevel(sampLinear, uv, 0);
    return float4(hdr * vol.a + vol.rgb, 1.0);
}
)HLSL";

// =========================================================================
// PASS 10: 15-Tap Depth-Aware Tile-Max Velocity Motion Blur
// =========================================================================
inline const char* MotionBlurPS = R"HLSL(
Texture2D texHDR      : register(t0);
Texture2D texVelocity : register(t1);
Texture2D texDepth    : register(t2);
SamplerState sampLinear : register(s1);
SamplerState sampPoint  : register(s0);
struct PSIn { float4 pos : SV_Position; };

float4 main(PSIn pin) : SV_Target {
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float3 centerCol = texHDR.SampleLevel(sampLinear, uv, 0).rgb;

    if (uPostParams.x < 0.5 || uPostParams.y <= 0.001 || uClipParams.x > 0.5) {
        return float4(centerCol, 1.0);
    }

    // Neighborhood max-velocity dilation (3x3) for clean silhouette bleeding
    float centerZ = LinearizeDepth(texDepth.SampleLevel(sampPoint, uv, 0).r);
    float2 maxVel = texVelocity.SampleLevel(sampPoint, uv, 0).rg;
    float maxLen = dot(maxVel, maxVel);

    float2 texel = uTargetSize.zw;
    [unroll]
    for (int y = -1; y <= 1; ++y) {
        [unroll]
        for (int x = -1; x <= 1; ++x) {
            if (x == 0 && y == 0) continue;
            float2 nuv = uv + float2(float(x), float(y)) * texel * 1.5;
            float2 nv = texVelocity.SampleLevel(sampPoint, nuv, 0).rg;
            float nz = LinearizeDepth(texDepth.SampleLevel(sampPoint, nuv, 0).r);
            // Foreground moving pixels dominate static background
            if (nz <= centerZ + 0.25) {
                float l2 = dot(nv, nv);
                if (l2 > maxLen) {
                    maxLen = l2;
                    maxVel = nv;
                }
            }
        }
    }

    float2 vel = maxVel * uPostParams.y;
    float vLen = length(vel);
    if (vLen < 0.0004) return float4(centerCol, 1.0);
    if (vLen > 0.065) vel *= (0.065 / vLen);

    // 15-tap jittered symmetric directional blur
    const int TAPS = 15;
    float jitter = InterleavedGradientNoise(pin.pos.xy) - 0.5;
    float3 accum = centerCol * 0.5;
    float totalW = 0.5;
    float2 centerVel = texVelocity.SampleLevel(sampPoint, uv, 0).rg;
    float centerSpeed = length(centerVel);

    for (int i = 0; i < TAPS; ++i) {
        float t = ((float(i) + 0.5) / float(TAPS) - 0.5 + jitter * 0.06);
        float2 suv = clamp(uv + vel * t, 0.001, 0.999);
        float3 scol = texHDR.SampleLevel(sampLinear, suv, 0).rgb;
        float2 sVel = texVelocity.SampleLevel(sampPoint, suv, 0).rg;
        float sZ = LinearizeDepth(texDepth.SampleLevel(sampPoint, suv, 0).r);

        // Weight compatibility so background doesn't smear onto moving foreground
        float depthW = saturate(1.0 - abs(sZ - centerZ) / max(centerZ * 0.15, 0.35));
        float velW = saturate(dot(sVel, centerVel) / max(centerSpeed * centerSpeed, 1e-6) + 0.35);
        float w = (centerSpeed > 0.0005) ? lerp(velW, 1.0, depthW) : 1.0;
        accum += scol * w;
        totalW += w;
    }

    return float4(accum / totalW, 1.0);
}
)HLSL";

// =========================================================================
// PASS 9: HDR Bloom Threshold + Separable Gaussian Blur
// =========================================================================
inline const char* BloomThresholdPS = R"HLSL(
Texture2D texHDR : register(t0);
SamplerState sampLinear : register(s1);
struct PSIn { float4 pos : SV_Position; };
float4 main(PSIn pin) : SV_Target {
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float3 c = texHDR.SampleLevel(sampLinear, uv, 0).rgb;
    float lum = dot(c, float3(0.2126, 0.7152, 0.0722));
    float thresh = uLift.w;
    float soft = clamp(lum - thresh + 0.35, 0.0, 0.70);
    soft = (soft * soft) / 1.40;
    float contrib = max(soft, lum - thresh) / max(lum, 0.0001);
    return float4(c * max(contrib, 0.0), 1.0);
}
)HLSL";

inline const char* BloomBlurPS = R"HLSL(
Texture2D texSrc : register(t0);
SamplerState sampLinear : register(s1);
struct PSIn { float4 pos : SV_Position; };
float4 main(PSIn pin) : SV_Target {
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float2 stepUV = uMatParams.xy * uTargetSize.zw * 1.65;
    const float w[5] = { 0.227027, 0.1945946, 0.1216216, 0.054054, 0.016216 };
    float3 sum = texSrc.SampleLevel(sampLinear, uv, 0).rgb * w[0];
    for (int i = 1; i < 5; ++i) {
        float2 off = stepUV * float(i);
        sum += texSrc.SampleLevel(sampLinear, uv + off, 0).rgb * w[i];
        sum += texSrc.SampleLevel(sampLinear, uv - off, 0).rgb * w[i];
    }
    return float4(sum, 1.0);
}
)HLSL";

// =========================================================================
// PASS 11: HDR Bloom Composite + ACES/AgX Tone Mapping + Color Correction (#12) + FXAA
// =========================================================================
inline const char* PostProcessPS = R"HLSL(
Texture2D texHDR   : register(t0);
Texture2D texBloom : register(t1);
SamplerState sampLinear : register(s1);
struct PSIn { float4 pos : SV_Position; };

float3 ACESFilm(float3 x) {
    const float a = 2.51;
    const float b = 0.03;
    const float c = 2.43;
    const float d = 0.59;
    const float e = 0.14;
    return saturate((x * (a * x + b)) / (x * (c * x + d) + e));
}

float3 AgXToneMap(float3 x) {
    // Smooth highlight-desaturating filmic curve
    float lum = dot(x, float3(0.2126, 0.7152, 0.0722));
    float3 ratio = x / max(lum, 0.0001);
    float mappedLum = (lum * (1.0 + lum * 0.18)) / (1.0 + lum * 1.12 + 0.08);
    float3 col = ratio * mappedLum;
    float desat = saturate(lum * 0.22);
    return saturate(lerp(col, float3(mappedLum, mappedLum, mappedLum), desat * 0.48));
}

float3 ApplyWhiteBalance(float3 col, float temp, float tint) {
    // Linear-space color temperature (warm <-> cool) and green <-> magenta tint
    col.r *= (1.0 + temp * 0.32 + tint * 0.14);
    col.g *= (1.0 - tint * 0.18);
    col.b *= (1.0 - temp * 0.34 + tint * 0.14);
    return max(col, 0.0);
}

float3 ApplyColorCorrection(float3 hdr, float2 uv) {
    // Exposure (EV stops)
    hdr *= exp2(uGradeParams0.x);
    // White balance
    hdr = ApplyWhiteBalance(hdr, uGradeParams0.w, uGradeParams1.x);
    // 3-Way Lift / Gamma / Gain in linear space
    float3 lift  = max(uLift.rgb, 0.001);
    float3 gamma = max(uGamma.rgb, 0.001);
    float3 gain  = max(uGain.rgb, 0.001);
    hdr = hdr * gain + (lift - 1.0) * 0.08;
    hdr = max(hdr, 0.0);

    // Tone mapping
    int tm = int(uPostParams.w + 0.5);
    float3 col;
    if (tm == 0)      col = ACESFilm(hdr);
    else if (tm == 1) col = AgXToneMap(hdr);
    else              col = saturate(hdr / (1.0 + hdr));

    col = pow(max(col, 0.0), 1.0 / 2.2);

    // Split-toning presets
    int gp = int(uGradeParams1.w + 0.5);
    float lum = dot(col, float3(0.2126, 0.7152, 0.0722));
    if (gp == 1) {
        // Cinematic Teal & Orange
        col += float3(-0.03, 0.025, 0.055) * (1.0 - lum) + float3(0.055, 0.02, -0.04) * lum;
    } else if (gp == 2) {
        // Warm Vintage Golden Film
        col = lerp(col, float3(1.06, 0.96, 0.80) * pow(col, float3(0.95, 1.0, 1.08)), 0.45);
    } else if (gp == 3) {
        // Moody Cold Noir
        float g = dot(col, float3(0.299, 0.587, 0.114));
        col = lerp(col, float3(g * 0.88, g * 0.96, g * 1.12), 0.65);
    }

    // Gamma midtone adjustment
    col = pow(saturate(col), 1.0 / gamma);

    // Contrast (S-curve around 0.5 perceptual mid-gray)
    float contrast = uGradeParams0.y;
    col = saturate((col - 0.5) * contrast + 0.5);

    // Rec.709 Saturation
    float gLum = dot(col, float3(0.2126, 0.7152, 0.0722));
    col = saturate(lerp(float3(gLum, gLum, gLum), col, uGradeParams0.z));

    // Subtle optical vignette
    float2 d = (uv - 0.5) * float2(uTargetSize.x / max(uTargetSize.y, 1.0), 1.0);
    float vig = 1.0 - dot(d, d) * uGradeParams1.z * 0.55;
    col *= saturate(vig);

    return col;
}

float Luma(float3 c) { return dot(c, float3(0.299, 0.587, 0.114)); }

float4 main(PSIn pin) : SV_Target {
    float2 uv = pin.pos.xy * uTargetSize.zw;
    float3 col = texHDR.SampleLevel(sampLinear, uv, 0).rgb;

    // Additive HDR Bloom (applied when Color Correction or Bloom is active)
    if (uPostParams.z > 0.5 && uGradeParams1.y > 0.001) {
        col += texBloom.SampleLevel(sampLinear, uv, 0).rgb * uGradeParams1.y;
    }

    if (uPostParams.z < 0.5) {
        // Color Correction OFF: raw linear -> sRGB clamp for clear before/after comparison
        float3 raw = saturate(pow(max(col, 0.0), 1.0 / 2.2));
        return float4(raw, 1.0);
    }

    // Lightweight FXAA 3 edge-aware anti-aliasing on tone-mapped color
    float3 rgbM  = ApplyColorCorrection(col, uv);
    float lumaM  = Luma(rgbM);
    float2 rcp   = uTargetSize.zw;

    float lumaNW = Luma(ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uv + float2(-1.0, -1.0) * rcp, 0).rgb, uv + float2(-1.0, -1.0) * rcp));
    float lumaNE = Luma(ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uv + float2( 1.0, -1.0) * rcp, 0).rgb, uv + float2( 1.0, -1.0) * rcp));
    float lumaSW = Luma(ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uv + float2(-1.0,  1.0) * rcp, 0).rgb, uv + float2(-1.0,  1.0) * rcp));
    float lumaSE = Luma(ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uv + float2( 1.0,  1.0) * rcp, 0).rgb, uv + float2( 1.0,  1.0) * rcp));

    float lumaMin = min(lumaM, min(min(lumaNW, lumaNE), min(lumaSW, lumaSE)));
    float lumaMax = max(lumaM, max(max(lumaNW, lumaNE), max(lumaSW, lumaSE)));
    float range = lumaMax - lumaMin;
    if (range < max(0.0312, lumaMax * 0.125)) {
        return float4(rgbM, 1.0);
    }

    float2 dir;
    dir.x = -((lumaNW + lumaNE) - (lumaSW + lumaSE));
    dir.y =  ((lumaNW + lumaSW) - (lumaNE + lumaSE));
    float dirReduce = max((lumaNW + lumaNE + lumaSW + lumaSE) * 0.03125, 0.0078125);
    float rcpDirMin = 1.0 / (min(abs(dir.x), abs(dir.y)) + dirReduce);
    dir = clamp(dir * rcpDirMin, -4.0, 4.0) * rcp;

    float2 uvA0 = uv + dir * (1.0 / 3.0 - 0.5);
    float2 uvA1 = uv + dir * (2.0 / 3.0 - 0.5);
    float3 rgbA = 0.5 * (
        ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uvA0, 0).rgb, uvA0) +
        ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uvA1, 0).rgb, uvA1));
    float2 uvB0 = uv + dir * -0.5;
    float2 uvB1 = uv + dir *  0.5;
    float3 rgbB = rgbA * 0.5 + 0.25 * (
        ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uvB0, 0).rgb, uvB0) +
        ApplyColorCorrection(texHDR.SampleLevel(sampLinear, uvB1, 0).rgb, uvB1));
    float lumaB = Luma(rgbB);
    float3 finalCol = (lumaB < lumaMin || lumaB > lumaMax) ? rgbA : rgbB;
    return float4(saturate(finalCol), 1.0);
}
)HLSL";

// =========================================================================
// PASS 12: Native Direct3D 11 Engine HUD & Control Panel
// =========================================================================
inline const char* UIVS = R"HLSL(
cbuffer UICB : register(b2) {
    float4 uScreenSize; // x=w, y=h, z=1/w, w=1/h
};
struct VSIn {
    float2 pos : POSITION;
    float4 col : COLOR;
    float2 uv  : TEXCOORD0;
};
struct VSOut {
    float4 pos : SV_Position;
    float4 col : COLOR;
    float2 uv  : TEXCOORD0;
};
VSOut main(VSIn vin) {
    VSOut o;
    float2 ndc = float2(vin.pos.x * uScreenSize.z * 2.0 - 1.0, 1.0 - vin.pos.y * uScreenSize.w * 2.0);
    o.pos = float4(ndc, 0.0, 1.0);
    o.col = vin.col;
    o.uv  = vin.uv;
    return o;
}
)HLSL";

inline const char* UIPS = R"HLSL(
Texture2D texUI : register(t0);
SamplerState sampLinear : register(s1);
struct PSIn {
    float4 pos : SV_Position;
    float4 col : COLOR;
    float2 uv  : TEXCOORD0;
};
float4 main(PSIn pin) : SV_Target {
    float a = texUI.SampleLevel(sampLinear, pin.uv, 0).a;
    return float4(pin.col.rgb, pin.col.a * a);
}
)HLSL";

} // namespace Shaders
// ===FILE:src/scene.hpp===
#pragma once
#include "math3d.hpp"
#include "mesh.hpp"
#include <vector>
#include <random>
#include <cmath>

struct EngineSettings {
    // 1. Procedural Noise
    bool  enableNoise = true;
    float noiseScale = 0.52f;
    float noiseStrength = 0.78f;

    // 2. Normal Maps
    bool  enableNormalMaps = true;
    float normalStrength = 1.35f;

    // 3. Roughness Map
    bool  enableRoughnessMap = true;
    float roughnessScale = 1.05f;
    float wetnessBias = -0.05f;

    // 4. Ambient Occlusion
    bool  enableAO = true;
    float aoIntensity = 1.25f;
    float aoRadius = 0.85f;

    // 5. HDRI Sky & IBL
    bool  enableHDRI = true;
    int   skyPreset = 0; // 0=Sunset, 1=Noon, 2=CyberNight, 3=Studio
    float sunElevationDeg = 21.0f;
    float sunAzimuthDeg = 196.0f; // shines right through monumental arch toward courtyard!
    float sunIntensity = 4.6f;
    int   sssMaterialPreset = 0; // 0=Jade, 1=CandleWax, 2=Skin, 3=Magma

    // 6. Soft Shadows
    bool  enableSoftShadows = true;
    float shadowSoftness = 2.8f; // PCF radius in shadow texels
    float shadowStrength = 0.92f;

    // 7. Planar Reflection
    bool  enablePlanarRefl = true;
    float reflStrength = 0.85f;
    float waterRipple = 0.42f;

    // 8. Subsurface Scattering
    bool  enableSSS = true;
    float sssIntensity = 1.45f;
    float sssDistortion = 0.42f;
    float sssPower = 3.2f;
    float sssRadius = 0.55f;

    // 9. Particles
    bool  enableParticles = true;
    float particleDensity = 1.0f;
    float particleGlow = 2.2f;

    // 10. Volumetric Light
    bool  enableVolumetric = true;
    float volDensity = 0.042f;
    float volAnisotropy = 0.72f;
    float volStrength = 1.25f;

    // 11. Motion Blur
    bool  enableMotionBlur = true;
    float motionBlurStrength = 1.15f;

    // 12. Color Correction & Bloom
    bool  enableColorCorr = true;
    int   toneMapMode = 0;    // 0=ACES, 1=AgX, 2=Neutral
    int   gradingPreset = 1;  // 0=Neutral, 1=Cinematic, 2=WarmGolden, 3=ColdNoir
    float exposure = 0.12f;
    float contrast = 1.08f;
    float saturation = 1.12f;
    float temperature = 0.08f;
    float tint = 0.0f;
    float bloomStrength = 0.34f;
    float bloomThreshold = 1.15f;
    float vignette = 0.35f;

    // Engine Viewport / Simulation
    bool  autoOrbit = false;
    bool  paused = false;
    bool  wireframe = false;
    bool  showHUD = true;

    Vec3 GetSunDirection() const {
        float el = sunElevationDeg * DEG2RAD;
        float az = sunAzimuthDeg * DEG2RAD;
        float y = std::sin(el);
        float r = std::cos(el);
        return Normalize({ r * std::sin(az), y, r * std::cos(az) });
    }

    void ApplySkyPreset(int preset) {
        skyPreset = preset;
        enableHDRI = true;
        if (preset == 0) { // Golden Sunset
            sunElevationDeg = 19.0f; sunAzimuthDeg = 194.0f; sunIntensity = 4.8f;
            volDensity = 0.044f; volStrength = 1.35f; particleGlow = 2.4f;
            exposure = 0.14f; temperature = 0.10f; bloomStrength = 0.36f;
        } else if (preset == 1) { // Clear Noon
            sunElevationDeg = 48.0f; sunAzimuthDeg = 165.0f; sunIntensity = 5.4f;
            volDensity = 0.022f; volStrength = 0.85f; particleGlow = 1.5f;
            exposure = -0.10f; temperature = -0.02f; bloomStrength = 0.24f;
        } else if (preset == 2) { // Cyber Neon Night
            sunElevationDeg = 24.0f; sunAzimuthDeg = 200.0f; sunIntensity = 1.35f;
            volDensity = 0.056f; volStrength = 1.45f; particleGlow = 3.2f;
            exposure = 0.32f; temperature = -0.18f; bloomStrength = 0.48f;
        } else { // Architectural Studio HDRI
            sunElevationDeg = 38.0f; sunAzimuthDeg = 148.0f; sunIntensity = 3.8f;
            volDensity = 0.015f; volStrength = 0.55f; particleGlow = 1.2f;
            exposure = 0.04f; temperature = 0.0f; bloomStrength = 0.22f;
        }
    }

    void ApplyGradingPreset(int preset) {
        gradingPreset = preset;
        enableColorCorr = true;
        if (preset == 0) { // Neutral ACES
            exposure = 0.05f; contrast = 1.04f; saturation = 1.04f; temperature = 0.0f; tint = 0.0f;
        } else if (preset == 1) { // Cinematic Teal & Orange
            exposure = 0.12f; contrast = 1.10f; saturation = 1.14f; temperature = 0.08f; tint = 0.02f;
        } else if (preset == 2) { // Warm Vintage Golden
            exposure = 0.16f; contrast = 1.06f; saturation = 1.08f; temperature = 0.22f; tint = -0.04f;
        } else { // Moody Cold Noir
            exposure = 0.04f; contrast = 1.18f; saturation = 0.88f; temperature = -0.22f; tint = 0.06f;
        }
    }

    void ResetDefaults() { *this = EngineSettings{}; }
};

struct Camera {
    Vec3 target = { 0.0f, 2.25f, -0.8f };
    float yaw = -0.44f;
    float pitch = 0.20f;
    float distance = 13.5f;

    float targetYaw = -0.44f;
    float targetPitch = 0.20f;
    float targetDist = 13.5f;
    Vec3 targetFocus = { 0.0f, 2.25f, -0.8f };

    Vec3 position = { 0.0f, 4.0f, -12.0f };
    float fovY = 48.0f * DEG2RAD;
    float zNear = 0.15f;
    float zFar = 140.0f;

    Mat4 view = Mat4::Identity();
    Mat4 proj = Mat4::Identity();
    Mat4 viewProj = Mat4::Identity();
    Mat4 prevViewProj = Mat4::Identity();
    bool hasPrev = false;

    void SetPreset(int idx) {
        if (idx == 0) { // F1: Wide Establishing Courtyard Showcase
            targetFocus = { 0.0f, 2.25f, -0.8f };
            targetYaw = -0.44f; targetPitch = 0.20f; targetDist = 13.5f;
        } else if (idx == 1) { // F2: Close-up SSS Orb & PBR Material Spheres
            targetFocus = { 0.0f, 2.1f, 1.2f };
            targetYaw = 0.36f; targetPitch = 0.14f; targetDist = 6.2f;
        } else if (idx == 2) { // F3: Low-angle Water Planar Reflection & Soft Shadows
            targetFocus = { 0.0f, 1.5f, -1.6f };
            targetYaw = -0.18f; targetPitch = 0.07f; targetDist = 12.0f;
        } else if (idx == 3) { // F4: Volumetric God Rays & Monumental Arch
            targetFocus = { 0.0f, 2.8f, -2.5f };
            targetYaw = 0.15f; targetPitch = 0.05f; targetDist = 10.5f;
        }
    }

    void Update(float dt, float aspect, const EngineSettings& cfg) {
        if (cfg.autoOrbit && !cfg.paused) {
            targetYaw += dt * 0.52f;
        }
        float smooth = 1.0f - std::exp(-dt * 10.0f);
        yaw = Lerp(yaw, targetYaw, smooth);
        pitch = Lerp(pitch, targetPitch, smooth);
        distance = Lerp(distance, targetDist, smooth);
        target = Lerp(target, targetFocus, smooth);

        float cp = std::cos(pitch), sp = std::sin(pitch);
        float cy = std::cos(yaw), sy = std::sin(yaw);
        position = target + Vec3(sy * cp, sp, -cy * cp) * distance;
        position.y = std::max(position.y, 0.35f); // stay above water surface

        view = Mat4::LookAtLH(position, target, { 0.0f, 1.0f, 0.0f });
        proj = Mat4::PerspectiveFovLH(fovY, aspect, zNear, zFar);
        if (!hasPrev) {
            prevViewProj = view * proj;
            hasPrev = true;
        }
        viewProj = view * proj;
    }

    void AdvancePrevMatrix() {
        prevViewProj = viewProj;
    }

    void Orbit(float dx, float dy) {
        targetYaw -= dx * 0.0065f;
        targetPitch = Clamp(targetPitch + dy * 0.0055f, -0.05f, 1.38f);
    }

    void Zoom(float wheelDelta) {
        targetDist = Clamp(targetDist * std::pow(0.90f, wheelDelta / 120.0f), 3.2f, 30.0f);
    }

    void Fly(float forward, float right, float up, float dt, bool sprint) {
        Vec3 fwd = Normalize(target - position);
        Vec3 rgt = Normalize(Cross({ 0.0f, 1.0f, 0.0f }, fwd));
        float speed = (sprint ? 11.0f : 5.2f) * dt;
        targetFocus += (fwd * forward + rgt * right + Vec3(0.0f, 1.0f, 0.0f) * up) * speed;
        targetFocus.y = Clamp(targetFocus.y, 0.4f, 14.0f);
    }
};

struct Material {
    Vec3  baseColor = { 0.75f, 0.74f, 0.70f };
    float metallic = 0.0f;
    float baseRoughness = 0.55f;
    int   matType = 0; // 0=standard, 1=waterFloor, 2=SSS, 3=metal, 4=emissive
    int   texSet = 0;  // 0=stone, 1=metal, 2=basalt, 3=water
    float uvScale = 1.0f;
    Vec3  sssColor = { 0.16f, 0.85f, 0.52f };
    float emissive = 0.0f;
    float noiseMix = 0.6f;
    float noiseShift = 0.0f;
    bool  castShadow = true;
};

enum class AnimKind {
    None,
    HeroSSSOrb,
    PendulumBob,
    PendulumRod,
    GyroOuter,
    GyroInner,
    GyroCore,
    KineticOrbitOrb,
    BrazierGlow
};

struct SceneObject {
    int meshIdx = 0;
    Material mat;
    Mat4 world = Mat4::Identity();
    Mat4 prevWorld = Mat4::Identity();
    Mat4 normalMat = Mat4::Identity();
    bool initialized = false;

    AnimKind anim = AnimKind::None;
    Vec3 basePos = { 0, 0, 0 };
    float paramA = 0.0f;
    float paramB = 0.0f;
};

struct Particle {
    Vec3  pos;
    Vec3  vel;
    Vec3  color;
    float size = 0.08f;
    float alpha = 0.7f;
    float phase = 0.0f;
    float life = 0.0f;
    float maxLife = 5.0f;
    bool  isEmber = false;
};

struct ParticleInstanceGPU {
    float posX, posY, posZ, size;
    float colR, colG, colB, alpha;
};

struct Scene {
    std::vector<MeshData> meshes;
    // Named mesh indices
    int mFloor = -1;
    int mBox = -1;
    int mSphere = -1;
    int mColumn = -1;
    int mArch = -1;
    int mTorusOuter = -1;
    int mTorusInner = -1;
    int mCylinder = -1;
    int mBrazierBowl = -1;

    std::vector<SceneObject> objects;
    std::vector<Particle> particles;
    Vec3 brazierPos0 = { -2.35f, 1.52f, -3.55f };
    Vec3 brazierPos1 = {  2.35f, 1.52f, -3.55f };

    void Init() {
        meshes.clear();
        objects.clear();

        mFloor      = AddMesh(CreatePlane(28.0f, 4, 8.0f));
        mBox        = AddMesh(CreateBox(1.0f, 1.0f, 1.0f, 0.55f));
        mSphere     = AddMesh(CreateUVSphere(1.0f, 48, 64));
        mColumn     = AddMesh(CreateFlutedColumn(0.42f, 5.4f, 16, 56, 18));
        mArch       = AddMesh(CreateArchway(2.35f, 3.85f, 1.05f, 1.35f, 18));
        mTorusOuter = AddMesh(CreateTorus(1.05f, 0.085f, 64, 24));
        mTorusInner = AddMesh(CreateTorus(0.72f, 0.075f, 56, 20));
        mCylinder   = AddMesh(CreateCylinder(0.18f, 0.18f, 1.0f, 24, true));
        mBrazierBowl = AddMesh(CreateCylinder(0.32f, 0.56f, 0.44f, 28, true));

        // 1. Reflective Courtyard Water / Wet Stone Floor (Planar Reflection #7)
        {
            SceneObject o;
            o.meshIdx = mFloor;
            o.mat.matType = 1;
            o.mat.texSet = 3;
            o.mat.baseRoughness = 0.08f;
            o.mat.castShadow = false;
            o.world = Mat4::Identity();
            AddObject(o);
        }

        // 2. Central Stepped Stone Dais & Hero Altar Pedestal
        AddBoxObj({ 0.0f, 0.12f, 0.0f }, { 4.4f, 0.24f, 4.4f }, MakeStoneMat({ 0.52f, 0.50f, 0.47f }, 0.55f, 0.0), false);
        AddBoxObj({ 0.0f, 0.34f, 0.0f }, { 3.1f, 0.22f, 3.1f }, MakeStoneMat({ 0.58f, 0.56f, 0.52f }, 0.50f, 0.3), false);
        AddBoxObj({ 0.0f, 0.85f, 0.0f }, { 1.45f, 0.82f, 1.45f }, MakeStoneMat({ 0.48f, 0.46f, 0.44f }, 0.48f, 0.7), false);
        AddBoxObj({ 0.0f, 1.32f, 0.0f }, { 1.72f, 0.16f, 1.72f }, MakeStoneMat({ 0.62f, 0.58f, 0.53f }, 0.42f, 0.9), false);

        // 3. HERO Subsurface Scattering (SSS #8) Translucent Orb + 2 Flanking SSS Orbs
        {
            SceneObject o;
            o.meshIdx = mSphere;
            o.mat.matType = 2;
            o.mat.baseColor = { 0.22f, 0.76f, 0.54f }; // Lush Imperial Jade
            o.mat.sssColor  = { 0.18f, 0.95f, 0.58f };
            o.mat.baseRoughness = 0.14f;
            o.mat.metallic = 0.0f;
            o.mat.noiseMix = 0.45f;
            o.mat.noiseShift = 1.4f;
            o.basePos = { 0.0f, 2.52f, 0.0f };
            o.world = Mat4::Translate(o.basePos) * Mat4::Scale(1.08f, 1.08f, 1.08f);
            o.anim = AnimKind::HeroSSSOrb;
            AddObject(o);
        }

        // Left & Right Flanking SSS Lantern Pedestals + Orbs (Wax & Crimson/Skin)
        const Vec3 flankPos[2] = { { -5.2f, 0.0f, 2.1f }, { 5.2f, 0.0f, 2.1f } };
        const Vec3 flankCol[2] = { { 0.94f, 0.72f, 0.42f }, { 0.88f, 0.28f, 0.22f } };
        const Vec3 flankSSS[2] = { { 1.00f, 0.62f, 0.22f }, { 1.00f, 0.18f, 0.10f } };
        for (int i = 0; i < 2; ++i) {
            AddBoxObj({ flankPos[i].x, 0.55f, flankPos[i].z }, { 0.95f, 1.10f, 0.95f }, MakeStoneMat({ 0.50f, 0.49f, 0.47f }, 0.55f, 1.2f + i));
            SceneObject o;
            o.meshIdx = mSphere;
            o.mat.matType = 2;
            o.mat.baseColor = flankCol[i];
            o.mat.sssColor  = flankSSS[i];
            o.mat.baseRoughness = 0.24f;
            o.mat.noiseMix = 0.35f;
            o.mat.noiseShift = 3.0f + i * 2.1f;
            o.basePos = { flankPos[i].x, 1.68f, flankPos[i].z };
            o.world = Mat4::Translate(o.basePos) * Mat4::Scale(0.58f, 0.58f, 0.58f);
            AddObject(o);
        }

        // 4. Monumental Stone Archway (casts dramatic Volumetric God Rays #10 & Soft Shadows #6!)
        {
            SceneObject o;
            o.meshIdx = mArch;
            o.mat = MakeStoneMat({ 0.58f, 0.55f, 0.50f }, 0.60f, 2.3f);
            o.world = Mat4::Translate(0.0f, 0.0f, -5.8f);
            AddObject(o);
        }

        // 5. 6 Fluted Temple Columns framing the courtyard
        const Vec3 colPositions[6] = {
            { -5.8f, 0.0f, -4.6f }, { -4.2f, 0.0f, -5.8f },
            {  4.2f, 0.0f, -5.8f }, {  5.8f, 0.0f, -4.6f },
            { -6.6f, 0.0f, -0.6f }, {  6.6f, 0.0f, -0.6f }
        };
        for (int i = 0; i < 6; ++i) {
            SceneObject o;
            o.meshIdx = mColumn;
            o.mat = MakeStoneMat({ 0.64f, 0.61f, 0.56f }, 0.56f, 0.8f + i * 0.7f);
            o.world = Mat4::Translate(colPositions[i]) * Mat4::RotateY(i * 0.6f);
            AddObject(o);
        }

        // 6. 3 Carved Basalt / Bas-Relief Monolith Slabs (showcase Normal Maps #2, Roughness #3, SSAO #4)
        const Vec3 monoPos[3] = { { -3.55f, 1.45f, -2.5f }, { 3.55f, 1.45f, -2.5f }, { 0.0f, 1.75f, -9.2f } };
        const Vec3 monoScale[3] = { { 1.15f, 2.9f, 0.42f }, { 1.15f, 2.9f, 0.42f }, { 2.6f, 3.5f, 0.55f } };
        const float monoYaw[3]  = { 0.42f, -0.42f, 0.0f };
        for (int i = 0; i < 3; ++i) {
            SceneObject o;
            o.meshIdx = mBox;
            o.mat.baseColor = (i == 2) ? Vec3(0.32f, 0.34f, 0.38f) : Vec3(0.38f, 0.37f, 0.36f);
            o.mat.metallic = 0.0f;
            o.mat.baseRoughness = 0.58f;
            o.mat.texSet = 2; // Basalt organic relief normal/roughness map!
            o.mat.uvScale = 0.85f;
            o.mat.noiseMix = 0.85f;
            o.mat.noiseShift = 5.1f + i * 1.9f;
            o.world = Mat4::Translate(monoPos[i]) * Mat4::RotateY(monoYaw[i]) * Mat4::Scale(monoScale[i]);
            AddObject(o);
            // Stepped base under each monolith for crisp SSAO corners
            AddBoxObj({ monoPos[i].x, 0.14f, monoPos[i].z }, { monoScale[i].x + 0.45f, 0.28f, monoScale[i].z + 0.45f },
                      MakeStoneMat({ 0.46f, 0.45f, 0.43f }, 0.55f, 4.0f + i), false, monoYaw[i]);
        }

        // 7. Five PBR Calibration Material Spheres in foreground arc (Chrome, Hammered Gold, Basalt, Ceramic, Brushed Copper)
        struct PBRDemo { Vec3 pos; Vec3 col; float met; float rough; int tex; float noise; };
        const PBRDemo demos[5] = {
            { { -3.1f, 0.88f, 3.3f }, { 0.94f, 0.95f, 0.97f }, 1.00f, 0.06f, 1, 0.15f }, // Mirror Chrome (IBL showcase)
            { { -1.55f, 0.88f, 3.7f }, { 0.95f, 0.74f, 0.30f }, 1.00f, 0.22f, 1, 0.10f }, // Hammered Gold (Metal Normal + Roughness)
            { {  0.0f, 0.88f, 3.85f }, { 0.46f, 0.44f, 0.42f }, 0.00f, 0.55f, 0, 1.00f }, // Procedural Marble/Stone
            { {  1.55f, 0.88f, 3.7f }, { 0.14f, 0.42f, 0.58f }, 0.00f, 0.09f, 2, 0.25f }, // Wet Glazed Ceramic
            { {  3.1f, 0.88f, 3.3f }, { 0.92f, 0.52f, 0.34f }, 0.96f, 0.26f, 1, 0.12f }  // Brushed Copper
        };
        for (int i = 0; i < 5; ++i) {
            // Plinth under sphere
            AddBoxObj({ demos[i].pos.x, 0.20f, demos[i].pos.z }, { 0.78f, 0.40f, 0.78f },
                      MakeStoneMat({ 0.45f, 0.44f, 0.42f }, 0.55f, 6.0f + i));
            SceneObject o;
            o.meshIdx = mSphere;
            o.mat.baseColor = demos[i].col;
            o.mat.metallic = demos[i].met;
            o.mat.baseRoughness = demos[i].rough;
            o.mat.texSet = demos[i].tex;
            o.mat.uvScale = 1.6f;
            o.mat.noiseMix = demos[i].noise;
            o.mat.noiseShift = 8.0f + i * 1.3f;
            o.world = Mat4::Translate(demos[i].pos) * Mat4::Scale(0.48f, 0.48f, 0.48f);
            AddObject(o);
        }

        // 8. Kinetic Motion Blur Sculptures (#11): Swinging Bronze Pendulum (Left) + Counter-Rotating Gyroscope (Right)
        // Left Pendulum Stand + Swinging Arm + Heavy Golden Bob
        AddBoxObj({ -4.1f, 2.55f, -0.5f }, { 0.24f, 5.1f, 0.24f }, MakeMetalMat({ 0.28f, 0.26f, 0.25f }, 0.35f));
        AddBoxObj({ -3.65f, 5.05f, -0.5f }, { 1.15f, 0.22f, 0.26f }, MakeMetalMat({ 0.28f, 0.26f, 0.25f }, 0.35f));
        {
            // Pendulum rod
            SceneObject rod;
            rod.meshIdx = mCylinder;
            rod.mat = MakeMetalMat({ 0.85f, 0.65f, 0.32f }, 0.22f);
            rod.basePos = { -3.25f, 4.95f, -0.5f }; // pivot
            rod.paramA = 2.65f; // length
            rod.anim = AnimKind::PendulumRod;
            AddObject(rod);

            // Pendulum heavy bob
            SceneObject bob;
            bob.meshIdx = mSphere;
            bob.mat = MakeMetalMat({ 0.96f, 0.72f, 0.26f }, 0.14f);
            bob.basePos = { -3.25f, 4.95f, -0.5f };
            bob.paramA = 2.65f;
            bob.anim = AnimKind::PendulumBob;
            AddObject(bob);
        }

        // Right Counter-Rotating Bronze Gyroscope (fast kinetic rotation showcases Motion Blur!)
        AddBoxObj({ 4.1f, 0.55f, -0.5f }, { 1.25f, 1.10f, 1.25f }, MakeStoneMat({ 0.48f, 0.46f, 0.44f }, 0.52f, 9.1f));
        {
            SceneObject outer;
            outer.meshIdx = mTorusOuter;
            outer.mat = MakeMetalMat({ 0.94f, 0.68f, 0.28f }, 0.18f);
            outer.basePos = { 4.1f, 2.65f, -0.5f };
            outer.anim = AnimKind::GyroOuter;
            AddObject(outer);

            SceneObject inner;
            inner.meshIdx = mTorusInner;
            inner.mat = MakeMetalMat({ 0.82f, 0.46f, 0.28f }, 0.22f);
            inner.basePos = { 4.1f, 2.65f, -0.5f };
            inner.anim = AnimKind::GyroInner;
            AddObject(inner);

            SceneObject core;
            core.meshIdx = mSphere;
            core.mat.baseColor = { 0.35f, 0.85f, 1.0f };
            core.mat.matType = 4; // Emissive HDR core
            core.mat.emissive = 4.5f;
            core.mat.baseRoughness = 0.15f;
            core.basePos = { 4.1f, 2.65f, -0.5f };
            core.anim = AnimKind::GyroCore;
            AddObject(core);
        }

        // 9. Two Stone Temple Fire Braziers (emit glowing sparks + warm point lights + volumetric glow!)
        const Vec3 bPos[2] = { { brazierPos0.x, 0.0f, brazierPos0.z }, { brazierPos1.x, 0.0f, brazierPos1.z } };
        for (int i = 0; i < 2; ++i) {
            // Stand column
            SceneObject stand;
            stand.meshIdx = mCylinder;
            stand.mat = MakeStoneMat({ 0.44f, 0.42f, 0.40f }, 0.62f, 11.0f + i);
            stand.world = Mat4::Translate(bPos[i].x, 0.65f, bPos[i].z) * Mat4::Scale(1.55f, 1.30f, 1.55f);
            AddObject(stand);

            // Stone bowl
            SceneObject bowl;
            bowl.meshIdx = mBrazierBowl;
            bowl.mat = MakeMetalMat({ 0.24f, 0.20f, 0.18f }, 0.42f);
            bowl.world = Mat4::Translate(bPos[i].x, 1.38f, bPos[i].z);
            AddObject(bowl);

            // Glowing coal/ember bed inside bowl
            SceneObject coal;
            coal.meshIdx = mSphere;
            coal.mat.baseColor = { 1.0f, 0.42f, 0.08f };
            coal.mat.matType = 4;
            coal.mat.emissive = 6.5f;
            coal.basePos = { bPos[i].x, 1.56f, bPos[i].z };
            coal.world = Mat4::Translate(coal.basePos) * Mat4::Scale(0.38f, 0.16f, 0.38f);
            coal.anim = AnimKind::BrazierGlow;
            coal.paramA = static_cast<float>(i) * 3.1f;
            AddObject(coal);
        }

        InitParticles();
    }

    int AddMesh(MeshData md) {
        meshes.push_back(std::move(md));
        return static_cast<int>(meshes.size()) - 1;
    }

    int AddObject(const SceneObject& o) {
        SceneObject copy = o;
        copy.prevWorld = copy.world;
        copy.normalMat = Mat4::NormalMatrix(copy.world);
        copy.initialized = false;
        objects.push_back(copy);
        return static_cast<int>(objects.size()) - 1;
    }

    int AddBoxObj(Vec3 pos, Vec3 scale, Material mat, bool castShadow = true, float yaw = 0.0f) {
        SceneObject o;
        o.meshIdx = mBox;
        o.mat = mat;
        o.mat.castShadow = castShadow;
        o.world = Mat4::Translate(pos) * Mat4::RotateY(yaw) * Mat4::Scale(scale);
        return AddObject(o);
    }

    static Material MakeStoneMat(Vec3 col, float rough, float shift) {
        Material m;
        m.baseColor = col;
        m.metallic = 0.0f;
        m.baseRoughness = rough;
        m.texSet = 0;
        m.uvScale = 1.0f;
        m.noiseMix = 0.72f;
        m.noiseShift = shift;
        return m;
    }

    static Material MakeMetalMat(Vec3 col, float rough) {
        Material m;
        m.baseColor = col;
        m.metallic = 0.96f;
        m.baseRoughness = rough;
        m.texSet = 1;
        m.uvScale = 1.4f;
        m.noiseMix = 0.22f;
        m.noiseShift = 0.5f;
        return m;
    }

    void ApplySSSMaterialPreset(int preset) {
        for (auto& o : objects) {
            if (o.anim == AnimKind::HeroSSSOrb) {
                if (preset == 0) { // Imperial Jade
                    o.mat.baseColor = { 0.16f, 0.68f, 0.46f };
                    o.mat.sssColor  = { 0.18f, 1.00f, 0.58f };
                    o.mat.baseRoughness = 0.12f;
                } else if (preset == 1) { // Warm Candle Wax
                    o.mat.baseColor = { 0.96f, 0.84f, 0.64f };
                    o.mat.sssColor  = { 1.00f, 0.64f, 0.24f };
                    o.mat.baseRoughness = 0.28f;
                } else if (preset == 2) { // Human Skin
                    o.mat.baseColor = { 0.86f, 0.62f, 0.52f };
                    o.mat.sssColor  = { 1.00f, 0.28f, 0.16f };
                    o.mat.baseRoughness = 0.36f;
                } else { // Molten Magma Crystal
                    o.mat.baseColor = { 0.28f, 0.08f, 0.06f };
                    o.mat.sssColor  = { 1.00f, 0.36f, 0.04f };
                    o.mat.baseRoughness = 0.22f;
                }
            }
        }
    }

    void InitParticles() {
        particles.resize(1200);
        std::mt19937 rng(42);
        std::uniform_real_distribution<float> u01(0.0f, 1.0f);
        for (size_t i = 0; i < particles.size(); ++i) {
            particles[i].isEmber = (i < 340);
            RespawnParticle(particles[i], u01, true);
        }
    }

    void RespawnParticle(Particle& p, std::uniform_real_distribution<float>& u01, bool randomAge = false) {
        static std::mt19937 sRng(1337);
        if (p.isEmber) {
            const Vec3& src = (u01(sRng) < 0.5f) ? brazierPos0 : brazierPos1;
            float ang = u01(sRng) * TWO_PI;
            float rad = std::sqrt(u01(sRng)) * 0.34f;
            p.pos = { src.x + std::cos(ang) * rad, src.y + 0.05f + u01(sRng) * 0.2f, src.z + std::sin(ang) * rad };
            p.vel = { (u01(sRng) - 0.5f) * 0.45f, 0.85f + u01(sRng) * 1.15f, (u01(sRng) - 0.5f) * 0.45f };
            p.color = { 1.0f, 0.38f + u01(sRng) * 0.45f, 0.06f + u01(sRng) * 0.12f };
            p.size = 0.032f + u01(sRng) * 0.048f;
            p.maxLife = 2.2f + u01(sRng) * 2.6f;
            p.alpha = 0.95f;
        } else {
            // Golden sunbeam dust motes & fireflies across courtyard
            float ang = u01(sRng) * TWO_PI;
            float rad = std::sqrt(u01(sRng)) * 10.5f;
            p.pos = { std::cos(ang) * rad, 0.35f + u01(sRng) * 5.6f, std::sin(ang) * rad - 1.2f };
            p.vel = { (u01(sRng) - 0.5f) * 0.28f, (u01(sRng) - 0.35f) * 0.16f, (u01(sRng) - 0.5f) * 0.28f };
            p.color = { 1.0f, 0.84f + u01(sRng) * 0.16f, 0.48f + u01(sRng) * 0.32f };
            p.size = 0.042f + u01(sRng) * 0.065f;
            p.maxLife = 6.0f + u01(sRng) * 6.0f;
            p.alpha = 0.62f;
        }
        p.life = randomAge ? (u01(sRng) * p.maxLife) : 0.0f;
        p.phase = u01(sRng) * TWO_PI;
    }

    void Update(float dt, float time, const EngineSettings& cfg) {
        if (cfg.paused) return;

        // Update all animated scene objects (preserving prevWorld for exact per-object Motion Blur!)
        for (auto& o : objects) {
            if (!o.initialized) {
                o.prevWorld = o.world;
                o.initialized = true;
            } else {
                o.prevWorld = o.world;
            }

            switch (o.anim) {
                case AnimKind::HeroSSSOrb: {
                    float yOff = std::sin(time * 1.15f) * 0.09f;
                    o.world = Mat4::Translate({ o.basePos.x, o.basePos.y + yOff, o.basePos.z }) *
                              Mat4::RotateY(time * 0.28f) *
                              Mat4::Scale(1.08f, 1.08f, 1.08f);
                    break;
                }
                case AnimKind::PendulumRod: {
                    float swing = std::sin(time * 2.55f) * 0.72f;
                    o.world = Mat4::Translate(o.basePos) *
                              Mat4::RotateZ(swing) *
                              Mat4::Translate({ 0.0f, -o.paramA * 0.5f, 0.0f }) *
                              Mat4::Scale(0.18f, o.paramA, 0.18f);
                    break;
                }
                case AnimKind::PendulumBob: {
                    float swing = std::sin(time * 2.55f) * 0.72f;
                    Mat4 xf = Mat4::Translate(o.basePos) *
                              Mat4::RotateZ(swing) *
                              Mat4::Translate({ 0.0f, -o.paramA, 0.0f }) *
                              Mat4::Scale(0.36f, 0.36f, 0.36f);
                    o.world = xf;
                    break;
                }
                case AnimKind::GyroOuter: {
                    o.world = Mat4::Translate(o.basePos) *
                              Mat4::RotateY(time * 2.35f) *
                              Mat4::RotateX(time * 1.15f + 0.4f);
                    break;
                }
                case AnimKind::GyroInner: {
                    o.world = Mat4::Translate(o.basePos) *
                              Mat4::RotateZ(-time * 3.45f) *
                              Mat4::RotateY(time * 2.90f);
                    break;
                }
                case AnimKind::GyroCore: {
                    float s = 0.24f + std::sin(time * 4.2f) * 0.025f;
                    o.world = Mat4::Translate(o.basePos) * Mat4::Scale(s, s, s);
                    break;
                }
                case AnimKind::BrazierGlow: {
                    float pulse = 1.0f + 0.12f * std::sin(time * 7.5f + o.paramA);
                    o.world = Mat4::Translate(o.basePos) * Mat4::Scale(0.38f * pulse, 0.16f * pulse, 0.38f * pulse);
                    break;
                }
                default: break;
            }
            o.normalMat = Mat4::NormalMatrix(o.world);
        }

        // Update particles with curl-like swirling turbulence
        if (cfg.enableParticles) {
            int activeCount = static_cast<int>(particles.size() * Clamp(cfg.particleDensity, 0.0f, 1.0f));
            static std::mt19937 sRng(9001);
            std::uniform_real_distribution<float> u01(0.0f, 1.0f);
            for (int i = 0; i < activeCount; ++i) {
                Particle& p = particles[i];
                p.life += dt;
                if (p.life >= p.maxLife) {
                    RespawnParticle(p, u01, false);
                    continue;
                }
                // Swirling procedural turbulence field
                float tx = std::sin(p.pos.y * 0.7f + time * 1.1f + p.phase) * (p.isEmber ? 0.75f : 0.24f);
                float tz = std::cos(p.pos.x * 0.7f + time * 0.9f + p.phase) * (p.isEmber ? 0.75f : 0.24f);
                p.pos.x += (p.vel.x + tx) * dt;
                p.pos.y += p.vel.y * dt;
                p.pos.z += (p.vel.z + tz) * dt;
                if (p.isEmber) {
                    p.vel.y *= (1.0f - dt * 0.18f);
                }
            }
        }
    }
};
// ===FILE:src/ui.hpp===
#pragma once
#define NOMINMAX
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
// ===FILE:src/engine.hpp===
#pragma once
#define NOMINMAX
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
        d3dCompile_ = reinterpret_cast<D3DCompileFn>(GetProcAddress(hD3DC, "D3DCompile"));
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
// ===FILE:src/main.cpp===
#define NOMINMAX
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
