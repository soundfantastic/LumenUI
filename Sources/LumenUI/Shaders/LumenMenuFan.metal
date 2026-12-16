#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Fan of cards: each item is a card on an arc around the button. The card
// under the pointer rises, grows a little and glows.
fragment float4 lumen_menu_fan_fragment(LUVertexOut in [[stage_in]],
                                        constant LUControlUniforms &u [[buffer(0)]],
                                        constant LUMenuInfo &m [[buffer(1)]],
                                        texture2d<float> text [[texture(0)]],
                                        texture2d<float> icons [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.1 + 0.04, 1.0) : u.bodyColor.rgb * 1.1;

    float4 col = float4(0.0);
    // Slots arrive back to front.
    for (int i = 0; i < m.count; i++) {
        float4 r = m.items[i];
        float4 params = m.itemParams[i];
        float alpha = params.z;
        if (alpha < 0.002) {
            continue;
        }
        float scale = max(params.y, 0.01);
        float2 q = lu_rotate(p - r.xy, params.x) / scale;
        float2 half_ = r.zw * 0.5;
        float reach = 26.0;
        if (abs(q.x) > half_.x + reach || abs(q.y) > half_.y + reach) {
            continue;
        }
        float d = lu_sdRoundBox(q, half_, 10.0);
        float e = params.w;

        // Shadow and glow
        col = lu_over(col, float3(0.0), lu_panelShadow(lu_sdRoundBox(q + float2(0.0, 3.0), half_, 10.0), 12.0, 0.35 * alpha));
        if (e > 0.01) {
            float glow = exp(-max(d, 0.0) / 7.0) * lu_glowFalloff(max(d, 0.0), reach - 2.0) * 0.55 * e;
            col = lu_over(col, u.accentColor.rgb, glow * alpha * u.accentColor.a * step(0.0, d));
        }

        float inside = lu_coverageAA(d, aa / scale);
        col = lu_over(col, body * (1.0 + 0.08 * e), inside * alpha * u.bodyColor.a);

        float2 g = lu_menuRow(q, r.z, i, m, text, icons, aa);
        float4 tc = lu_menuTextColor(i, m);
        col = lu_over(col, tc.rgb, g.x * tc.a * alpha * inside);
        col = lu_over(col, u.accentColor.rgb, g.y * alpha * inside);

        float dRim = abs(d) - 0.6;
        float3 rimRGB = mix(u.trackColor.rgb, u.accentColor.rgb, e);
        float rimA = mix(min(u.trackColor.a * 1.6, 1.0), 0.95, e);
        col = lu_over(col, rimRGB, lu_coverageAA(dRim, aa / scale) * rimA * alpha);
        if (i == m.highlightSlot) {
            col = lu_over(col, float3(1.0), m.chosen * 0.35 * inside);
        }
    }
    return col;
}
