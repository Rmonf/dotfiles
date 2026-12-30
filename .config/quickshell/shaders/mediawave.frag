#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 color1;
    vec4 color2;
    vec4 color3;
    float progress;
    float phase;
    float amplitude;
    float energyLow;
    float energyMid;
    float energyHigh;
    float thumbGlow;
    float lightMode;
    float maxWaveHeight;
};

// Smooth layered silk-wave ribbon rising cleanly above the 6px track
float ribbonAlpha(float distAboveBase, float h) {
    if (h <= 0.25 || distAboveBase < -1.0 || distAboveBase > h + 1.5)
        return 0.0;
    float topEdge = 1.0 - smoothstep(h - 1.15, h + 0.65, distAboveBase);
    float bottomEdge = smoothstep(-0.8, 0.85, distAboveBase);
    float body = mix(0.55, 1.0, clamp(distAboveBase / max(h, 1.0), 0.0, 1.0));
    return topEdge * bottomEdge * body;
}

void main() {
    // ShaderEffect is expanded by 16px bleed on all 4 sides so thumb glow never clips
    // against layout bounds without displacing surrounding UI.
    const float bleed = 16.0;
    vec2 px = qt_TexCoord0 * size - vec2(bleed, bleed);
    vec2 localSize = max(vec2(1.0), size - vec2(bleed * 2.0));

    float padX = 10.0;
    float trackStart = padX;
    float trackEnd = max(trackStart + 1.0, localSize.x - padX);
    float trackLen = trackEnd - trackStart;
    float clampedProg = clamp(progress, 0.0, 1.0);
    float progX = trackStart + trackLen * clampedProg;
    float baseY = localSize.y - 11.0;
    float lm = clamp(lightMode, 0.0, 1.0);

    vec3 outRgb = vec3(0.0);
    float outAlpha = 0.0;

    // --- 1. Silk waves rising smoothly above the 6px rounded track ---
    float playedLen = max(0.0, progX - trackStart);
    float amp = clamp(amplitude, 0.0, 1.0);
    // Anchor wave base right inside the upper half of the 6px track (baseY - 1.5)
    float waveBaseY = baseY - 1.5;

    if (playedLen > 6.0 && amp > 0.002 && px.x >= trackStart && px.x <= progX) {
        float u = clamp((px.x - trackStart) / playedLen, 0.0, 1.0);

        float edgeEnv = smoothstep(0.0, 0.22, u) * smoothstep(1.0, 0.78, u);
        float lenScale = smoothstep(8.0, 68.0, playedLen);
        float maxH = min(max(6.0, maxWaveHeight), max(6.0, waveBaseY - 4.0)) * amp * lenScale * edgeEnv;

        float distAbove = waveBaseY - px.y;

        float w1 = 0.54 + 0.46 * sin(u * 5.2 - phase * 1.05 + 0.35);
        float w1b = 0.52 + 0.48 * sin(u * 8.8 - phase * 0.60 + 1.70);
        float h1 = maxH * (0.58 + 0.42 * clamp(energyLow, 0.0, 1.0)) * mix(w1, w1b, 0.24);

        float w2 = 0.52 + 0.48 * sin(u * 7.0 + phase * 1.35 + 2.15);
        float w2b = 0.50 + 0.50 * sin(u * 11.2 - phase * 0.95 + 0.80);
        float h2 = maxH * (0.52 + 0.44 * clamp(energyMid, 0.0, 1.0)) * mix(w2, w2b, 0.26);

        float w3 = 0.50 + 0.50 * sin(u * 9.0 - phase * 1.65 + 4.10);
        float h3 = maxH * (0.44 + 0.42 * clamp(energyHigh, 0.0, 1.0)) * w3;

        float a1 = ribbonAlpha(distAbove, h1) * mix(0.76, 0.72, lm);
        float a2 = ribbonAlpha(distAbove, h2) * mix(0.72, 0.68, lm);
        float a3 = ribbonAlpha(distAbove, h3) * mix(0.68, 0.64, lm);

        vec3 wRgb = color1.rgb * a1;
        float wA = a1;

        float overlap12 = wA * a2;
        vec3 blend2 = mix(color2.rgb, min(vec3(1.0), color1.rgb * 0.45 + color2.rgb * 0.85 + vec3(0.14 * (1.0 - lm))), overlap12 * 0.60);
        wRgb = blend2 * a2 + wRgb * (1.0 - a2);
        wA = a2 + wA * (1.0 - a2);

        float overlap3 = wA * a3;
        vec3 blend3 = mix(color3.rgb, min(vec3(1.0), color3.rgb * 0.85 + vec3(0.20 * (1.0 - lm))), overlap3 * 0.50);
        wRgb = blend3 * a3 + wRgb * (1.0 - a3);
        wA = a3 + wA * (1.0 - a3);

        outRgb = wRgb;
        outAlpha = wA;
    }

    // --- 2. Optional restrained circular halo behind thumb (fades to exact 0.0 within 22px, well inside 26px+ bleed) ---
    if (thumbGlow > 0.005) {
        float td = length(px - vec2(progX, baseY));
        float radial = 1.0 - smoothstep(5.0, 22.0, td);
        float halo = radial * radial * thumbGlow * mix(0.42, 0.28, lm);
        vec3 spotCol = mix(color1.rgb, color2.rgb, clampedProg);
        vec3 haloRgb = spotCol * halo;
        outRgb = haloRgb + outRgb * (1.0 - halo);
        outAlpha = clamp(halo + outAlpha * (1.0 - halo), 0.0, 1.0);
    }

    fragColor = vec4(outRgb, outAlpha) * qt_Opacity;
}
