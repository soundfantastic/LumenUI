#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Radial menu: petals bloom from the center button, joined by liquid stems
// (smooth union). The highlighted petal fills with the accent color and
// glows; the center "+" turns into "×" as the menu opens.
fragment float4 lumen_radial_menu_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LURadialMenuInfo &m [[buffer(1)]],
                                           texture2d<float> icons [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float rc = m.centerRadius;
    float open = saturate(m.open);
    float outer = 0.5 * min(u.size.x, u.size.y);
    int count = clamp(m.count, 0, 8);

    // Liquid body: center + stems + petals, melted together
    float d = length(p) - rc;
    float reach = rc;
    for (int i = 0; i < 8; i++) {
        if (i >= count) break;
        float4 petal = m.petals[i];
        if (petal.z <= 0.01) continue;
        float dPetal = length(p - petal.xy) - petal.z;
        float dStem = lu_sdSegment(p, float2(0.0), petal.xy, petal.z * 0.3 * open);
        d = lu_smin(d, lu_smin(dStem, dPetal, m.goo), m.goo);
        reach = max(reach, length(petal.xy) + petal.z);
    }

    float4 col = float4(0.0);
    float room = outer - reach;

    // Soft accent glow and shadow around the whole body
    float glow = exp(-max(d, 0.0) / (rc * 0.5)) * (0.12 + 0.18 * open) * lu_glowFalloff(d, room);
    col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * dim);
    float2 sp = p + float2(0.0, rc * 0.12);
    float dShadowOffset = length(sp) - rc;
    for (int i = 0; i < 8; i++) {
        if (i >= count) break;
        float4 petal = m.petals[i];
        if (petal.z <= 0.01) continue;
        dShadowOffset = lu_smin(dShadowOffset, length(sp - petal.xy) - petal.z, m.goo);
    }
    float dShadow = dShadowOffset;
    float shadow = (1.0 - smoothstep(-rc * 0.05, rc * 0.45, dShadow)) * 0.5 * open * lu_glowFalloff(dShadow, room);
    col = lu_over(col, float3(0.0), shadow);

    // Body: lit from above, brighter rim
    float lightY = 0.5 + 0.5 * clamp(p.y / max(reach, 1.0), -1.0, 1.0);
    float3 body = (u.bodyColor.rgb * 1.7 + 0.04) * mix(0.75, 1.15, lightY);
    float rim = smoothstep(-3.0, 0.0, d);
    body = mix(body, body * 1.3, rim * 0.6);
    col = lu_over(col, saturate(body) * mix(0.7, 1.0, dim), lu_coverage(d) * open);

    // Petals: highlight, icon
    for (int i = 0; i < 8; i++) {
        if (i >= count) break;
        float4 petal = m.petals[i];
        if (petal.z <= 0.01) continue;
        float2 q = p - petal.xy;
        float highlight = saturate(petal.w);
        float flash = highlight * m.flash;

        float dHi = length(q) - petal.z;
        float hiGlow = exp(-max(dHi, 0.0) / (petal.z * 0.45)) * highlight * (0.45 + 0.4 * flash)
                     * lu_glowFalloff(dHi, outer - length(petal.xy) - petal.z);
        col = lu_over(col, u.accentColor.rgb, hiGlow * u.accentColor.a * dim);

        float3 hiRGB = u.accentColor.rgb * mix(0.85, 1.12, saturate(q.y / petal.z * 0.5 + 0.5));
        hiRGB = mix(hiRGB, float3(1.0), flash * 0.4);
        col = lu_over(col, saturate(hiRGB), lu_coverage(dHi) * highlight * u.accentColor.a * dim);

        if (m.hasIcons > 0.5) {
            constexpr sampler atlasSampler(filter::linear, address::clamp_to_zero);
            float half_ = petal.z * 0.58;
            float2 local = q / (2.0 * half_) + 0.5;
            float inBox = step(0.0, local.x) * step(local.x, 1.0) * step(0.0, local.y) * step(local.y, 1.0);
            float2 uv = float2((float(i) + clamp(local.x, 0.01, 0.99)) / m.atlasCells, 1.0 - local.y);
            float iconMask = icons.sample(atlasSampler, uv, level(0)).r * inBox;
            float luminance = dot(u.accentColor.rgb, float3(0.2126, 0.7152, 0.0722));
            float3 ink = luminance > 0.55 ? float3(0.08, 0.07, 0.05) : float3(1.0);
            float3 iconRGB = mix(float3(0.88, 0.89, 0.92), ink, highlight);
            col = lu_over(col, iconRGB, iconMask * open * dim);
        }
    }

    // Center button
    float press = m.centerPressed;
    float r0 = rc * (1.0 - 0.08 * press);
    float dCenter = length(p) - r0;
    float centerGlow = exp(-max(dCenter, 0.0) / (rc * 0.45)) * (0.3 + 0.25 * u.hover + 0.25 * open)
                     * lu_glowFalloff(dCenter, outer - rc);
    col = lu_over(col, u.accentColor.rgb, centerGlow * u.accentColor.a * dim);
    float3 face = u.accentColor.rgb * mix(0.85, 1.12, saturate(p.y / rc * 0.5 + 0.5));
    face = mix(face, float3(1.0), exp(-pow((r0 - p.y) / max(rc * 0.4, 1.0), 2.0)) * 0.18);
    face *= 1.0 - 0.1 * press;
    col = lu_over(col, saturate(face) * mix(0.6, 1.0, dim), lu_coverage(dCenter) * u.accentColor.a);

    // "+" rotating into "×"
    float angle = open * M_PI_F * 0.25;
    float2 r = float2(cos(angle) * p.x + sin(angle) * p.y, -sin(angle) * p.x + cos(angle) * p.y);
    float barLen = rc * 0.4;
    float barW = max(rc * 0.07, 1.0);
    float dPlus = min(lu_sdRoundBox(r, float2(barLen, barW), barW), lu_sdRoundBox(r, float2(barW, barLen), barW));
    float luminance = dot(u.accentColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 ink = luminance > 0.55 ? float3(0.08, 0.07, 0.05) : float3(1.0);
    col = lu_over(col, ink, lu_coverage(dPlus) * dim);

    return col;
}
