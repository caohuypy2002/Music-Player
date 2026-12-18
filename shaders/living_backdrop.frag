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
    float uHasArt;
    float uArtMode;
    float uAspect;
};

layout(binding = 1) uniform sampler2D srcArtwork;

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 rotate2d(vec2 p, float a) {
    float c = cos(a);
    float s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 sampleMirrorLod(vec2 uv, float lod) {
    vec2 suv = 1.0 - abs(fract(uv * 0.5) * 2.0 - 1.0);
    return textureLod(srcArtwork, clamp(suv, 0.015, 0.985), lod).rgb;
}

vec3 gradeColor(vec3 col, float sat, float contrast, float brightness) {
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    vec3 saturated = mix(vec3(luma), col, sat);
    vec3 contrasted = (saturated - 0.5) * contrast + 0.5;
    return clamp(contrasted * brightness, 0.0, 1.0);
}

// 12-tap Golden-Angle Vogel Disk Optical Bokeh + Lens Highlight Bloom
vec3 sampleOpticalBokeh(vec2 centerUv, float radius, float lod) {
    const float GOLDEN_ANGLE = 2.39996323;
    vec3 sumCol = vec3(0.0);
    float sumW = 0.0;
    vec3 bloomCol = vec3(0.0);
    float bloomW = 0.0;

    for (int i = 0; i < 12; ++i) {
        float fi = float(i);
        float r = sqrt((fi + 0.5) / 12.0) * radius;
        float theta = fi * GOLDEN_ANGLE;
        vec2 off = vec2(cos(theta), sin(theta)) * r;
        vec3 s = sampleMirrorLod(centerUv + off, lod);
        float luma = dot(s, vec3(0.2126, 0.7152, 0.0722));
        float w = 1.0 - 0.35 * (r / max(radius, 0.0001));
        float bw = pow(max(luma, 0.05), 2.2) * w;
        sumCol += s * w;
        sumW += w;
        bloomCol += s * bw;
        bloomW += bw;
    }

    vec3 baseBokeh = sumCol / max(sumW, 0.0001);
    vec3 lensBloom = bloomCol / max(bloomW, 0.0001);
    return mix(baseBokeh, max(baseBokeh, lensBloom), 0.28);
}

vec3 computeStudioMesh(vec2 uv, float t) {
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
    return col;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float t = uTime * (0.14 + uPlaying * 0.14);

    vec2 aspectScale = vec2(max(1.0, uAspect), max(1.0, 1.0 / max(uAspect, 0.001)));
    float rot = uTime * (0.042 + 0.032 * uPlaying);
    float breathZoom = 1.36 + 0.03 * sin(uTime * 0.18);
    vec2 artUv = rotate2d((uv - 0.5) * aspectScale, rot) / breathZoom + 0.5;

    vec3 col;
    float distCenter = length(uv - vec2(0.5, 0.48));
    float studioVignette = mix(0.62, 1.0, smoothstep(1.08, 0.18, distCenter));
    vec3 warmPaper = mix(vec3(0.952, 0.942, 0.920), colorBase.rgb, 0.30);

    if (uHasArt < 0.5 || uArtMode < 0.5) {
        col = computeStudioMesh(uv, t);
    } else if (uArtMode < 1.5) {
        // Mode 1: Cinema Optical Bokeh Cover
        vec3 bokeh = sampleOpticalBokeh(artUv, 0.030, 1.35);
        vec3 cA = gradeColor(sampleMirrorLod(vec2(0.25, 0.28), 5.0), 1.35, 1.08, 0.95);
        vec3 cB = gradeColor(sampleMirrorLod(vec2(0.75, 0.72), 5.0), 1.35, 1.08, 0.95);

        float shaft1 = exp(-pow((uv.x * 0.85 + uv.y * 0.55 - (0.55 + 0.14 * sin(t * 0.75))) * 3.1, 2.0));
        float shaft2 = exp(-pow((uv.x * 0.60 - uv.y * 0.80 + (0.25 + 0.12 * cos(t * 0.62))) * 3.4, 2.0));
        vec3 shaftGlow = (cA * shaft1 + cB * shaft2) * (0.08 + 0.09 * uEnergy);

        if (uLightMode >= 0.5) {
            vec3 graded = gradeColor(bokeh, 1.28, 1.04, 0.96);
            col = mix(warmPaper, graded, 0.44 + 0.05 * uEnergy);
            float topLeftSun = exp(-dot(uv - vec2(0.16, 0.14), uv - vec2(0.16, 0.14)) * 2.4);
            col = clamp(col + shaftGlow * 0.35 + vec3(0.035) * topLeftSun, 0.0, 1.0);
        } else {
            vec3 graded = gradeColor(bokeh, 1.30 + 0.12 * uEnergy, 1.08, 0.58 + 0.08 * uEnergy);
            col = graded + shaftGlow * (1.0 - graded);
            col *= studioVignette;
            col = max(col, computeStudioMesh(uv, t) * 0.24);
        }
    } else if (uArtMode < 2.5) {
        // Mode 2: Architectural Fluted / Reeded Glass
        float ribCount = clamp(floor(uAspect * 18.0 + 0.5), 20.0, 36.0);
        float ribPhase = fract(uv.x * ribCount);
        float refractX = (ribPhase - 0.5) * 0.024;
        vec2 artUvRefract = rotate2d((uv + vec2(refractX, 0.0) - 0.5) * aspectScale, rot) / breathZoom + 0.5;
        vec3 glassCol = sampleOpticalBokeh(artUvRefract, 0.024, 1.20);

        float spec = exp(-pow((ribPhase - 0.17) * 8.5, 2.0));
        float groove = mix(0.88, 1.0, smoothstep(0.0, 0.10, ribPhase) * smoothstep(1.0, 0.90, ribPhase));
        vec3 prismTint = mix(colorPrimary.rgb, colorAccent.rgb, 0.5) * exp(-pow((ribPhase - 0.84) * 9.0, 2.0)) * 0.07;

        if (uLightMode >= 0.5) {
            vec3 graded = gradeColor(glassCol, 1.26, 1.06, 0.95);
            col = mix(warmPaper, graded, 0.46) * mix(0.95, 1.0, groove) + vec3(spec * 0.14) + prismTint * 0.5;
        } else {
            vec3 graded = gradeColor(glassCol, 1.32 + 0.10 * uEnergy, 1.12, 0.56 + 0.08 * uEnergy);
            col = graded * groove + vec3(spec * 0.11) + prismTint;
            col *= studioVignette;
            col = max(col, computeStudioMesh(uv, t) * 0.24);
        }
    } else {
        // Mode 3: Multi-Chromatic Artwork Silk Aurora
        vec3 q0 = gradeColor(sampleMirrorLod(vec2(0.24, 0.24), 5.0), 1.42, 1.08, 0.92);
        vec3 q1 = gradeColor(sampleMirrorLod(vec2(0.76, 0.26), 5.0), 1.42, 1.08, 0.92);
        vec3 q2 = gradeColor(sampleMirrorLod(vec2(0.26, 0.76), 5.0), 1.42, 1.08, 0.92);
        vec3 q3 = gradeColor(sampleMirrorLod(vec2(0.74, 0.74), 5.0), 1.42, 1.08, 0.92);

        float w1 = 0.5 + 0.5 * sin(uv.x * 2.6 + uv.y * 1.4 + t * 0.45);
        float w2 = 0.5 + 0.5 * cos(uv.x * 1.9 - uv.y * 2.4 - t * 0.38 + 1.1);
        float ribbon1 = exp(-pow((uv.y - (0.34 + 0.16 * sin(uv.x * 3.1 + t * 0.55))) * 3.6, 2.0));
        float ribbon2 = exp(-pow((uv.y - (0.68 + 0.15 * cos(uv.x * 2.7 - t * 0.48 + 1.4))) * 3.8, 2.0));

        vec3 silkField = mix(mix(q0, q1, w1), mix(q2, q3, w2), clamp(uv.y * 0.85 + 0.10 * sin(uv.x * 2.2 + t * 0.3), 0.0, 1.0));
        vec3 crest = q1 * ribbon1 * (0.28 + 0.16 * uEnergy) + q3 * ribbon2 * (0.24 + 0.14 * uEnergy);

        if (uLightMode >= 0.5) {
            col = mix(warmPaper, silkField, 0.36 + 0.05 * uEnergy) + crest * 0.22;
        } else {
            vec3 velvet = mix(colorBase.rgb * 0.35, silkField * (0.58 + 0.14 * uEnergy), 0.78);
            col = velvet + crest * (1.0 - velvet);
            col *= studioVignette;
        }
    }

    float grain = (hash12(gl_FragCoord.xy + fract(uTime) * 37.0) - 0.5) * 0.012;
    col = clamp(col + grain, 0.0, 1.0);

    fragColor = vec4(col * qt_Opacity, qt_Opacity);
}
