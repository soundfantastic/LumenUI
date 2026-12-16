#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Icon `cell` from the atlas, centered at `c`, `size` points wide.
static inline float lu_atlasIcon(texture2d<float> atlas, float2 p, float2 c, float size, int cell, float cells) {
    constexpr sampler atlasSampler(filter::linear, address::clamp_to_zero);
    float2 local = (p - c) / size + 0.5;
    float inBox = step(0.0, local.x) * step(local.x, 1.0) * step(0.0, local.y) * step(local.y, 1.0);
    float2 uv = float2((float(cell) + clamp(local.x, 0.01, 0.99)) / cells, 1.0 - local.y);
    return atlas.sample(atlasSampler, uv, level(0)).r * inBox;
}

// Gooey tab bar: the bar and the selection bubble are one liquid shape.
// The bubble is a head and a tail blob joined by a neck; while switching
// tabs they separate, so the bubble stretches, lifts and drips across.
fragment float4 lumen_tab_bar_fragment(LUVertexOut in [[stage_in]],
                                       constant LUControlUniforms &u [[buffer(0)]],
                                       constant LUTabBarInfo &t [[buffer(1)]],
                                       texture2d<float> icons [[texture(0)]],
                                       texture2d<float> titles [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float k = t.goo;

    float dBar = lu_sdRoundBox(p - t.bar.xy, t.bar.zw, t.bar.w);
    float dHead = length(p - t.head.xy) - t.head.z;
    float dTail = length(p - t.tail.xy) - t.tail.z;
    float dNeck = lu_sdSegment(p, t.tail.xy, t.head.xy, min(t.head.z, t.tail.z) * 0.45);
    float dBubble = lu_smin(lu_smin(dHead, dTail, k), dNeck, k);
    float dAll = lu_smin(dBar, dBubble, k);

    float4 col = float4(0.0);

    // Room above the bubble and around the bar, for glow and shadow
    float roomTop = 0.5 * u.size.y - (max(t.head.y + t.head.z, t.tail.y + t.tail.z));
    float roomBar = min(0.5 * u.size.y + (t.bar.y - t.bar.w), 0.5 * u.size.x - t.bar.z);

    // Shadow under the bar
    float dShadow = lu_sdRoundBox(p - t.bar.xy + float2(0.0, t.bar.w * 0.18), t.bar.zw, t.bar.w);
    col = lu_over(col, float3(0.0), (1.0 - smoothstep(-2.0, t.bar.w * 0.5, dShadow)) * 0.45
                                   * lu_glowFalloff(dShadow, roomBar));

    // Accent glow around the bubble
    float glow = exp(-max(dBubble, 0.0) / (t.head.z * 0.55)) * (0.35 + 0.15 * u.hover)
               * lu_glowFalloff(dBubble, max(roomTop, 2.0));
    col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * dim);

    // Liquid body: bar color blending into the accent toward the bubble
    float bubbleWeight = saturate(0.5 + (dBar - dBubble) / max(k, 1.0));
    float lightY = saturate((p.y - (t.bar.y - t.bar.w)) / max(2.0 * t.bar.w + t.head.z * 2.0, 1.0));
    float3 barRGB = (u.bodyColor.rgb * 1.6 + 0.04) * mix(0.75, 1.12, lightY);
    float2 hq = (p - t.head.xy) / max(t.head.z, 1.0);
    float3 bubbleRGB = u.accentColor.rgb * mix(0.82, 1.12, saturate(hq.y * 0.5 + 0.5));
    float spec = exp(-dot(hq - float2(-0.35, 0.45), hq - float2(-0.35, 0.45)) * 6.0) * 0.35;
    bubbleRGB = mix(bubbleRGB, float3(1.0), spec);
    float3 body = mix(barRGB, bubbleRGB, bubbleWeight);
    float rim = smoothstep(-2.5, 0.0, dAll) * (1.0 - bubbleWeight);
    body = mix(body, body * 1.3, rim * 0.5);
    col = lu_over(col, saturate(body) * mix(0.65, 1.0, dim), lu_coverage(dAll));

    // Icons and titles
    float luminance = dot(u.accentColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 ink = luminance > 0.55 ? float3(0.06, 0.06, 0.05) : float3(1.0);
    int count = clamp(t.count, 0, 8);

    if (t.hasIcons > 0.5) {
        for (int i = 0; i < 8; i++) {
            if (i >= count) break;
            float x = t.bar.x - t.bar.z + (float(i) + 0.5) * t.tabWidth;
            float hovered = step(abs(float(i) - t.hoverIndex), 0.1);
            float3 idle = mix(mix(u.bodyColor.rgb, u.labelColor.rgb, 0.6), u.labelColor.rgb, hovered);
            float alpha = i == t.selected ? 1.0 - t.headIcon : 1.0;
            float mask = lu_atlasIcon(icons, p, float2(x, t.iconY), t.iconSize, i, t.atlasCells);
            col = lu_over(col, idle, mask * alpha * dim);
        }
        if (t.selected >= 0 && t.selected < count) {
            float mask = lu_atlasIcon(icons, p, t.head.xy, t.iconSize * 1.05, t.selected, t.atlasCells);
            col = lu_over(col, ink, mask * t.headIcon * dim);
        }
    }

    if (t.hasText > 0.5) {
        float text = lu_sampleMask(titles, p, t.textRect);
        float selectedX = t.bar.x - t.bar.z + (float(t.selected) + 0.5) * t.tabWidth;
        float isSelected = step(abs(p.x - selectedX), 0.5 * t.tabWidth);
        float3 textRGB = mix(mix(u.bodyColor.rgb, u.labelColor.rgb, 0.6), u.accentColor.rgb, isSelected);
        col = lu_over(col, textRGB, text * (1.0 - bubbleWeight) * dim);
    }

    return col;
}
