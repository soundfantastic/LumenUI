#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// ADSR envelope editor. u.radius = node handle radius in points.
//
// Anti-aliasing uses a fixed one-pixel width (lu_coverageAA) instead of
// fwidth, so each layer can be skipped where it cannot be visible: most
// pixels only pay for the surface, the fill and the curve.
fragment float4 lumen_envelope_fragment(LUVertexOut in [[stage_in]],
                                        constant LUControlUniforms &u [[buffer(0)]],
                                        constant LUEnvelopeInfo &env [[buffer(1)]],
                                        constant float2 *curve [[buffer(2)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;   // one pixel, in points

    float dim = mix(0.4, 1.0, u.enabled);
    float2 halfSize = u.size * 0.5 - 1.0;
    float corner = min(10.0, min(halfSize.x, halfSize.y) * 0.3);
    float nodeR = u.radius;

    float left = env.area.x;
    float bottom = env.area.y;
    float right = env.area.z;
    float top = env.area.w;
    float plotH = max(top - bottom, 1.0);
    bool inPlotX = p.x >= left && p.x <= right;
    bool inPlotY = p.y >= bottom && p.y <= top;

    float4 col = float4(0.0);

    // Surface
    float dBox = lu_sdRoundBox(p, halfSize, corner);
    float inside = lu_coverageAA(dBox, aa);
    col = lu_over(col, u.bodyColor.rgb * 0.55 * mix(0.7, 1.0, dim), inside * u.bodyColor.a);

    // Level grid: only the nearest of the five lines can touch this pixel.
    if (inPlotX) {
        float k = clamp(round((p.y - bottom) / (plotH * 0.25)), 0.0, 4.0);
        float y = bottom + plotH * k * 0.25;
        float dLine = abs(p.y - y) - (k == 0.0 ? 0.75 : 0.5);
        if (dLine < aa) {
            float strength = k == 0.0 ? 2.0 : 1.0;
            col = lu_over(col, u.trackColor.rgb,
                          lu_coverageAA(dLine, aa) * min(u.trackColor.a * strength, 1.0) * inside * dim);
        }
    }

    // Stage separators (dashed)
    if (inPlotY && fract(p.y / 6.0) >= 0.5) {
        for (int i = 1; i <= 3; i++) {
            float dSep = abs(p.x - env.nodes[i].x) - 0.5;
            if (dSep < aa) {
                col = lu_over(col, u.trackColor.rgb,
                              lu_coverageAA(dSep, aa) * u.trackColor.a * 1.5 * inside * dim);
            }
        }
    }

    // Curve distance and height under this pixel.
    // The polyline runs left to right (x never decreases), so only segments
    // whose x span comes within `reach` of this pixel can matter. Beyond
    // `reach` the glow is below 1/255.
    float reach = 1.0 + max(nodeR, 2.0) * 0.9 * 7.0;
    float dCurve = reach;
    float curveY = bottom;
    int segments = env.pointCount - 1;

    // First segment whose right end reaches p.x - reach (binary search).
    int lo = 0;
    int hi = max(segments - 1, 0);
    float xMin = p.x - reach;
    while (lo < hi) {
        int mid = (lo + hi) / 2;
        if (curve[mid + 1].x < xMin) {
            lo = mid + 1;
        } else {
            hi = mid;
        }
    }

    float xMax = p.x + reach;
    for (int i = lo; i < segments && curve[i].x <= xMax; i++) {
        float2 a = curve[i];
        float2 b = curve[i + 1];
        dCurve = min(dCurve, lu_sdSegment(p, a, b, 0.0));
        if (b.x > a.x && p.x >= a.x && p.x <= b.x) {
            curveY = mix(a.y, b.y, (p.x - a.x) / (b.x - a.x));
        }
    }

    // Fill under the curve
    if (inPlotX && p.y >= bottom && p.y <= curveY) {
        float fillT = saturate((p.y - bottom) / max(curveY - bottom, 1e-3));
        float fillAlpha = mix(0.04, 0.22, fillT) * (0.85 + 0.15 * u.hover);
        col = lu_over(col, u.accentColor.rgb, fillAlpha * u.accentColor.a * inside * dim);
    }

    // Glow + line
    if (dCurve < reach) {
        float glow = exp(-max(dCurve - 1.0, 0.0) / (nodeR * 0.9)) * (0.3 + 0.15 * u.hover + 0.2 * u.pressed);
        col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * dim * inside);
        float dLine = dCurve - 1.1;
        if (dLine < aa) {
            col = lu_over(col, u.accentColor.rgb, lu_coverageAA(dLine, aa) * u.accentColor.a * dim);
        }
    }

    // Playhead (glow below 1/255 beyond 5.5 radii)
    if (env.showPlayhead > 0.5) {
        float2 ph = env.playhead;
        float dV = abs(p.x - ph.x) - 0.5;
        if (dV < aa && p.y >= bottom && p.y <= ph.y) {
            col = lu_over(col, u.accentColor.rgb, lu_coverageAA(dV, aa) * 0.35 * dim);
        }
        float dPh = length(p - ph);
        if (dPh < nodeR * 5.5) {
            float phGlow = exp(-max(dPh - nodeR * 0.45, 0.0) / (nodeR * 0.8)) * 0.7 * inside;
            col = lu_over(col, u.accentColor.rgb, phGlow * dim);
            col = lu_over(col, float3(1.0), lu_coverageAA(dPh - nodeR * 0.4, aa) * dim);
        }
    }

    // End points
    for (int i = 0; i < 5; i += 4) {
        float dEnd = length(p - env.nodes[i]) - nodeR * 0.35;
        if (dEnd < aa) {
            col = lu_over(col, u.trackColor.rgb,
                          lu_coverageAA(dEnd, aa) * min(u.trackColor.a * 4.0, 1.0) * dim);
        }
    }

    // Handles: the active halo fades below 1/255 within 5 radii,
    // shadow and body stay within 1.5.
    for (int i = 1; i <= 3; i++) {
        float2 d = p - env.nodes[i];
        float dist = length(d);
        if (dist > nodeR * 5.0) {
            continue;
        }
        bool active = i == env.activeNode;
        float r = nodeR * (active ? (1.12 - 0.08 * u.pressed) : 0.9);

        if (active) {
            float halo = exp(-max(dist - r, 0.0) / (nodeR * 0.6)) * (0.35 + 0.4 * u.pressed) * inside;
            col = lu_over(col, u.accentColor.rgb, halo * u.accentColor.a * dim);
        }

        float dShadow = lu_sdCircle(d + float2(0.0, r * 0.12), r);
        float shadow = (1.0 - smoothstep(-r * 0.05, r * 0.4, dShadow)) * 0.4 * inside;
        col = lu_over(col, float3(0.0), shadow);

        float dBody = dist - r;
        if (dBody < aa) {
            float light = 0.5 + 0.5 * clamp(d.y / r, -1.0, 1.0);
            float3 body = (u.bodyColor.rgb * 2.2 + 0.08) * mix(0.75, 1.15, light);
            body *= mix(0.7, 1.0, dim);
            col = lu_over(col, saturate(body), lu_coverageAA(dBody, aa));

            float dDot = dist - r * 0.38;
            col = lu_over(col, u.accentColor.rgb, lu_coverageAA(dDot, aa) * u.accentColor.a * dim);
        }
    }

    // Border
    float dBorder = abs(dBox) - 0.5;
    if (dBorder < aa) {
        col = lu_over(col, u.trackColor.rgb,
                      lu_coverageAA(dBorder, aa) * min(u.trackColor.a * 2.0, 1.0) * dim);
    }

    return col;
}
