#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec2 pointerPos;
    vec4 tintColor;
    vec4 accentColor;
    float cornerRadius;
    float bevelWidth;
    float tintAlpha;
    float specularStrength;
    float dispersion;
    float pointerActive;
    float shadowSpread;
    float elevated;
    float rimThickness;
    float pointerGlow;
    float lightMode;
    float attachTop;
};

// Fast squircle rounded-box SDF (zero pow() calls in flat interior / straight edges)
float sdSquircleBox(vec2 p, vec2 halfSize, float r) {
    float cr = min(r, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - halfSize + vec2(cr);
    if (q.x <= 0.0 && q.y <= 0.0) {
        return max(q.x, q.y) - cr;
    }
    vec2 m = max(q, 0.0);
    if (m.x <= 0.0) return m.y - cr;
    if (m.y <= 0.0) return m.x - cr;
    float pExp = 2.65;
    float cornerDist = pow(pow(m.x, pExp) + pow(m.y, pExp), 1.0 / pExp);
    return cornerDist - cr;
}

// Single-pass squircle SDF + exact analytical normal (1 evaluation instead of 5)
vec3 sdSquircleBoxWithNormal(vec2 p, vec2 halfSize, float r) {
    float cr = min(r, min(halfSize.x, halfSize.y));
    vec2 s = vec2(p.x >= 0.0 ? 1.0 : -1.0, p.y >= 0.0 ? 1.0 : -1.0);
    vec2 q = abs(p) - halfSize + vec2(cr);

    if (q.x <= 0.0 && q.y <= 0.0) {
        float d = max(q.x, q.y) - cr;
        float diagBlend = smoothstep(-0.75, 0.75, q.x - q.y);
        vec2 g = vec2(s.x * diagBlend, s.y * (1.0 - diagBlend));
        float len = length(g);
        vec2 n = len > 0.0001 ? (g / len) : vec2(0.0, -1.0);
        return vec3(d, n);
    }

    vec2 m = max(q, 0.0);
    if (m.x <= 0.0001) {
        return vec3(m.y - cr, 0.0, s.y);
    }
    if (m.y <= 0.0001) {
        return vec3(m.x - cr, s.x, 0.0);
    }

    float pExp = 2.65;
    float mxp = pow(m.x, pExp);
    float myp = pow(m.y, pExp);
    float d = pow(mxp + myp, 1.0 / pExp) - cr;
    // Analytical gradient of (mx^p + my^p)^(1/p) is proportional to (s.x * mx^(p-1), s.y * my^(p-1))
    vec2 g = vec2(s.x * (mxp / m.x), s.y * (myp / m.y));
    float len = length(g);
    vec2 n = len > 0.0001 ? (g / len) : vec2(0.0, -1.0);
    return vec3(d, n);
}

void main() {
    vec2 px = qt_TexCoord0 * size;
    bool attached = attachTop > 0.5;
    float pad = shadowSpread;

    vec2 boxMin = attached ? vec2(pad, -500.0) : vec2(pad, pad);
    vec2 boxMax = vec2(size.x - pad, size.y - pad);
    vec2 center = (boxMin + boxMax) * 0.5;
    vec2 p = px - center;
    vec2 halfSize = max(vec2(2.0), (boxMax - boxMin) * 0.5);
    float effRadius = attached
        ? min(cornerRadius, max(0.0, size.y - pad))
        : cornerRadius;

    vec3 sdfN = sdSquircleBoxWithNormal(p, halfSize, effRadius);
    float d = sdfN.x;
    float inside = 1.0 - smoothstep(-0.5, 0.5, d);

    // Soft ambient contact shadow: smoothly tapered to 0 before surface bounds
    // and capped well below Hyprland ignore_alpha (0.095) so blur never bleeds
    float shadowAlpha = 0.0;
    if (shadowSpread > 0.5 && inside < 0.999) {
        float yShift = shadowSpread * 0.16;
        vec2 shadowP = p - vec2(0.0, yShift);
        float sd = sdSquircleBox(shadowP, halfSize, effRadius);
        float sideMin = min(px.x, size.x - px.x);
        float edgeMargin = attached
            ? min(sideMin, size.y - px.y)
            : min(sideMin, min(px.y, size.y - px.y));
        float boxFade = smoothstep(0.0, max(1.5, shadowSpread * 0.38), edgeMargin);
        float shadowFalloff = exp(-max(sd, 0.0) / max(1.8, shadowSpread * 0.34)) * boxFade;
        float maxShadowAlpha = mix(0.048, 0.064, max(elevated, lightMode * 0.6));
        shadowAlpha = clamp(shadowFalloff * maxShadowAlpha, 0.0, 0.065);
    }

    if (inside <= 0.001) {
        fragColor = vec4(0.0, 0.0, 0.0, shadowAlpha) * qt_Opacity;
        return;
    }

    float edgeDist = max(0.0, -d);
    float bw = max(4.0, bevelWidth);
    float lm = clamp(lightMode, 0.0, 1.0);
    float pg = clamp(pointerGlow, 0.0, 1.5);
    float ptrWeight = pointerActive * pg;

    // Glass interior body (shared by both interior fast-path and rim path)
    float verticalGrad = clamp(1.0 - (qt_TexCoord0.y * 0.85), 0.0, 1.0);
    float baseAlpha = clamp(tintAlpha + elevated * mix(0.03, 0.01, lm), 0.10, 0.90);
    vec3 bodyRgb = mix(tintColor.rgb, min(vec3(1.0), tintColor.rgb + vec3(mix(0.06, 0.04, lm))), verticalGrad * 0.30);

    // Fast-path for flat interior pixels: rim, chromatic dispersion, undercut & caustics are ~0
    float rimCutoff = max(16.0, bw * 2.6);
    if (edgeDist > rimCutoff && inside >= 0.999) {
        vec3 glassPremul = bodyRgb * baseAlpha;
        if (ptrWeight <= 0.001) {
            fragColor = vec4(glassPremul, baseAlpha) * qt_Opacity;
            return;
        }
        float pointerDist = length(pointerPos - px);
        float pointerRadius = max(90.0, min(halfSize.x, halfSize.y) * mix(0.95, 1.15, lm));
        float pointerProximity = exp(-pointerDist / pointerRadius) * ptrWeight;
        float pointerCore = exp(-pointerDist / 110.0) * ptrWeight;
        vec3 pointerColor = mix(vec3(1.0), mix(vec3(1.0), accentColor.rgb * 0.65 + vec3(0.55), 0.42), lm);
        float pointerInteriorSheen = (pointerProximity * mix(0.065, 0.22, lm) + pointerCore * 0.18 * lm) * 0.75;
        float specAlpha = clamp(pointerInteriorSheen * mix(1.0, 0.85, lm), 0.0, 0.96);
        vec3 finalRgb = pointerColor * pointerInteriorSheen + glassPremul * (1.0 - specAlpha);
        float finalAlpha = clamp(specAlpha + baseAlpha * (1.0 - specAlpha), 0.0, 1.0);
        fragColor = vec4(finalRgb, finalAlpha) * qt_Opacity;
        return;
    }

    float bevelT = clamp(edgeDist / bw, 0.0, 1.0);
    float rt = clamp(rimThickness, 0.35, 1.8);
    vec2 n2 = sdfN.yz;

    // --- 1. Anisotropic Apple Liquid Glass directional lighting ---
    vec2 light1 = vec2(-0.6815, -0.7318);
    vec2 light2 = vec2(0.7021, 0.7121);

    float lobe1 = pow(max(dot(n2, light1), 0.0), 2.3);
    float lobe2 = pow(max(dot(n2, light2), 0.0), 3.1) * 0.56;
    float topMeniscus = pow(max(-n2.y, 0.0), 4.0) * 0.16;

    // Interactive pointer-reactive specular reflection (scaled by pointerGlow)
    float pointerProximity = 0.0;
    float pointerCore = 0.0;
    float pointerLobe = 0.0;
    if (ptrWeight > 0.001) {
        vec2 toPointer = pointerPos - px;
        float pointerDist = length(toPointer);
        float pointerRadius = max(90.0, min(halfSize.x, halfSize.y) * mix(0.95, 1.15, lm));
        pointerProximity = exp(-pointerDist / pointerRadius) * ptrWeight;
        pointerCore = exp(-pointerDist / 110.0) * ptrWeight;
        vec2 pointerDir = pointerDist > 0.001 ? toPointer / pointerDist : vec2(0.0, -1.0);
        pointerLobe = (0.35 + 0.65 * pow(max(dot(n2, pointerDir), 0.0), 1.6)) * pointerProximity * mix(0.75, 1.35, lm);
    }

    float dirLight = clamp(0.045 + lobe1 + lobe2 + topMeniscus + pointerLobe, 0.0, mix(1.65, 2.15, lm));

    // --- 2. Curved specular rim + real multi-pixel chromatic dispersion ---
    float disp = clamp(dispersion, 0.0, 1.0);
    float spread = disp * (1.75 + rt * 1.15);
    float rimCenter = 0.85 * rt + spread * 0.45;
    float rimSigma = 1.20 * rt + disp * 0.45;
    float invSigma = 1.0 / rimSigma;

    float dR = (edgeDist - max(0.25, rimCenter - spread * 0.65)) * invSigma;
    float dG = (edgeDist - rimCenter) * invSigma;
    float dB = (edgeDist - (rimCenter + spread * 0.85)) * (invSigma / 1.15);
    float rimR = exp(-(dR * dR));
    float rimG = exp(-(dG * dG));
    float rimB = exp(-(dB * dB));

    // Subtle angular prism iridescence concentrated inside the lit bevel lens
    float bevelAngle = atan(n2.y, n2.x);
    float prismPhase = bevelAngle * 2.0 + (edgeDist / bw) * 4.2;
    vec3 prismSpectrum = 0.55 + 0.45 * cos(prismPhase + vec3(0.0, 2.094, 4.188));

    vec3 rawSplit = vec3(rimR, rimG, rimB);
    vec3 dispersedRim = mix(vec3(rimG), mix(rawSplit, rawSplit * (0.65 + 0.65 * prismSpectrum), 0.55), disp);
    float rimPeak = mix(rimG, max(rimR, max(rimG, rimB)), disp);

    float innerBand = exp(-edgeDist / max(3.5, bw * 0.42)) * (1.0 - smoothstep(0.0, 1.2, edgeDist) * 0.12);
    float du = (edgeDist - 2.6) * (1.0 / 2.2);
    float lensUndercut = exp(-(du * du)) * (1.0 - clamp(lobe1 + lobe2, 0.0, 1.0)) * mix(0.12, 0.0, lm);

    // --- 3. Composite glass interior + specular bevel + pointer sheen ---
    vec3 baseLensTint = mix(vec3(1.0), accentColor.rgb * mix(1.15, 0.90, lm) + vec3(0.25), mix(0.32, 0.36, lm));
    vec3 lensTint = mix(baseLensTint, mix(baseLensTint, prismSpectrum * 1.15, 0.72), disp);
    float causticAmount = innerBand * (0.05 + (0.15 + 0.14 * disp) * dirLight) * specularStrength * mix(1.0, 1.10, lm);

    vec3 pointerColor = mix(vec3(1.0), mix(vec3(1.0), accentColor.rgb * 0.65 + vec3(0.55), 0.42), lm);
    float pointerInteriorSheen = (pointerProximity * mix(0.065, 0.22, lm) + pointerCore * 0.18 * lm) * (1.0 - bevelT * 0.25);

    vec3 glassPremul = max(vec3(0.0), bodyRgb * baseAlpha - vec3(lensUndercut * 0.35));

    vec3 specTint = mix(vec3(1.0), lensTint, lobe2 * mix(0.65, 0.45, lm));
    vec3 specRgb = dispersedRim * dirLight * specularStrength * mix(0.88, 1.25, lm) * specTint
                 + lensTint * causticAmount
                 + pointerColor * pointerInteriorSheen;

    float specAlpha = clamp(
        (rimPeak * dirLight * specularStrength * mix(0.72, 0.94, lm))
        + causticAmount * 0.72
        + pointerInteriorSheen * mix(1.0, 0.85, lm),
        0.0, 0.96
    );

    vec3 finalRgb = specRgb + glassPremul * (1.0 - specAlpha);
    float finalAlpha = clamp(specAlpha + baseAlpha * (1.0 - specAlpha), 0.0, 1.0);

    float glassAlpha = finalAlpha * inside;
    float outerShadow = shadowAlpha * (1.0 - inside);
    float outAlpha = glassAlpha + outerShadow * (1.0 - glassAlpha);
    fragColor = vec4(finalRgb * inside, outAlpha) * qt_Opacity;
}
