#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

static inline float4 lu_slider(float2 p, constant LUControlUniforms &u, bool vertical) {
    // q: x along the track (min -> max), y across it.
    float2 q = vertical ? float2(p.y, p.x) : p;
    float L = vertical ? u.size.y : u.size.x;

    float thumbR = u.radius;
    float w = max(thumbR * 0.28, 1.5);
    float x0 = -0.5 * L + thumbR;
    float x1 = 0.5 * L - thumbR;

    float value = saturate(u.value);
    float tx = mix(x0, x1, value);
    float dim = mix(0.4, 1.0, u.enabled);
    float valueOn = smoothstep(0.0, 0.01, value);
    float S = vertical ? u.size.x : u.size.y;
    float fillRoom = 0.5 * S - w;

    float4 col = float4(0.0);

    // Step ticks
    if (u.ticks >= 2.0) {
        float last = u.ticks - 1.0;
        float index = clamp(round((q.x - x0) / max(x1 - x0, 1e-3) * last), 0.0, last);
        float tickT = index / last;
        float px = mix(x0, x1, tickT);
        float dTick = lu_sdSegment(q, float2(px, -thumbR * 0.72), float2(px, -thumbR * 0.95),
                                   max(thumbR * 0.05, 0.6));
        bool active = tickT <= value + 1e-3;
        float3 tickColor = active ? u.accentColor.rgb : u.trackColor.rgb;
        float tickAlpha = active ? u.accentColor.a : min(u.trackColor.a * 3.0, 1.0);
        col = lu_over(col, tickColor, lu_coverage(dTick) * tickAlpha * dim);
    }

    // Track
    float dTrack = lu_sdSegment(q, float2(x0, 0.0), float2(x1, 0.0), w);
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dTrack) * u.trackColor.a * dim);

    // Fill + glow
    float dFill = lu_sdSegment(q, float2(x0, 0.0), float2(tx, 0.0), w);
    float glowGain = 0.3 + 0.3 * u.hover + 0.3 * u.pressed;
    float glow = exp(-max(dFill, 0.0) / (thumbR * 0.35)) * glowGain * valueOn * dim
               * lu_glowFalloff(dFill, fillRoom);
    col = lu_over(col, u.accentColor.rgb, glow * 0.6 * u.accentColor.a);
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dFill) * valueOn * u.accentColor.a * dim);

    // Thumb (shaded in screen space so light comes from above in both axes)
    float2 c = vertical ? float2(0.0, tx) : float2(tx, 0.0);
    float2 d = p - c;
    float r = thumbR * (1.0 + 0.06 * u.hover - 0.08 * u.pressed);

    float thumbRoom = 0.5 * S - r;
    float halo = exp(-max(length(d) - r, 0.0) / (thumbR * 0.35)) * (0.25 * u.hover + 0.35 * u.pressed) * dim
               * lu_glowFalloff(length(d) - r, thumbRoom);
    col = lu_over(col, u.accentColor.rgb, halo * u.accentColor.a);

    float dShadow = lu_sdCircle(d + float2(0.0, r * 0.12), r);
    float shadow = (1.0 - smoothstep(-r * 0.05, r * 0.35, dShadow)) * 0.5
                 * lu_glowFalloff(dShadow, thumbRoom);
    col = lu_over(col, float3(0.0), shadow);

    float dBody = lu_sdCircle(d, r);
    float3 body = u.bodyColor.rgb;
    float light = 0.5 + 0.5 * clamp(d.y / r, -1.0, 1.0);
    body *= mix(0.78, 1.18, light);
    body *= 1.0 - 0.12 * u.pressed;
    float rim = smoothstep(-r * 0.12, 0.0, dBody);
    body = mix(body, body * 1.35, rim * 0.5);
    body *= mix(0.7, 1.0, dim);
    col = lu_over(col, saturate(body), lu_coverage(dBody) * u.bodyColor.a);

    float dDot = lu_sdCircle(d, r * 0.3);
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dDot) * u.accentColor.a * dim);

    return col;
}

fragment float4 lumen_slider_fragment(LUVertexOut in [[stage_in]],
                                      constant LUControlUniforms &u [[buffer(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    return lu_slider(p, u, false);
}

fragment float4 lumen_slider_vertical_fragment(LUVertexOut in [[stage_in]],
                                               constant LUControlUniforms &u [[buffer(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    return lu_slider(p, u, true);
}
