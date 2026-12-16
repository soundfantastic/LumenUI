#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Drum picker: rows sit on a cylinder (itemParams.y is the squash), fade
// toward the top and bottom, and the row under the lens is magnified.
fragment float4 lumen_menu_drum_fragment(LUVertexOut in [[stage_in]],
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
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.1 + 0.04, 1.0) : u.bodyColor.rgb * 0.85;
    // Curvature shading: darker toward the top and bottom of the drum
    float yN = (p.y - m.panel.y) / max(panelHalf.y, 1.0);
    col = lu_over(col, body * (1.0 - 0.35 * yN * yN), inside * u.bodyColor.a * o);

    // Lens
    float2 lensHalf = m.highlight.zw * 0.5;
    float dLens = lu_sdRoundBox(p - m.highlight.xy, lensHalf, 9.0);
    float inLens = lu_coverageAA(dLens, aa);
    col = lu_over(col, u.accentColor.rgb, inLens * 0.12 * inside * o * u.accentColor.a);

    for (int i = 0; i < m.count; i++) {
        float4 r = m.items[i];
        float4 params = m.itemParams[i];
        float squash = max(params.y, 0.05);
        float zoom = 1.0 + 0.1 * params.w;
        float2 q = (p - r.xy) / float2(zoom, squash * zoom);
        if (abs(q.y) > r.w * 0.5 || abs(q.x) > r.z * 0.5) {
            continue;
        }
        float2 g = lu_menuRow(q, r.z, i, m, text, icons, aa);
        float4 tc = lu_menuTextColor(i, m);
        float alpha = params.z * inside * o;
        float3 rgb = mix(tc.rgb, mix(tc.rgb, float3(1.0), 0.2), params.w);
        col = lu_over(col, rgb, g.x * tc.a * alpha);
        col = lu_over(col, u.accentColor.rgb, g.y * alpha);
    }

    col = lu_over(col, u.accentColor.rgb, lu_coverageAA(abs(dLens) - 0.6, aa) * 0.85 * inside * o);
    col = lu_over(col, float3(1.0), m.chosen * 0.25 * inLens * inside);

    float dRim = abs(dPanel) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.2, 1.0) * o);
    return col;
}
