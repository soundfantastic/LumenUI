#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Liquid segmented control: a pill whose edges move on separate springs,
// so it stretches toward the new segment, thins while stretched and
// wobbles into place. Titles switch color exactly where the pill covers them.
fragment float4 lumen_segmented_fragment(LUVertexOut in [[stage_in]],
                                         constant LUControlUniforms &u [[buffer(0)]],
                                         constant LUSegmentedInfo &s [[buffer(1)]],
                                         texture2d<float> titles [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float2 hs = u.size * 0.5 - 1.0;
    float fade = lu_edgeFade(p, u.size, 2.0);

    float4 col = float4(0.0);

    // Track
    float dTrack = lu_sdRoundBox(p, hs, hs.y);
    float inside = lu_coverage(dTrack);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 track = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.12 + 0.03, 1.0) : u.bodyColor.rgb * 0.55 + 0.05;
    col = lu_over(col, track * mix(0.75, 1.0, dim), inside);

    // Hovered segment
    if (s.hoverIndex >= 0) {
        float cx = -hs.x + s.inset + (float(s.hoverIndex) + 0.5) * s.segmentWidth;
        float2 hoverHalf = float2(0.5 * s.segmentWidth, hs.y - s.inset);
        float dHover = lu_sdRoundBox(p - float2(cx, 0.0), hoverHalf, hoverHalf.y);
        col = lu_over(col, float3(1.0), lu_coverage(dHover) * 0.06 * inside);
    }

    // Pill
    float x0 = s.pill.x;
    float x1 = s.pill.y;
    float ph = s.pill.z;
    float2 center = float2(0.5 * (x0 + x1), 0.0);
    float2 pillHalf = float2(max(0.5 * (x1 - x0), ph), ph);
    float dPill = lu_sdRoundBox(p - center, pillHalf, ph);

    // Clip the pill (and its glow) to the inside of the track, so overshoot
    // and squash never spill past the rounded ends.
    float2 innerHalf = max(hs - s.inset * 0.5, float2(1.0));
    float innerTrack = lu_coverage(lu_sdRoundBox(p, innerHalf, innerHalf.y));
    float pill = lu_coverage(dPill) * innerTrack;

    float glow = exp(-max(dPill, 0.0) / (ph * 0.7)) * (0.28 + 0.12 * u.hover + 0.2 * u.pressed) * fade;
    col = lu_over(col, u.accentColor.rgb, glow * inside * dim);

    float3 face = u.accentColor.rgb * mix(0.9, 1.08, saturate((p.y + ph) / (2.0 * ph)));
    float highlight = exp(-pow((ph - p.y) / max(ph * 0.45, 1.0), 2.0)) * 0.14;
    face = mix(face, float3(1.0), highlight);
    face *= 1.0 - 0.06 * u.pressed;
    col = lu_over(col, saturate(face) * mix(0.6, 1.0, dim), pill * u.accentColor.a);

    // Border
    float dBorder = abs(dTrack) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dBorder) * min(u.trackColor.a * 2.0, 1.0) * dim);

    // Titles
    float text = lu_sampleMask(titles, p, s.textRect) * s.hasText;
    float3 textRGB = mix(s.textColor.rgb, s.inkColor.rgb, pill);
    col = lu_over(col, textRGB, text * dim);

    return col;
}
