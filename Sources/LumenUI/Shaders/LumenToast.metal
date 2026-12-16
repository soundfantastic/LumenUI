#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Toast: a pill that drops in with squash and stretch, glowing in its kind's
// color, with an icon, the message and a line that counts down its time.
fragment float4 lumen_toast_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]],
                                     constant LUToastInfo &t [[buffer(1)]],
                                     texture2d<float> text [[texture(0)]],
                                     texture2d<float> icon [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;

    float2 c = t.pill.xy;
    float2 q = c + (p - c) / max(t.squash, float2(0.05));
    float2 h = t.pill.zw * 0.5;
    float d = lu_sdRoundBox(q - c, h, t.cornerRadius);
    float inside = lu_coverageAA(d, aa);
    float alpha = t.appear;
    float3 kind = t.kindColor.rgb;

    float4 col = float4(0.0);
    float room = 20.0;
    float outside = max(d, 0.0);
    // Shadow, then the kind-colored glow
    float shadow = exp(-max(d + 3.0, 0.0) / 6.0) * lu_glowFalloff(max(d + 3.0, 0.0), room) * 0.45;
    col = lu_over(col, float3(0.0), shadow * (1.0 - inside) * alpha);
    float glow = exp(-outside / 6.0) * lu_glowFalloff(outside, room - 1.0) * 0.35;
    col = lu_over(col, kind, glow * (1.0 - inside) * alpha);

    // Body with a faint wash of the kind color
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.08 + 0.06, 1.0) : u.bodyColor.rgb * 1.25 + 0.02;
    body = mix(body, kind, 0.07);
    float yN = saturate((q.y - (c.y - h.y)) / max(t.pill.w, 1.0));
    body *= mix(0.95, 1.05, yN) * (1.0 - 0.06 * t.pressed);
    col = lu_over(col, min(body, 1.0), inside * alpha);

    // Countdown line along the bottom
    if (t.progress >= 0.0) {
        float left = c.x - h.x + t.cornerRadius * 0.7;
        float right = c.x + h.x - t.cornerRadius * 0.7;
        float end = mix(left, right, saturate(t.progress));
        float dLine = lu_sdSegment(q, float2(left, c.y - h.y + 3.0), float2(max(end, left + 0.01), c.y - h.y + 3.0), 0.9);
        col = lu_over(col, kind, lu_coverageAA(dLine, aa) * 0.85 * inside * alpha);
    }

    if (t.hasIcon > 0.5) {
        float m = lu_iconCell(icon, q - t.iconCenter, t.iconSize, 0, 1.0);
        col = lu_over(col, kind, m * inside * alpha);
    }
    if (t.hasText > 0.5) {
        float m = lu_sampleMask(text, q, t.textRect);
        col = lu_over(col, u.labelColor.rgb, m * inside * alpha * u.labelColor.a);
    }

    float dRim = abs(d) - 0.5;
    col = lu_over(col, mix(u.trackColor.rgb, kind, 0.55), lu_coverageAA(dRim, aa) * 0.7 * alpha);
    return col;
}
