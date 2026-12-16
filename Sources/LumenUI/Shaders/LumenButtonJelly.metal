#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Jelly button: squashes when pressed and springs back with a wobble.
// The bottom edge stays put; the title squashes with the body.
fragment float4 lumen_button_jelly_fragment(LUVertexOut in [[stage_in]],
                                            constant LUControlUniforms &u [[buffer(0)]],
                                            constant LUButtonInfo &b [[buffer(1)]],
                                            texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float2 hs0 = (u.size * 0.5 - 2.0) / float2(1.12, 1.1);
    float2 squash = float2(b.squashX, b.squashY);
    float2 hs = hs0 * squash;

    float bottom = -hs0.y;
    float2 center = float2(0.0, bottom + hs.y);
    float2 q = p - center;

    float r = min(b.cornerRadius * b.squashY, min(hs.x, hs.y));
    float dBox = lu_sdRoundBox(q, hs, r);

    float4 col = float4(0.0);

    // Contact shadow
    float2 sq = float2(p.x / max(hs.x, 1.0), (p.y - bottom) / 3.0);
    float below = bottom + 0.5 * u.size.y;
    float shadow = exp(-dot(sq, sq) * 2.5) * 0.35 * lu_glowFalloff(bottom - p.y, below - 0.5)
                 * lu_glowFalloff(abs(p.x) - hs.x, 0.5 * u.size.x - hs.x);
    col = lu_over(col, float3(0.0), shadow);

    // Body with sheen and a highlight near the top
    float t = saturate(q.y / hs.y * 0.5 + 0.5);
    float3 face = b.fillColor.rgb * mix(0.86, 1.08, t);
    face *= 1.0 + 0.06 * u.hover;
    float highlight = exp(-pow((hs.y - q.y) / max(hs.y * 0.35, 1.0), 2.0)) * 0.18;
    face = mix(face, float3(1.0), highlight);
    col = lu_over(col, saturate(face) * mix(0.6, 1.0, dim), lu_coverage(dBox) * b.fillColor.a);

    // Title follows the squash
    float2 textP = q / squash;
    float text = lu_sampleMask(title, textP, b.textRect) * b.hasText;
    col = lu_over(col, b.inkColor.rgb, text * dim);

    return col;
}
