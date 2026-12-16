#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

static inline float lumen_dissolve_hash(float2 p) {
    return fract(sin(dot(p, float2(127.1, 311.7))) * 43758.5453);
}

// Dissolve button: after a tap, an edge of embers sweeps across from left to
// right and the button breaks into small particles that drift up and fade.
// burstTime = seconds since the tap (< 0 = whole), onAmount = visibility while it comes back.
fragment float4 lumen_button_dissolve_fragment(LUVertexOut in [[stage_in]],
                                               constant LUControlUniforms &u [[buffer(0)]],
                                               constant LUButtonInfo &b [[buffer(1)]],
                                               texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float margin = 4.0;
    float2 hs = max(u.size * 0.5 - margin, float2(4.0));
    float r = min(b.cornerRadius, min(hs.x, hs.y));
    float3 fill = b.fillColor.rgb;
    float t = b.burstTime;
    float visible = saturate(b.onAmount);

    float4 col = float4(0.0);

    if (t < 0.0) {
        if (visible <= 0.0) { return col; }
        // Whole button, scaling in when it comes back
        float s = mix(0.85, 1.0, visible);
        float2 q = p / s;
        float d = lu_sdRoundBox(q, hs, r);
        float3 face = fill * (1.0 - 0.1 * u.pressed) * (1.0 + 0.06 * u.hover);
        col = lu_over(col, saturate(face) * mix(0.6, 1.0, dim), lu_coverage(d * s) * visible);
        float text = lu_sampleMask(title, q, b.textRect) * b.hasText;
        col = lu_over(col, b.inkColor.rgb, text * visible * dim);
        return col;
    }

    // The sweep: each column goes at its own time, with a ragged edge
    float sweep = 0.5;
    float cell = 2.0;

    // Remaining part of the button
    float d = lu_sdRoundBox(p, hs, r);
    float delayHere = (p.x + hs.x) / (2.0 * hs.x) * sweep;
    float ragged = lumen_dissolve_hash(floor(p / 1.5)) * 0.12;
    float remain = delayHere + ragged - t;
    if (remain > 0.0) {
        float text = lu_sampleMask(title, p, b.textRect) * b.hasText;
        float3 face = mix(fill, b.inkColor.rgb, text);
        col = lu_over(col, face * mix(0.6, 1.0, dim), lu_coverage(d));
        // Embers along the edge
        float ember = exp(-remain * 40.0) * lu_coverage(d);
        col = lu_over(col, float3(1.0, 0.75, 0.35), ember * 0.9);
    }

    // Particles: three layers, each drifting at its own speed. A pixel finds
    // the cell it came from by walking its layer's motion backwards.
    for (int k = 0; k < 3; k++) {
        float fk = float(k);
        float2 v = float2(14.0 + 9.0 * fk, 18.0 + 10.0 * fk);
        float age = t - ((p.x - v.x * t + hs.x) / (2.0 * hs.x)) * sweep;
        float2 src = p - v * max(age, 0.0) - float2(0.0, 6.0) * max(age, 0.0) * max(age, 0.0);
        age = t - ((src.x + hs.x) / (2.0 * hs.x)) * sweep;
        src = p - v * max(age, 0.0) - float2(0.0, 6.0) * max(age, 0.0) * max(age, 0.0);
        float2 id = floor(src / cell);
        float h = lumen_dissolve_hash(id);
        if (floor(h * 3.0) != fk) { continue; }
        float2 home = (id + 0.5) * cell;
        float delay = (home.x + hs.x) / (2.0 * hs.x) * sweep + lumen_dissolve_hash(floor(home / 1.5)) * 0.12;
        float a = t - delay;
        if (a <= 0.0 || a > 1.2) { continue; }
        if (lu_sdRoundBox(home, hs, r) > 0.0) { continue; }
        float2 pos = home + v * a + float2(0.0, 6.0) * a * a;
        float size = cell * mix(0.9, 0.45, a / 1.2) * mix(0.7, 1.1, fract(h * 7.0));
        float2 dd = abs(p - pos) - size * 0.5;
        float box = lu_coverage(max(dd.x, dd.y));
        float isText = step(0.5, lu_sampleMask(title, home, b.textRect) * b.hasText);
        float3 rgb = mix(fill, b.inkColor.rgb, isText);
        rgb = mix(rgb, float3(1.0, 0.8, 0.45), exp(-a * 8.0) * 0.6);
        col = lu_over(col, rgb * mix(0.6, 1.0, dim), box * (1.0 - a / 1.2));
    }

    return col;
}
