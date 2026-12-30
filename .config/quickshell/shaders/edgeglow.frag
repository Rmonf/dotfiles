#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;
    vec4 colorStart;
    vec4 colorEnd;
    float lineThickness;
    float glowStrength;
    float lightMode;
};

void main() {
    vec2 uv = clamp(qt_TexCoord0, 0.0, 1.0);

    // Smooth horizontal gradient across the active spectrum pair
    vec3 col = mix(colorStart.rgb, colorEnd.rgb, smoothstep(0.08, 0.92, uv.x));

    // Seamless horizontal feathering (0.0 at both left/right ends, zero hard cutoffs)
    float hxLine = smoothstep(0.0, 0.20, uv.x) * smoothstep(1.0, 0.80, uv.x);
    float hxGlow = pow(sin(3.14159265 * uv.x), 1.65);

    // Vertical distance from the bottom edge in pixels
    float h = max(size.y, 1.0);
    float distBottom = (1.0 - uv.y) * h;

    // Crisp anti-aliased bottom rim line
    float line = (1.0 - smoothstep(lineThickness - 0.65, lineThickness + 0.55, distBottom)) * hxLine;

    // Organic upward light-bleed tapering cleanly to 0.0 at the top edge
    float vNorm = clamp(1.0 - distBottom / h, 0.0, 1.0);
    float bloom = pow(vNorm, 2.5) * hxGlow * glowStrength;

    // Subtle specular core in the rim line
    vec3 finalCol = mix(col, vec3(1.0), line * (lightMode > 0.5 ? 0.12 : 0.20));

    float alpha = clamp(line * 0.95 + bloom, 0.0, 1.0) * qt_Opacity;
    fragColor = vec4(finalCol * alpha, alpha);
}
