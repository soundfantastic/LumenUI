#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Exact signed distance to a triangle (after Inigo Quilez).
static float lu_sdTriangle(float2 p, float2 p0, float2 p1, float2 p2) {
    float2 e0 = p1 - p0, e1 = p2 - p1, e2 = p0 - p2;
    float2 v0 = p - p0, v1 = p - p1, v2 = p - p2;
    float2 pq0 = v0 - e0 * saturate(dot(v0, e0) / dot(e0, e0));
    float2 pq1 = v1 - e1 * saturate(dot(v1, e1) / dot(e1, e1));
    float2 pq2 = v2 - e2 * saturate(dot(v2, e2) / dot(e2, e2));
    float s = sign(e0.x * e2.y - e0.y * e2.x);
    float2 d = min(min(float2(dot(pq0, pq0), s * (v0.x * e0.y - v0.y * e0.x)),
                       float2(dot(pq1, pq1), s * (v1.x * e1.y - v1.y * e1.x))),
                   float2(dot(pq2, pq2), s * (v2.x * e2.y - v2.y * e2.x)));
    return -sqrt(d.x) * sign(d.y);
}

// Tooltip: a raised bubble whose arrow melts into it (smooth union). It
// grows out of the arrow tip while appearing.
fragment float4 lumen_tooltip_fragment(LUVertexOut in [[stage_in]],
                                       constant LUControlUniforms &u [[buffer(0)]],
                                       constant LUTooltipInfo &t [[buffer(1)]],
                                       texture2d<float> text [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;

    float grow = mix(0.82, 1.0, t.appear);
    float2 q = t.tip + (p - t.tip) / grow;

    float2 c = t.bubble.xy;
    float2 h = t.bubble.zw * 0.5;
    float dBox = lu_sdRoundBox(q - c, h, t.cornerRadius);
    float edgeY = c.y - t.direction * h.y;
    float2 a = float2(t.tip.x - t.arrowWidth * 0.5, edgeY + t.direction * 2.0);
    float2 b = float2(t.tip.x + t.arrowWidth * 0.5, edgeY + t.direction * 2.0);
    float dArrow = lu_sdTriangle(q, a, b, t.tip) - 0.6;
    float d = lu_smin(dBox, dArrow, 4.0);

    float inside = lu_coverageAA(d, aa);
    float alpha = t.appear;
    float4 col = float4(0.0);

    // Shadow
    float room = 9.0;
    float outside = max(d + 2.0, 0.0);
    float shadow = exp(-outside / 3.5) * lu_glowFalloff(outside, room) * 0.45 * (1.0 - inside);
    col = lu_over(col, float3(0.0), shadow * alpha);

    // Raised body, lighter than the control surfaces
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.08 + 0.06, 1.0) : u.bodyColor.rgb * 1.35 + 0.03;
    float yN = saturate((q.y - (c.y - h.y)) / max(t.bubble.w, 1.0));
    body *= mix(0.96, 1.05, yN);
    col = lu_over(col, min(body, 1.0), inside * alpha);

    if (t.hasText > 0.5) {
        float m = lu_sampleMask(text, q, t.textRect);
        col = lu_over(col, u.labelColor.rgb, m * inside * alpha * u.labelColor.a);
    }

    // Rim with a touch of the accent
    float dRim = abs(d) - 0.5;
    float3 rim = mix(u.trackColor.rgb, u.accentColor.rgb, 0.45);
    col = lu_over(col, rim, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 2.5 + 0.15, 1.0) * alpha);
    return col;
}
