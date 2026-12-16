#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// u.radius = puck radius in points.
fragment float4 lumen_xypad_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]],
                                     constant LUXYPadInfo &pad [[buffer(1)]],
                                     constant float4 *trail [[buffer(2)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.4, 1.0, u.enabled);
    float2 halfSize = u.size * 0.5 - 1.0;
    float corner = min(10.0, min(halfSize.x, halfSize.y) * 0.3);
    float puckR = u.radius;
    float2 inner = max(halfSize - puckR, float2(1.0));
    float fade = lu_edgeFade(p, u.size, puckR * 0.6);

    float4 col = float4(0.0);

    // Surface
    float dBox = lu_sdRoundBox(p, halfSize, corner);
    float inside = lu_coverage(dBox);
    col = lu_over(col, u.bodyColor.rgb * 0.55 * mix(0.7, 1.0, dim), inside * u.bodyColor.a);

    // Grid
    if (pad.gridDivisions >= 2) {
        float divisions = float(pad.gridDivisions);
        float2 cell = (2.0 * inner) / divisions;
        float2 g = (p + inner) / cell;
        float2 toLine = abs(fract(g + 0.5) - 0.5) * cell;
        float dGrid = min(toLine.x, toLine.y) - 0.5;
        col = lu_over(col, u.trackColor.rgb, lu_coverage(dGrid) * u.trackColor.a * inside * dim);
    }

    // Puck position in points
    float2 c = (pad.position * 2.0 - 1.0) * inner;

    // Crosshair
    float dCross = min(abs(p.x - c.x), abs(p.y - c.y)) - 0.5;
    float crossAlpha = 0.22 + 0.12 * u.hover + 0.2 * u.pressed;
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dCross) * crossAlpha * inside * dim);

    // Trail
    for (int i = 0; i + 1 < pad.trailCount; i++) {
        float4 a = trail[i];
        float4 b = trail[i + 1];
        float2 pa = (a.xy * 2.0 - 1.0) * inner;
        float2 pb = (b.xy * 2.0 - 1.0) * inner;
        float life = b.z;
        float dSeg = lu_sdSegment(p, pa, pb, puckR * (0.12 + 0.45 * life));
        col = lu_over(col, u.accentColor.rgb, lu_coverage(dSeg) * life * 0.3 * inside * dim);
    }

    // Puck
    float2 d = p - c;
    float r = puckR * (1.0 + 0.06 * u.hover - 0.08 * u.pressed);

    float halo = exp(-max(length(d) - r, 0.0) / (puckR * 0.55))
               * (0.3 + 0.25 * u.hover + 0.4 * u.pressed) * dim * fade;
    col = lu_over(col, u.accentColor.rgb, halo * u.accentColor.a);

    float dShadow = lu_sdCircle(d + float2(0.0, r * 0.12), r);
    float shadow = (1.0 - smoothstep(-r * 0.05, r * 0.4, dShadow)) * 0.45 * fade;
    col = lu_over(col, float3(0.0), shadow);

    float dBody = lu_sdCircle(d, r);
    float light = 0.5 + 0.5 * clamp(d.y / r, -1.0, 1.0);
    float3 body = (u.bodyColor.rgb * 2.2 + 0.08) * mix(0.75, 1.15, light);
    body *= 1.0 - 0.1 * u.pressed;
    body *= mix(0.7, 1.0, dim);
    col = lu_over(col, saturate(body), lu_coverage(dBody));

    float dDot = lu_sdCircle(d, r * 0.36);
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dDot) * u.accentColor.a * dim);

    // Border
    float dBorder = abs(dBox) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dBorder) * min(u.trackColor.a * 2.0, 1.0) * dim);

    return col;
}
