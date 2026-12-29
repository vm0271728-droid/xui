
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