#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Morphing action button: a round accent button whose plus turns into a
// cross as it opens, while a few action buttons pop out of it along an arc,
// joined to it by a gooey bridge while they leave. On hover (or long press)
// the closed button stretches into a pill that shows its label.
fragment float4 lumen_action_button_fragment(LUVertexOut in [[stage_in]],
                                             constant LUControlUniforms &u [[buffer(0)]],
                                             constant LUActionButtonInfo &a [[buffer(1)]],
                                             texture2d<float> icons [[texture(0)]],
                                             texture2d<float> label [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float3 accent = u.accentColor.rgb;
    float luma = dot(accent, float3(0.2126, 0.7152, 0.0722));
    float3 ink = luma > 0.6 ? float3(0.08, 0.07, 0.05) : float3(1.0);

    // Hub, stretched into a pill toward labelSide when the label shows
    float hubR = a.hubRadius * (1.0 - 0.06 * a.hubPress);
    float2 hubP = p - a.hub;
    float stretch = a.labelWidth;
    float2 pillC = float2(a.labelSide * stretch * 0.5, 0.0);
    float dHub = lu_sdRoundBox(hubP - pillC, float2(hubR + stretch * 0.5, hubR), hubR);

    // Items merge with the hub while they are close to it
    float d = dHub;
    int nearest = -1;
    float nearestD = 1e9;
    for (int i = 0; i < a.count; i++) {
        float4 item = a.items[i];
        if (item.z <= 0.001) { continue; }
        float r = a.itemRadius * item.z * (1.0 + 0.08 * item.w);
        float di = length(p - item.xy) - r;
        float k = mix(a.itemRadius * 0.9, 1.0, saturate(item.z * 1.15));
        d = lu_smin(d, di, k);
        if (di < nearestD) { nearestD = di; nearest = i; }
    }

    float4 col = float4(0.0);

    // Soft shadow under the shapes
    float shadow = exp(-max(d + 2.0, 0.0) / 5.0) * 0.3 * step(0.0, d) * lu_glowFalloff(d, 6.0);
    col = lu_over(col, float3(0.0), shadow * dim);

    float inside = lu_coverageAA(d, aa);
    float yN = saturate((p.y - a.hub.y) / max(hubR * 2.0, 1.0) * 0.5 + 0.5);
    float3 face = accent * mix(0.92, 1.08, yN) * (1.0 + 0.06 * u.hover);
    if (nearest >= 0 && nearestD < 0.0) {
        face *= 1.0 + 0.12 * a.items[nearest].w;
        if (a.pressedIndex == nearest) { face *= 0.86; }
    }
    if (a.pressedIndex == a.count && dHub < 0.0) { face *= 0.88; }
    col = lu_over(col, saturate(face) * mix(0.6, 1.0, dim), inside);

    // Plus turning into a cross
    float2 q = lu_rotate(hubP, a.open * M_PI_F * 0.25);
    float arm = hubR * 0.36;
    float dPlus = min(lu_sdSegment(q, float2(-arm, 0.0), float2(arm, 0.0), 1.2),
                      lu_sdSegment(q, float2(0.0, -arm), float2(0.0, arm), 1.2));
    col = lu_over(col, ink, lu_coverageAA(dPlus, aa) * dim);

    // Label inside the pill
    if (a.hasLabel > 0.5 && stretch > 0.5) {
        float m = lu_sampleMask(label, p, a.labelRect);
        float reveal = saturate(stretch / max(a.labelRect.z, 1.0));
        col = lu_over(col, ink, m * reveal * dim * inside);
    }

    // Item icons
    for (int i = 0; i < a.count; i++) {
        float4 item = a.items[i];
        if (item.z <= 0.3) { continue; }
        float iconA = lu_iconCell(icons, (p - item.xy) / item.z, a.iconSize, i, a.iconCells);
        col = lu_over(col, ink, iconA * saturate((item.z - 0.3) / 0.5) * dim);
    }

    // Rim light
    col = lu_over(col, float3(1.0), lu_coverageAA(abs(d) - 0.4, aa) * 0.12 * dim);
    return col;
}
