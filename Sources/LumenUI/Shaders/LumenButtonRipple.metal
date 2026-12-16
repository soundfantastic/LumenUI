#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Ripple button: ripples spread from each touch; the title gives way to
// loading dots, then a checkmark that draws itself.
fragment float4 lumen_button_ripple_fragment(LUVertexOut in [[stage_in]],
                                             constant LUControlUniforms &u [[buffer(0)]],
                                             constant LUButtonInfo &b [[buffer(1)]],
                                             texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float2 hs = u.size * 0.5 - 1.0;
    float r = min(b.cornerRadius, min(hs.x, hs.y));
    float dBox = lu_sdRoundBox(p, hs, r);
    float inside = lu_coverage(dBox);

    float4 col = float4(0.0);

    // Face with a soft vertical sheen
    float3 face = b.fillColor.rgb * mix(0.9, 1.07, saturate(p.y / hs.y * 0.5 + 0.5));
    face *= (1.0 - 0.1 * u.pressed) * (1.0 + 0.06 * u.hover);
    col = lu_over(col, saturate(face) * mix(0.6, 1.0, dim), inside * b.fillColor.a);

    // Ripples
    float speed = max(hs.x, hs.y) * 3.6;
    for (int i = 0; i < 4; i++) {
        float4 rp = b.ripples[i];
        if (rp.z < 0.0) continue;
        float life = saturate(1.0 - rp.z / 0.7);
        float dRipple = length(p - rp.xy) - rp.z * speed;
        col = lu_over(col, float3(1.0), lu_coverage(dRipple) * 0.4 * life * life * inside);
    }

    float3 ink = b.inkColor.rgb;
    float appear = saturate(b.phaseTime * 6.0);

    if (b.phase < 0.5) {
        float text = lu_sampleMask(title, p, b.textRect) * b.hasText;
        col = lu_over(col, ink, text * appear * dim);
    } else if (b.phase < 1.5) {
        float dotR = max(hs.y * 0.12, 2.0);
        for (int k = 0; k < 3; k++) {
            float bounce = 1.0 + 0.45 * sin(b.time * 8.0 - float(k) * 0.8);
            float dDot = length(p - float2((float(k) - 1.0) * dotR * 3.6, 0.0)) - dotR * bounce;
            col = lu_over(col, ink, lu_coverage(dDot) * appear * dim);
        }
    } else {
        float s = hs.y * 0.42;
        float draw = saturate(b.phaseTime * 3.2);
        float2 a = float2(-0.55, 0.0) * s;
        float2 m = float2(-0.15, -0.42) * s;
        float2 c = float2(0.6, 0.45) * s;
        float w = max(s * 0.11, 1.2);
        float d1 = lu_sdSegment(p, a, mix(a, m, saturate(draw * 2.0)), w);
        float d2 = draw > 0.5 ? lu_sdSegment(p, m, mix(m, c, saturate(draw * 2.0 - 1.0)), w) : 1e5;
        col = lu_over(col, ink, lu_coverage(min(d1, d2)) * dim);
    }

    return col;
}
