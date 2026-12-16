#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Spotlight: a dark panel lit by a soft light that follows the pointer
// without snapping; rows brighten as the light passes and the checkmark of
// the lit row draws itself in.
fragment float4 lumen_menu_spotlight_fragment(LUVertexOut in [[stage_in]],
                                              constant LUControlUniforms &u [[buffer(0)]],
                                              constant LUMenuInfo &m [[buffer(1)]],
                                              texture2d<float> text [[texture(0)]],
                                              texture2d<float> icons [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;

    float2 panelHalf = m.panel.zw * 0.5;
    float dPanel = lu_sdRoundBox(p - m.panel.xy, panelHalf, min(m.cornerRadius, min(panelHalf.x, panelHalf.y)));
    float inside = lu_coverageAA(dPanel, aa);
    float o = m.open;

    float4 col = float4(0.0);
    col = lu_over(col, float3(0.0), lu_panelShadow(dPanel + 3.0, 14.0, 0.45 * o) * (1.0 - inside));

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.1 + 0.04, 1.0) : u.bodyColor.rgb * 0.8;
    col = lu_over(col, body, inside * u.bodyColor.a * o);

    // The light
    float2 l = (p - m.light) / float2(panelHalf.x * 1.1, 46.0);
    float light = exp(-dot(l, l) * 1.6);
    col = lu_over(col, u.accentColor.rgb, light * 0.3 * inside * o * u.accentColor.a);

    for (int i = 0; i < m.count; i++) {
        float4 r = m.items[i];
        float2 q = p - r.xy;
        if (abs(q.y) > r.w * 0.5 || abs(q.x) > r.z * 0.5) {
            continue;
        }
        float dy = (r.y - m.light.y) / 24.0;
        float lit = 0.32 + 0.68 * exp(-dy * dy);
        float2 g = lu_menuRow(q, r.z, i, m, text, icons, aa);
        float4 tc = lu_menuTextColor(i, m);
        float alpha = m.itemParams[i].z * inside * o;
        float3 rgb = mix(tc.rgb, mix(tc.rgb, float3(1.0), 0.25), m.itemParams[i].w);
        col = lu_over(col, rgb, g.x * tc.a * lit * alpha);
        col = lu_over(col, u.accentColor.rgb, g.y * alpha);
        if (i == m.highlightSlot) {
            col = lu_over(col, u.accentColor.rgb, m.chosen * 0.3 * inside);
        }
    }

    float dRim = abs(dPanel) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.2, 1.0) * o);
    return col;
}
