#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Curve editors: a panel with a grid, then polylines (glowing, filled,
// closed, dashed or thin), handle stems, marks (points, handles, glowing
// dots, boxes) and labels, all computed by LumenCurveEditorView.
fragment float4 lumen_curve_editor_fragment(LUVertexOut in [[stage_in]],
                                            constant LUControlUniforms &u [[buffer(0)]],
                                            constant LUCurveEditorInfo &e [[buffer(1)]],
                                            constant float2 *points [[buffer(2)]],
                                            texture2d<float> labels [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));

    // Panel
    float2 halfSize = u.size * 0.5 - 1.0;
    float dPanel = lu_sdRoundBox(p, halfSize, min(12.0, halfSize.y));
    float inPanel = lu_coverageAA(dPanel, aa);
    col = lu_over(col, u.bodyColor.rgb * (bodyLuma > 0.5 ? 1.0 : 0.75), inPanel * u.bodyColor.a);

    // Grid and frame
    float2 fc = e.frame.xy + e.frame.zw * 0.5;
    float2 fh = e.frame.zw * 0.5;
    float dFrame = lu_sdRoundBox(p - fc, fh, 0.0);
    float inFrame = step(dFrame, 0.0);
    float lineA = u.trackColor.a;
    if (e.gridX > 0.5) {
        float gx = (p.x - e.frame.x) / e.frame.z * e.gridX;
        float dx = abs(gx - round(gx)) * e.frame.z / e.gridX;
        col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dx - 0.25, aa) * lineA * inFrame);
    }
    if (e.gridY > 0.5) {
        float gy = (p.y - e.frame.y) / e.frame.w * e.gridY;
        float dy = abs(gy - round(gy)) * e.frame.w / e.gridY;
        col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dy - 0.25, aa) * lineA * inFrame);
    }
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(abs(dFrame) - 0.4, aa) * min(lineA * 2.0, 1.0));
    if (e.diagonal > 0.5) {
        float2 q = (p - e.frame.xy) / max(e.frame.zw, float2(1.0));
        float dDiag = abs(q.x - q.y) * min(e.frame.z, e.frame.w) * 0.7071 - 0.4;
        float along = (q.x + q.y) * min(e.frame.z, e.frame.w) * 0.7071;
        float dash = step(0.5, fract(along / 7.0));
        col = lu_over(col, u.labelColor.rgb, lu_coverageAA(dDiag, aa) * dash * 0.25 * inFrame);
    }

    // Curves
    for (int c = 0; c < e.curveCount; c++) {
        float4 info = e.curves[c];
        int first = int(info.x);
        int count = int(info.y);
        int style = int(info.z);
        float width = info.w;
        float3 rgb = e.curveColors[c].rgb;
        float alpha = e.curveColors[c].w;
        if (count < 2) { continue; }

        float best = 1e9;
        float bestAlong = 0.0;
        float along = 0.0;
        int winding = 0;
        float fillY = -1e9;
        int segments = (style == LU_CURVE_CLOSED) ? count : count - 1;
        for (int i = 0; i < segments; i++) {
            float2 a = points[first + i];
            float2 b = points[first + (i + 1) % count];
            float2 ab = b - a;
            float len = length(ab);
            float t = saturate(dot(p - a, ab) / max(dot(ab, ab), 1e-6));
            float d = length(p - a - ab * t);
            if (d < best) { best = d; bestAlong = along + t * len; }
            along += len;
            if (style == LU_CURVE_CLOSED) {
                float side = ab.x * (p.y - a.y) - ab.y * (p.x - a.x);
                if (a.y <= p.y) { if (b.y > p.y && side > 0.0) { winding++; } }
                else if (b.y <= p.y && side < 0.0) { winding--; }
            }
            if ((style == LU_CURVE_FILLED || style == LU_CURVE_HISTOGRAM) && p.x >= a.x && p.x <= b.x) {
                fillY = mix(a.y, b.y, (p.x - a.x) / max(b.x - a.x, 1e-4));
            }
        }

        if (style == LU_CURVE_HISTOGRAM) {
            float below = step(p.y, fillY) * step(e.frame.y, p.y);
            col = lu_over(col, rgb, below * alpha * 0.14 * inFrame);
            continue;
        }
        if (style == LU_CURVE_FILLED) {
            float below = smoothstep(fillY + aa, fillY - aa, p.y) * step(e.frame.y, p.y);
            float fade = saturate((p.y - e.frame.y) / max(fillY - e.frame.y, 1.0));
            col = lu_over(col, rgb, below * mix(0.04, 0.16, fade) * alpha * inFrame * dim);
        }
        if (style == LU_CURVE_CLOSED && winding != 0) {
            col = lu_over(col, rgb, 0.22 * alpha * dim);
        }

        float core = lu_coverageAA(best - width * 0.5, aa);
        if (style == LU_CURVE_DASHED) {
            core *= step(0.45, fract((bestAlong + e.dashPhase) / 11.0));
        }
        if (style != LU_CURVE_THIN) {
            float glow = exp(-max(best, 0.0) / 4.0) * 0.35 * lu_glowFalloff(best, 10.0);
            col = lu_over(col, rgb, glow * alpha * dim);
        }
        col = lu_over(col, rgb, core * alpha * dim);
    }

    // Handle stems
    for (int i = 0; i < e.stemCount; i++) {
        float4 s = e.stems[i];
        float d = lu_sdSegment(p, s.xy, s.zw, 0.5);
        col = lu_over(col, u.labelColor.rgb, lu_coverageAA(d, aa) * 0.35 * dim);
    }

    // Marks
    for (int i = 0; i < e.markCount; i++) {
        float4 m = e.marks[i];
        float3 rgb = e.markColors[i].rgb;
        float hi = e.markColors[i].w;
        int kind = int(m.z + 0.5);
        float size = m.w * (1.0 + 0.2 * hi);
        float2 q = p - m.xy;
        if (kind == LU_MARK_DOT) {
            float d = length(q) - size;
            float halo = exp(-max(d, 0.0) / 3.0) * hi * 0.5 * lu_glowFalloff(d, 8.0);
            col = lu_over(col, rgb, halo * dim);
            col = lu_over(col, rgb, lu_coverageAA(d, aa) * dim);
            col = lu_over(col, float3(0.93, 0.95, 0.98), lu_coverageAA(d + 2.0, aa) * dim);
        } else if (kind == LU_MARK_HANDLE) {
            float d = length(q) - size;
            col = lu_over(col, rgb, lu_coverageAA(d, aa) * mix(0.75, 1.0, hi) * dim);
        } else if (kind == LU_MARK_SQUARE) {
            float d = lu_sdRoundBox(q, float2(size), 1.0);
            col = lu_over(col, mix(float3(0.93, 0.95, 0.98), rgb, hi), lu_coverageAA(d, aa) * dim);
        } else if (kind == LU_MARK_GLOW) {
            float d = length(q) - size;
            float halo = exp(-max(d, 0.0) / (size * 0.9)) * 0.7 * lu_glowFalloff(d, size * 2.5);
            col = lu_over(col, rgb, halo * dim);
            col = lu_over(col, mix(rgb, float3(1.0), 0.6), lu_coverageAA(d, aa) * dim);
        } else if (kind == LU_MARK_BOX) {
            float d = lu_sdRoundBox(q, float2(size), size * 0.25);
            col = lu_over(col, rgb, lu_coverageAA(d, aa) * dim);
        } else if (kind == LU_MARK_TAB) {
            float d = lu_sdRoundBox(q, float2(size * 0.5, 1.0), 1.0);
            col = lu_over(col, rgb, lu_coverageAA(d, aa) * hi * dim);
        }
    }

    if (e.hasLabels > 0.5) {
        col = lu_over(col, u.labelColor.rgb, lu_sampleMask(labels, p, e.labelRect) * 0.6 * u.labelColor.a * dim);
    }
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(abs(dPanel) - 0.5, aa) * min(u.trackColor.a * 1.5, 1.0));
    return col;
}
