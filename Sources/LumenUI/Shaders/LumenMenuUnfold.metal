#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Paper unfold: rows open one after another, each folding down from the row
// above with light and shadow on the fold. itemParams.y is a row's unfold.
fragment float4 lumen_menu_unfold_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LUMenuInfo &m [[buffer(1)]],
                                           texture2d<float> text [[texture(0)]],
                                           texture2d<float> icons [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;

    float2 panelHalf = m.panel.zw * 0.5;
    float dPanel = lu_sdRoundBox(p - m.panel.xy, panelHalf, min(m.cornerRadius, min(panelHalf.x, panelHalf.y)));
    float panelInside = lu_coverageAA(dPanel, aa);

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.1 + 0.04, 1.0) : u.bodyColor.rgb * 1.02;

    float4 col = float4(0.0);

    // How far the unfolded part reaches down (y up), for the shadow.
    float bottom = m.panel.y + panelHalf.y;
    for (int i = 0; i < m.count; i++) {
        float4 r = m.items[i];
        float f = m.itemParams[i].y;
        if (f > 0.001) {
            bottom = min(bottom, r.y + r.w * 0.5 - r.w * f);
        }
    }
    float dUnfolded = max(dPanel, bottom - p.y);
    col = lu_over(col, float3(0.0), lu_panelShadow(dUnfolded + 3.0, 14.0, 0.4) * (1.0 - panelInside * step(bottom, p.y)));

    for (int i = 0; i < m.count; i++) {
        float4 r = m.items[i];
        float f = m.itemParams[i].y;
        float top = r.y + r.w * 0.5;
        float edge = top - r.w * f;
        if (f < 0.001 || p.y > top || p.y < edge - aa || abs(p.x - r.x) > r.z * 0.5) {
            continue;
        }
        float rowCover = lu_coverageAA(edge - p.y, aa) * panelInside;
        // Fold shading: alternate rows tilt toward and away from the light.
        float shade = (1.0 - f) * ((i % 2) == 1 ? 0.55 : 0.25);
        col = lu_over(col, body * (1.0 - shade), rowCover * u.bodyColor.a);
        if (i > 0) {
            float crease = lu_coverageAA(abs(p.y - top) - 0.35, aa) * 0.06 * f;
            col = lu_over(col, float3(1.0), crease * rowCover * step(abs(p.x - r.x), r.z * 0.5 - 10.0));
        }

        if (i == m.highlightSlot && m.highlight.w > 0.5) {
            float2 hh = m.highlight.zw * 0.5;
            float dh = lu_sdRoundBox(p - m.highlight.xy, hh, 8.0);
            float hl = lu_coverageAA(dh, aa) * rowCover * m.open;
            col = lu_over(col, u.accentColor.rgb, hl * 0.18 * u.accentColor.a);
            col = lu_over(col, u.accentColor.rgb, lu_coverageAA(abs(dh) - 0.5, aa) * rowCover * 0.7 * m.open);
        }

        // Content, squashed with the fold
        float2 q = float2(p.x - r.x, (p.y - top) / max(f, 0.05) + r.w * 0.5);
        float2 g = lu_menuRow(q, r.z, i, m, text, icons, aa);
        float4 tc = lu_menuTextColor(i, m);
        float alpha = saturate((f - 0.5) / 0.5) * rowCover;
        col = lu_over(col, tc.rgb, g.x * tc.a * alpha);
        col = lu_over(col, u.accentColor.rgb, g.y * alpha);
        if (i == m.highlightSlot) {
            col = lu_over(col, u.accentColor.rgb, m.chosen * 0.3 * rowCover);
        }
    }

    float dRim = abs(dPanel) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.2, 1.0) * step(bottom - 1.0, p.y));
    return col;
}
