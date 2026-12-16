#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

static inline float lumen_transport_triangle(float2 p, float size) {
    // Right-pointing triangle centred on its visual centre.
    float2 a = float2(-0.55, -0.8) * size;
    float2 b = float2(-0.55, 0.8) * size;
    float2 c = float2(0.85, 0.0) * size;
    float2 e0 = b - a, e1 = c - b, e2 = a - c;
    float2 v0 = p - a, v1 = p - b, v2 = p - c;
    float2 pq0 = v0 - e0 * saturate(dot(v0, e0) / dot(e0, e0));
    float2 pq1 = v1 - e1 * saturate(dot(v1, e1) / dot(e1, e1));
    float2 pq2 = v2 - e2 * saturate(dot(v2, e2) / dot(e2, e2));
    float s = sign(e0.x * e2.y - e0.y * e2.x);
    float2 dd = min(min(float2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
                        float2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
                    float2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
    return -sqrt(dd.x) * sign(dd.y);
}

// Transport buttons: play (morphing into pause), stop, record, rewind and
// fast forward, as separate round buttons or joined in one pill. Record
// pulses while armed; play glows while playing.
fragment float4 lumen_transport_fragment(LUVertexOut in [[stage_in]],
                                         constant LUControlUniforms &u [[buffer(0)]],
                                         constant LUTransportInfo &t [[buffer(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = u.bodyColor.rgb * (bodyLuma > 0.5 ? 1.0 : 1.25) + 0.02;
    float3 red = float3(1.0, 0.27, 0.25);

    if (t.group.z > 0.0) {
        float2 gh = t.group.zw * 0.5;
        float dGroup = lu_sdRoundBox(p - (t.group.xy + gh), gh, gh.y);
        col = lu_over(col, u.bodyColor.rgb * (bodyLuma > 0.5 ? 0.94 : 0.85), lu_coverageAA(dGroup, aa));
        col = lu_over(col, u.trackColor.rgb, lu_coverageAA(abs(dGroup) - 0.5, aa) * min(u.trackColor.a * 1.5, 1.0));
    }

    for (int i = 0; i < t.count; i++) {
        float4 btn = t.buttons[i];
        float4 st = t.state[i];
        float2 q = p - btn.xy;
        float R = btn.z;
        float pressed = st.x;
        float hover = st.y;
        float active = st.z;
        int kind = int(btn.w + 0.5);

        // Button disc
        float dDisc = length(q + float2(0.0, pressed * 1.0)) - R * (1.0 - 0.04 * pressed);
        float yN = saturate(q.y / R * 0.5 + 0.5);
        float3 face = body * mix(0.9, 1.1, yN) * (1.0 + 0.08 * hover - 0.1 * pressed);
        col = lu_over(col, saturate(face), lu_coverageAA(dDisc, aa));
        col = lu_over(col, float3(1.0), lu_coverageAA(abs(dDisc) - 0.4, aa) * 0.08);

        float s = R * 0.36;
        float2 iq = q + float2(0.0, pressed);
        float dIcon = 1e9;
        float3 iconRGB = u.labelColor.rgb;

        if (kind == 0) {
            float m = st.w;
            float dTri = lumen_transport_triangle(iq, s);
            float2 bar = float2(0.28, 0.85) * s;
            float dPause = min(lu_sdRoundBox(iq - float2(-0.48 * s, 0.0), bar, 0.18 * s),
                               lu_sdRoundBox(iq - float2(0.48 * s, 0.0), bar, 0.18 * s));
            dIcon = mix(dTri, dPause, m);
            iconRGB = mix(u.labelColor.rgb, u.accentColor.rgb, active);
            float glow = exp(-max(dDisc, 0.0) / 4.0) * step(0.0, dDisc) * active * 0.5 * lu_glowFalloff(dDisc, 3.5);
            col = lu_over(col, u.accentColor.rgb, glow * dim);
        } else if (kind == 1) {
            float corner = mix(0.15, 0.45, pressed) * s;
            dIcon = lu_sdRoundBox(iq, float2(0.72 * s), corner);
        } else if (kind == 2) {
            float pulse = active * (0.8 + 0.2 * sin(t.time * 6.0));
            dIcon = length(iq) - 0.8 * s;
            iconRGB = mix(red * 0.75, red, pulse);
            float glow = exp(-max(length(iq) - 0.8 * s, 0.0) / (0.6 * s)) * pulse * 0.9;
            col = lu_over(col, red, glow * lu_coverageAA(dDisc, aa) * dim);
        } else {
            float dir = kind == 3 ? -1.0 : 1.0;
            float2 fq = float2(iq.x * dir, iq.y);
            dIcon = min(lumen_transport_triangle((fq + float2(0.45 * s, 0.0)) / 0.8, s) * 0.8,
                        lumen_transport_triangle((fq - float2(0.45 * s, 0.0)) / 0.8, s) * 0.8);
        }

        col = lu_over(col, iconRGB, lu_coverageAA(dIcon, aa) * dim);
    }
    return col;
}
