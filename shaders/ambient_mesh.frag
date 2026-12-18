#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 colorPrimary;
    vec4 colorSecondary;
    vec4 colorAccent;
    vec4 colorBase;
    float uTime;
    float uEnergy;
    float uPlaying;
    float uLightMode;
};

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void main() {
    vec2 uv = qt_TexCoord0;
    float t = uTime * (0.14 + uPlaying * 0.14);

    // Liquid organic domain warping for silky mesh diffusion
    vec2 warp1 = vec2(sin(uv.y * 3.8 + t * 1.1), cos(uv.x * 3.5 - t * 0.85));
    vec2 warp2 = vec2(cos((uv.x + uv.y) * 5.2 - t * 0.65), sin((uv.x - uv.y) * 4.8 + t * 0.72));
    vec2 wuv = uv + 0.085 * warp1 + 0.032 * warp2;

    vec2 p1 = vec2(0.26 + 0.15 * sin(t * 0.80), 0.34 + 0.13 * cos(t * 0.60));
    vec2 p2 = vec2(0.75 + 0.14 * cos(t * 0.70), 0.62 + 0.15 * sin(t * 0.90));
    vec2 p3 = vec2(0.45 + 0.19 * sin(t * 0.50 + 1.7), 0.78 + 0.11 * cos(t * 0.75));
    vec2 p4 = vec2(0.72 + 0.13 * cos(t * 0.45 + 2.5), 0.22 + 0.12 * sin(t * 0.65));

    float d1 = exp(-dot(wuv - p1, wuv - p1) * (2.35 - 0.55 * uEnergy));
    float d2 = exp(-dot(wuv - p2, wuv - p2) * (2.55 - 0.45 * uEnergy));
    float d3 = exp(-dot(wuv - p3, wuv - p3) * 2.85);
    float d4 = exp(-dot(wuv - p4, wuv - p4) * 3.10);

    float energyBoost = 0.74 + 0.44 * uEnergy + 0.14 * uPlaying;
    vec3 col;

    if (uLightMode >= 0.5) {
        vec3 lightBase = mix(vec3(0.955, 0.945, 0.922), colorBase.rgb, 0.35);
        col = lightBase;
        col = mix(col, colorPrimary.rgb, clamp(d1 * (0.20 * energyBoost), 0.0, 0.34));
        col = mix(col, colorSecondary.rgb, clamp(d2 * (0.18 * energyBoost), 0.0, 0.30));
        col = mix(col, colorAccent.rgb, clamp(d3 * (0.14 * energyBoost), 0.0, 0.26));
        col += vec3(0.03) * d4;
    } else {
        vec3 baseCol = mix(vec3(0.026, 0.032, 0.052), colorBase.rgb, 0.45);
        col = baseCol;
        col += colorPrimary.rgb * d1 * (0.44 * energyBoost);
        col += colorSecondary.rgb * d2 * (0.38 * energyBoost);
        col += colorAccent.rgb * d3 * (0.30 * energyBoost);
        col += mix(colorPrimary.rgb, colorAccent.rgb, 0.5) * d4 * (0.25 * energyBoost);

        float distCenter = length(uv - vec2(0.5, 0.48));
        float vignette = smoothstep(0.98, 0.16, distCenter);
        col *= (0.50 + 0.50 * vignette);
    }

    float grain = (hash12(gl_FragCoord.xy + fract(uTime) * 37.0) - 0.5) * 0.014;
    col = clamp(col + grain, 0.0, 1.0);

    fragColor = vec4(col * qt_Opacity, qt_Opacity);
}
