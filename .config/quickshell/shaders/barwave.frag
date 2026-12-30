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
    vec4 idleColor;
    vec4 bandsA;
    vec4 bandsB;
    float signal;
    float phase;
    float lightMode;
    float waveScale;
};

float getBand(float idx) {
    if (idx < 0.5) return bandsA.x;
    if (idx < 1.5) return bandsA.y;
    if (idx < 2.5) return bandsA.z;
    if (idx < 3.5) return bandsA.w;
    if (idx < 4.5) return bandsB.x;
    if (idx < 5.5) return bandsB.y;
    if (idx < 6.5) return bandsB.z;
    return bandsB.w;
}

// Smooth cubic interpolation across 8 live FFT spectrum points (100% float for GLSL 100es)
float sampleSpectrum(float u) {
    float x = clamp(u, 0.0, 1.0) * 7.0;
    float i0 = floor(x);
    float i1 = min(7.0, i0 + 1.0);
    float f = fract(x);
    float s = f * f * (3.0 - 2.0 * f);
    return mix(getBand(i0), getBand(i1), s);
}

vec3 gradientColor(float u) {
    float t = clamp(u, 0.0, 1.0);
    if (t < 0.5) {
        return mix(color3.rgb, color2.rgb, t * 2.0);
    }
    return mix(color2.rgb, color1.rgb, (t - 0.5) * 2.0);
}

void main() {
    vec2 px = qt_TexCoord0 * size;
    float padX = 2.0;
    float usableW = max(1.0, size.x - padX * 2.0);
    float u = (px.x - padX) / usableW;
    if (u < -0.02 || u > 1.02) {
        fragColor = vec4(0.0);
        return;
    }

    float centerY = size.y * 0.5;
    float dy = abs(px.y - centerY);
    float sig = clamp(signal, 0.0, 1.0);
    float lm = clamp(lightMode, 0.0, 1.0);

    // Smooth capsule taper at left and right ends
    float env = smoothstep(0.0, 0.16, u) * smoothstep(1.0, 0.84, u);
    float scale = clamp(waveScale, 0.25, 1.5);
    float maxHalfH = min(size.y * 0.48, max(2.0, size.y * 0.40 * scale));

    // Live FFT curve + subtle flowing harmonic modulation so it feels liquid rather than static
    float spec1 = pow(clamp(sampleSpectrum(u), 0.0, 1.0), 0.82);
    float spec2 = pow(clamp(sampleSpectrum(clamp(u + 0.06 * sin(phase * 0.6), 0.0, 1.0)), 0.0, 1.0), 0.85);

    float flow1 = 0.82 + 0.18 * sin(u * 9.5 - phase * 2.2);
    float flow2 = 0.78 + 0.22 * sin(u * 13.0 + phase * 2.8 + 1.4);

    float hOuter = maxHalfH * (0.14 + 0.86 * spec1) * flow1 * env * sig;
    float hInner = maxHalfH * (0.10 + 0.72 * spec2) * flow2 * env * sig;

    vec3 grad1 = gradientColor(u);
    vec3 grad2 = gradientColor(clamp(u * 0.85 + 0.12, 0.0, 1.0));

    // Layer 1: translucent outer liquid ribbon (mirrored around centerY)
    float outerMask = (1.0 - smoothstep(hOuter - 0.9, hOuter + 0.7, dy)) * step(0.2, hOuter);
    float aOuter = outerMask * mix(0.46, 0.42, lm) * sig;
    vec3 outRgb = grad1 * aOuter;
    float outAlpha = aOuter;

    // Layer 2: brighter inner core ribbon
    float innerMask = (1.0 - smoothstep(hInner - 0.85, hInner + 0.65, dy)) * step(0.2, hInner);
    float aInner = innerMask * mix(0.84, 0.78, lm) * sig;
    vec3 innerCol = mix(grad2, min(vec3(1.0), grad2 + vec3(0.18 * (1.0 - lm))), 0.35);
    outRgb = innerCol * aInner + outRgb * (1.0 - aInner);
    outAlpha = aInner + outAlpha * (1.0 - aInner);

    // Layer 3: sleek center filament (visible as calm thread when idle, crisp spine when active)
    float lineHalf = mix(0.85, 0.95, sig);
    float lineMask = (1.0 - smoothstep(lineHalf - 0.35, lineHalf + 0.55, dy))
                   * smoothstep(0.0, 0.06, u) * smoothstep(1.0, 0.94, u);
    vec3 lineCol = mix(idleColor.rgb, mix(grad1, vec3(1.0), 0.30 * (1.0 - lm)), sig);
    float lineA = lineMask * mix(idleColor.a, 0.92, sig);

    outRgb = lineCol * lineA + outRgb * (1.0 - lineA);
    outAlpha = lineA + outAlpha * (1.0 - lineA);

    fragColor = vec4(outRgb, outAlpha) * qt_Opacity;
}
