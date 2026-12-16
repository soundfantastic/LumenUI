#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// One thumb: halo, shadow, shaded body and accent dot.
static inline float4 lu_rangeThumb(float4 col, float2 d, float thumbR, float pressed,
                                   float hover, float dim, float room,
                                   constant LUControlUniforms &u) {
    float r = thumbR * (1.0 + 0.05 * hover - 0.1 * pressed);
    float thumbRoom = room - (r - thumbR);

    float halo = exp(-max(length(d) - r, 0.0) / (thumbR * 0.35)) * (0.2 * hover + 0.45 * pressed) * dim
               * lu_glowFalloff(length(d) - r, thumbRoom);
    col = lu_over(col, u.accentColor.rgb, halo * u.accentColor.a);

    float dShadow = lu_sdCircle(d + float2(0.0, r * 0.12), r);
    col = lu_over(col, float3(0.0), (1.0 - smoothstep(-r * 0.05, r * 0.35, dShadow)) * 0.5
                                   * lu_glowFalloff(dShadow, thumbRoom));

    float dBody = lu_sdCircle(d, r);
    float light = 0.5 + 0.5 * clamp(d.y / r, -1.0, 1.0);
    float3 body = u.bodyColor.rgb * mix(0.78, 1.18, light);
    body = mix(body, body * 1.35, smoothstep(-r * 0.12, 0.0, dBody) * 0.5);
    body *= (1.0 - 0.12 * pressed) * mix(0.7, 1.0, dim);
    col = lu_over(col, saturate(body), lu_coverage(dBody) * u.bodyColor.a);

    float dDot = lu_sdCircle(d, r * 0.3);
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dDot) * u.accentColor.a * dim);
    return col;
}

// Range slider: track, glowing fill between two thumbs, optional ticks
// and value labels above the thumbs.
fragment float4 lumen_range_slider_fragment(LUVertexOut in [[stage_in]],
                                            constant LUControlUniforms &u [[buffer(0)]],
                                            constant LURangeSliderInfo &r [[buffer(1)]],
                                            texture2d<float> labels [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.4, 1.0, u.enabled);
    float thumbR = r.thumbRadius;
    float w = max(thumbR * 0.28, 1.5);
    float x0 = -0.5 * u.size.x + thumbR;
    float x1 = 0.5 * u.size.x - thumbR;
    float lowerX = mix(x0, x1, saturate(r.lower));
    float upperX = mix(x0, x1, saturate(r.upper));
    float2 q = p - float2(0.0, r.trackY);
    float below = r.trackY + 0.5 * u.size.y;
    float thumbRoom = below - thumbR;
    float fillRoom = below - w;

    float4 col = float4(0.0);

    // Ticks
    if (u.ticks >= 2.0) {
        float last = u.ticks - 1.0;
        float index = clamp(round((q.x - x0) / max(x1 - x0, 1e-3) * last), 0.0, last);
        float tickT = index / last;
        float px = mix(x0, x1, tickT);
        float dTick = lu_sdSegment(q, float2(px, -thumbR * 0.72), float2(px, -thumbR * 0.95),
                                   max(thumbR * 0.05, 0.6));
        bool active = tickT >= r.lower - 1e-3 && tickT <= r.upper + 1e-3;
        float3 tickColor = active ? u.accentColor.rgb : u.trackColor.rgb;
        float tickAlpha = active ? u.accentColor.a : min(u.trackColor.a * 3.0, 1.0);
        col = lu_over(col, tickColor, lu_coverage(dTick) * tickAlpha * dim);
    }

    // Track
    float dTrack = lu_sdSegment(q, float2(x0, 0.0), float2(x1, 0.0), w);
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dTrack) * u.trackColor.a * dim);

    // Fill + glow
    float dFill = lu_sdSegment(q, float2(lowerX, 0.0), float2(upperX, 0.0), w * (1.0 + 0.35 * r.rangePressed));
    float gain = 0.3 + 0.3 * u.hover + 0.25 * max(r.lowerPressed, r.upperPressed) + 0.4 * r.rangePressed;
    float glow = exp(-max(dFill, 0.0) / (thumbR * 0.35)) * gain * dim * lu_glowFalloff(dFill, fillRoom);
    col = lu_over(col, u.accentColor.rgb, glow * 0.6 * u.accentColor.a);
    float3 fill = mix(u.accentColor.rgb, float3(1.0), 0.15 * r.rangePressed);
    col = lu_over(col, fill, lu_coverage(dFill) * u.accentColor.a * dim);

    // Thumbs: the one being dragged is drawn on top
    float2 lowerD = q - float2(lowerX, 0.0);
    float2 upperD = q - float2(upperX, 0.0);
    if (r.lowerPressed > r.upperPressed) {
        col = lu_rangeThumb(col, upperD, thumbR, r.upperPressed, u.hover, dim, thumbRoom, u);
        col = lu_rangeThumb(col, lowerD, thumbR, r.lowerPressed, u.hover, dim, thumbRoom, u);
    } else {
        col = lu_rangeThumb(col, lowerD, thumbR, r.lowerPressed, u.hover, dim, thumbRoom, u);
        col = lu_rangeThumb(col, upperD, thumbR, r.upperPressed, u.hover, dim, thumbRoom, u);
    }

    // Value labels: the active one takes the accent color
    float text = lu_sampleMask(labels, p, r.textRect) * r.hasText;
    float isLower = step(p.x, r.labelSplitX);
    float active = max(isLower * r.lowerPressed, (1.0 - isLower) * r.upperPressed);
    active = max(active, r.rangePressed);
    float3 textRGB = mix(float3(0.78, 0.8, 0.84), mix(u.accentColor.rgb, float3(1.0), 0.25), active);
    col = lu_over(col, textRGB, text * dim);

    return col;
}
