#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 colorPrimary;
    vec4 colorSecondary;
    vec4 colorAccent;
    float uTime;
    float uBass;
    float uMid;
    float uTreble;
    float uKick;
    float uPlaying;
    float uAspect;
};

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

mat2 rot2(float a) {
    float c = cos(a);
    float s = sin(a);
    return mat2(c, -s, s, c);
}

// 3-band harmonic ferrofluid magnetic spike displacement on unit sphere direction
float spikeDisplacement(vec3 q, float t, float bass, float mid, float treb, float kick) {
    vec3 qr = q;
    qr.xz = rot2(t * 0.36) * qr.xz;
    qr.xy = rot2(sin(t * 0.28) * 0.22) * qr.xy;

    // Low-frequency magnetic lobes (Bass + Kick)
    float s1 = sin(qr.x * 5.2 + t * 1.45) * cos(qr.y * 5.2 - t * 1.15) * sin(qr.z * 5.2 + t * 0.95);
    // Mid-frequency crystalline ridges
    float s2 = cos((qr.x + qr.z) * 7.8 - t * 2.10) * sin((qr.y - qr.x) * 7.4 + t * 1.65);
    // High-frequency crisp ferro spikes
    float s3 = sin(qr.x * 13.5 + t * 3.1) * cos(qr.y * 13.5 + t * 2.6) * cos(qr.z * 12.8 - t * 2.2);

    float lobe = pow(max(0.0, s1 * 0.5 + 0.5), 2.2);
    float ridge = pow(max(0.0, s2 * 0.5 + 0.5), 2.6);
    float tip = pow(max(0.0, s3 * 0.5 + 0.5), 3.4);

    float disp = lobe * (0.045 + 0.085 * bass + 0.045 * kick)
               + ridge * (0.025 + 0.055 * mid)
               + tip * (0.015 + 0.048 * treb);
    return disp;
}

float mapFerro(vec3 pos, float t, float bass, float mid, float treb, float kick) {
    float r = length(pos);
    vec3 dir = pos / max(r, 0.0001);
    float baseRadius = 0.27 + 0.024 * bass + 0.018 * kick;
    float disp = spikeDisplacement(dir, t, bass, mid, treb, kick);
    // 0.55 Lipschitz safety factor for steep magnetic spikes
    return (r - (baseRadius + disp)) * 0.55;
}

vec3 calcNormal(vec3 pos, float t, float bass, float mid, float treb, float kick) {
    const float h = 0.0032;
    const vec2 k = vec2(1.0, -1.0);
    return normalize(
        k.xyy * mapFerro(pos + k.xyy * h, t, bass, mid, treb, kick) +
        k.yyx * mapFerro(pos + k.yyx * h, t, bass, mid, treb, kick) +
        k.yxy * mapFerro(pos + k.yxy * h, t, bass, mid, treb, kick) +
        k.xxx * mapFerro(pos + k.xxx * h, t, bass, mid, treb, kick)
    );
}

void main() {
    vec2 uv = qt_TexCoord0;
    float t = uTime * (0.55 + 0.45 * uPlaying) + 1.25;

    // Sculptural breathing floor so diagnostic/paused captures remain rich and sculpted
    float bass = max(clamp(uBass, 0.0, 1.0), 0.30 + 0.12 * sin(t * 1.50));
    float mid  = max(clamp(uMid, 0.0, 1.0),  0.26 + 0.10 * cos(t * 1.85));
    float treb = max(clamp(uTreble, 0.0, 1.0), 0.24 + 0.10 * sin(t * 2.30 + 0.9));
    float kick = clamp(uKick, 0.0, 1.0);

    // Center orb neatly inside giantDiscBox above the track title/artist
    vec2 centerUv = vec2(0.23, 0.37);
    float aspect = max(0.5, uAspect);
    vec2 p = (uv - centerUv) * vec2(aspect, 1.0);
    p.y = -p.y;
    float dist2D = length(p);

    // Obsidian stage background + subtle concentric magnetic field ripples
    vec3 col = vec3(0.018, 0.022, 0.036);
    float ripplePhase = dist2D * 28.0 - t * (1.8 + 1.6 * uPlaying) - kick * 1.4;
    float ripple = pow(0.5 + 0.5 * sin(ripplePhase), 6.0) * exp(-dist2D * 3.4);
    col += mix(colorPrimary.rgb, colorSecondary.rgb, 0.5) * ripple * (0.12 + 0.16 * bass);

    // Ambient volumetric halo behind the ferrofluid sphere (seamless fade well before 0.65)
    float haloFade = smoothstep(0.75, 0.25, dist2D);
    float halo = exp(-dist2D * 4.2) * haloFade * (0.30 + 0.28 * bass + 0.16 * kick);
    vec3 haloCol = mix(colorSecondary.rgb, colorAccent.rgb, clamp(uv.y * 1.1, 0.0, 1.0));
    col += haloCol * halo * 0.72;

    // Bounding-radius early-out keeps raymarch localized with zero visible edge seam
    if (dist2D < 0.68) {
        vec3 ro = vec3(0.0, 0.0, 1.54);
        vec3 rd = normalize(vec3(p, -1.35));

        float rayT = 0.45;
        bool hit = false;
        float minDist = 1.0;

        for (int i = 0; i < 28; i++) {
            vec3 pos = ro + rd * rayT;
            float d = mapFerro(pos, t, bass, mid, treb, kick);
            minDist = min(minDist, d);
            if (d < 0.0024) {
                hit = true;
                break;
            }
            if (rayT > 1.95) {
                break;
            }
            rayT += d;
        }

        if (hit) {
            vec3 hitPos = ro + rd * rayT;
            vec3 n = calcNormal(hitPos, t, bass, mid, treb, kick);
            vec3 v = -rd;

            // Obsidian chrome metallic base
            vec3 ferroBase = vec3(0.025, 0.030, 0.045);

            // Key studio light (upper-left) & rim counter light (lower-right)
            vec3 l1 = normalize(vec3(-0.65, 0.82, 0.72));
            vec3 l2 = normalize(vec3(0.78, -0.45, 0.58));

            float diff1 = max(dot(n, l1), 0.0);
            float diff2 = max(dot(n, l2), 0.0);

            vec3 h1 = normalize(l1 + v);
            vec3 h2 = normalize(l2 + v);
            float spec1 = pow(max(dot(n, h1), 0.0), 46.0);
            float spec2 = pow(max(dot(n, h2), 0.0), 26.0);

            // Fresnel chromatic iridescence driven by spike curvature & viewing angle
            float fresnel = pow(1.0 - max(dot(n, v), 0.0), 2.85);
            float radialHeight = clamp((length(hitPos) - 0.25) * 6.5, 0.0, 1.0);
            float iridMix = clamp(0.5 + 0.5 * sin(n.x * 3.8 + n.y * 2.9 + radialHeight * 3.0 + t * 0.7), 0.0, 1.0);

            vec3 iridA = mix(colorPrimary.rgb, colorSecondary.rgb, iridMix);
            vec3 iridCol = mix(iridA, colorAccent.rgb, clamp(radialHeight * 0.75 + 0.15, 0.0, 1.0));

            // Sharp chrome environment horizon reflection band
            vec3 rVec = reflect(-v, n);
            float envBand = smoothstep(0.05, 0.52, rVec.y) * 0.35 + smoothstep(-0.18, 0.18, rVec.x) * 0.15;

            vec3 orbCol = ferroBase * (0.45 + diff1 * 1.15);
            orbCol += mix(colorSecondary.rgb, vec3(0.95), 0.65) * envBand * (0.45 + 0.45 * radialHeight);
            orbCol += iridCol * fresnel * (1.15 + 0.65 * bass + 0.35 * kick);
            orbCol += colorPrimary.rgb * diff2 * 0.28;
            orbCol += mix(vec3(1.0), colorPrimary.rgb, 0.25) * spec1 * 1.35;
            orbCol += colorAccent.rgb * spec2 * 0.68;

            // Subtle crisp spike-tip energy glint
            orbCol += iridCol * pow(radialHeight, 2.2) * (0.32 + 0.45 * treb);
            col = orbCol;
        } else {
            // Soft outer atmospheric bloom hugging the ferrofluid silhouette (smooth zero seam)
            float edgeFade = smoothstep(0.66, 0.34, dist2D);
            float rimGlow = exp(-max(minDist, 0.0) * 18.0) * edgeFade * (0.46 + 0.38 * bass + 0.22 * kick);
            col += mix(colorSecondary.rgb, colorAccent.rgb, 0.45) * rimGlow;
        }
    }

    // Subtle right-side readability scrim behind karaoke lyrics
    float lyricScrim = smoothstep(0.38, 0.78, uv.x);
    col = mix(col, vec3(0.015, 0.020, 0.032), lyricScrim * 0.36);

    float grain = (hash12(gl_FragCoord.xy + fract(uTime) * 41.0) - 0.5) * 0.012;
    col = clamp(col + grain, 0.0, 1.0);

    fragColor = vec4(col * qt_Opacity, qt_Opacity);
}
