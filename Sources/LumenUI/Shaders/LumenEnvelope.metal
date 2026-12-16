#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// ADSR envelope editor. u.radius = node handle radius in points.
fragment float4 lumen_envelope_fragment(LUVertexOut in [[stage_in]],
                                        constant LUControlUniforms &u [[buffer(0)]],
                                        constant LUEnvelopeInfo &env [[buffer(1)]],
                                        constant float2 *curve [[buffer(2)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.4, 1.0, u.enabled);
    float2 halfSize = u.size * 0.5 - 1.0;
    float corner = min(10.0, min(halfSize.x, halfSize.y) * 0.3);
    float nodeR = u.radius;
    float fade = lu_edgeFade(p, u.size, nodeR * 0.8);

    float left = env.area.x;
    float bottom = env.area.y;
    float right = env.area.z;
    float top = env.area.w;
    float plotH = max(top - bottom, 1.0);
    // Masks instead of branches, so derivatives (fwidth) stay well defined.
    float inPlotX = step(left, p.x) * step(p.x, right);
    float inPlotY = step(bottom, p.y) * step(p.y, top);

    float4 col = float4(0.0);

    // Surface
    float dBox = lu_sdRoundBox(p, halfSize, corner);
    float inside = lu_coverage(dBox);
    col = lu_over(col, u.bodyColor.rgb * 0.55 * mix(0.7, 1.0, dim), inside * u.bodyColor.a);

    // Level grid
    for (int k = 0; k <= 4; k++) {
        float y = bottom + plotH * float(k) * 0.25;
        float dLine = abs(p.y - y) - (k == 0 ? 0.75 : 0.5);
        float strength = k == 0 ? 2.0 : 1.0;
        col = lu_over(col, u.trackColor.rgb,
                      lu_coverage(dLine) * min(u.trackColor.a * strength, 1.0) * inPlotX * inside * dim);
    }

    // Stage separators (dashed)
    float dash = step(0.5, fract(p.y / 6.0));
    for (int i = 1; i <= 3; i++) {
        float dSep = abs(p.x - env.nodes[i].x) - 0.5;
        col = lu_over(col, u.trackColor.rgb,
                      lu_coverage(dSep) * u.trackColor.a * 1.5 * dash * inPlotY * inside * dim);
    }

    // Curve distance and height under this pixel
    float dCurve = 1e5;
    float curveY = bottom;
    for (int i = 0; i + 1 < env.pointCount; i++) {
        float2 a = curve[i];
        float2 b = curve[i + 1];
        dCurve = min(dCurve, lu_sdSegment(p, a, b, 0.0));
        if (b.x > a.x && p.x >= a.x && p.x <= b.x) {
            curveY = mix(a.y, b.y, (p.x - a.x) / (b.x - a.x));
        }
    }

    // Fill under the curve
    float underCurve = inPlotX * step(bottom, p.y) * step(p.y, curveY);
    float fillT = saturate((p.y - bottom) / max(curveY - bottom, 1e-3));
    float fillAlpha = mix(0.04, 0.22, fillT) * (0.85 + 0.15 * u.hover);
    col = lu_over(col, u.accentColor.rgb, fillAlpha * underCurve * u.accentColor.a * inside * dim);

    // Glow + line
    float glow = exp(-max(dCurve - 1.0, 0.0) / (nodeR * 0.9)) * (0.3 + 0.15 * u.hover + 0.2 * u.pressed);
    col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * dim * fade * inside);
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dCurve - 1.1) * u.accentColor.a * dim);

    // Playhead
    if (env.showPlayhead > 0.5) {
        float2 ph = env.playhead;
        float underHead = step(bottom, p.y) * step(p.y, ph.y);
        float dV = abs(p.x - ph.x) - 0.5;
        col = lu_over(col, u.accentColor.rgb, lu_coverage(dV) * 0.35 * underHead * dim);
        float dPh = length(p - ph);
        float phGlow = exp(-max(dPh - nodeR * 0.45, 0.0) / (nodeR * 0.8)) * 0.7 * fade;
        col = lu_over(col, u.accentColor.rgb, phGlow * dim);
        col = lu_over(col, float3(1.0), lu_coverage(dPh - nodeR * 0.4) * dim);
    }

    // End points
    for (int i = 0; i < 5; i += 4) {
        float dEnd = length(p - env.nodes[i]) - nodeR * 0.35;
        col = lu_over(col, u.trackColor.rgb, lu_coverage(dEnd) * min(u.trackColor.a * 4.0, 1.0) * dim);
    }

    // Handles
    for (int i = 1; i <= 3; i++) {
        float2 d = p - env.nodes[i];
        bool active = i == env.activeNode;
        float r = nodeR * (active ? (1.12 - 0.08 * u.pressed) : 0.9);

        if (active) {
            float halo = exp(-max(length(d) - r, 0.0) / (nodeR * 0.6)) * (0.35 + 0.4 * u.pressed) * fade;
            col = lu_over(col, u.accentColor.rgb, halo * u.accentColor.a * dim);
        }

        float dShadow = lu_sdCircle(d + float2(0.0, r * 0.12), r);
        float shadow = (1.0 - smoothstep(-r * 0.05, r * 0.4, dShadow)) * 0.4 * fade;
        col = lu_over(col, float3(0.0), shadow);

        float dBody = lu_sdCircle(d, r);
        float light = 0.5 + 0.5 * clamp(d.y / r, -1.0, 1.0);
        float3 body = (u.bodyColor.rgb * 2.2 + 0.08) * mix(0.75, 1.15, light);
        body *= mix(0.7, 1.0, dim);
        col = lu_over(col, saturate(body), lu_coverage(dBody));

        float dDot = lu_sdCircle(d, r * 0.38);
        col = lu_over(col, u.accentColor.rgb, lu_coverage(dDot) * u.accentColor.a * dim);
    }

    // Border
    float dBorder = abs(dBox) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dBorder) * min(u.trackColor.a * 2.0, 1.0) * dim);

    return col;
}
