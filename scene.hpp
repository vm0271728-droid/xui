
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