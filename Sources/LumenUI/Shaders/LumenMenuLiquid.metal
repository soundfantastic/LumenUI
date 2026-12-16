#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Liquid drop: the panel pours out of the button as one gooey shape (smooth
// union), and the highlight is a pill whose edges spring separately so it
// stretches between rows.
fragment float4 lumen_menu_liquid_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LUMenuInfo &m [[buffer(1)]],
                                           texture2d<float> text [[texture(0)]],
                                           texture2d<float> icons [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;

    float2 panelHalf = m.panel.zw * 0.5;
    float dPanel = lu_sdRoundBox(p - m.panel.xy, panelHalf, min(m.cornerRadius, min(panelHalf.x, panelHalf.y)));
    float2 anchorHalf = m.anchor.zw * 0.5;
    float dAnchor = lu_sdRoundBox(p - m.anchor.xy, anchorHalf, min(anchorHalf.y, 10.0));
    float d = m.open > 0.001 ? lu_smin(dPanel, dAnchor, m.goo) : dAnchor;

    // The button draws itself underneath; leave its face alone.
    float notButton = 1.0 - lu_coverageAA(dAnchor + 1.0, aa);
    float shape = lu_coverageAA(d, aa) * notButton;

    float4 col = float4(0.0);
    float room = 14.0;
    col = lu_over(col, float3(0.0), lu_panelShadow(dPanel + 3.0, room, 0.4 * m.open) * (1.0 - shape) * notButton);

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.1 + 0.04, 1.0) : u.bodyColor.rgb * 1.08;
    col = lu_over(col, body, shape * u.bodyColor.a);

    float panelInside = lu_coverageAA(dPanel, aa);
    float contentAlpha = saturate((m.open - 0.35) / 0.4);

    // Liquid highlight
    if (m.highlightSlot >= 0 && m.highlight.w > 0.5) {
        float2 hh = m.highlight.zw * 0.5;
        float dh = lu_sdRoundBox(p - m.highlight.xy, hh, min(9.0, hh.y));
        col = lu_over(col, u.accentColor.rgb,
                      lu_coverageAA(dh, aa) * 0.92 * u.accentColor.a * panelInside * contentAlpha);
    }

    for (int i = 0; i < m.count; i++) {
        float4 r = m.items[i];
        float2 q = p - r.xy;
        if (abs(q.y) > r.w * 0.5 || abs(q.x) > r.z * 0.5) {
            continue;
        }
        float2 g = lu_menuRow(q, r.z, i, m, text, icons, aa);
        float4 tc = lu_menuTextColor(i, m);
        float highlighted = (i == m.highlightSlot && (m.itemFlags[i] & 2) == 0) ? 1.0 : 0.0;
        float3 rgb = mix(tc.rgb, m.inkColor.rgb, highlighted);
        float alpha = m.itemParams[i].z * contentAlpha * panelInside;
        col = lu_over(col, rgb, g.x * tc.a * alpha);
        col = lu_over(col, mix(u.accentColor.rgb, m.inkColor.rgb, highlighted), g.y * alpha);
        if (i == m.highlightSlot) {
            col = lu_over(col, float3(1.0), m.chosen * 0.35 * panelInside * lu_coverageAA(lu_sdRoundBox(q, r.zw * 0.5 - 3.0, 9.0), aa));
        }
    }

    // Rim
    float dRim = abs(d) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.4, 1.0) * notButton * m.open);
    return col;
}
