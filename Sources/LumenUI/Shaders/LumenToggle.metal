#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// u.value = animated on amount (0 = off, 1 = on).
fragment float4 lumen_toggle_fragment(LUVertexOut in [[stage_in]],
                                      constant LUControlUniforms &u [[buffer(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float on = saturate(u.value);
    float dim = mix(0.4, 1.0, u.enabled);

    // Track a little inside the frame, leaving room for the glow.
    float H = min(u.size.y, u.size.x * 0.56) * 0.76;
    float W = min(u.size.x * 0.86, H * 1.8);
    float halfLen = max(0.5 * W - 0.5 * H, 0.0);
    float fade = lu_edgeFade(p, u.size, H * 0.2);

    // Room between the track and the view edge. The glow follows the track's
    // capsule shape and reaches zero within that room, so it never meets the
    // square edges of the view.
    float room = max(min(0.5 * u.size.x - 0.5 * W, 0.5 * u.size.y - 0.5 * H) - 0.5, 0.5);

    float4 col = float4(0.0);

    // Track + glow
    float dTrack = lu_sdSegment(p, float2(-halfLen, 0.0), float2(halfLen, 0.0), 0.5 * H);
    float outside = max(dTrack, 0.0);
    float glowFalloff = 1.0 - smoothstep(0.0, room, outside);
    float glow = exp(-outside / max(min(H * 0.18, room * 0.6), 0.5))
               * glowFalloff * on * (0.35 + 0.25 * u.hover) * dim;
    col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a);

    float3 offTrack = u.trackColor.rgb;
    float offAlpha = min(u.trackColor.a * 1.8, 1.0);
    float3 trackRGB = mix(offTrack, u.accentColor.rgb, on);
    float trackA = mix(offAlpha, u.accentColor.a, on);
    float inner = smoothstep(-0.5 * H, 0.0, dTrack);
    trackRGB *= mix(0.85, 1.0, inner);
    col = lu_over(col, trackRGB * mix(0.7, 1.0, dim), lu_coverage(dTrack) * trackA);

    // Thumb: stretches toward the middle while pressed
    float tr = 0.5 * H - H * 0.09;
    float cx = mix(-halfLen, halfLen, on);
    float stretch = H * 0.14 * u.pressed;
    float towardCenter = (cx > 0.0) ? -1.0 : 1.0;
    float2 a = float2(cx, 0.0);
    float2 b = float2(cx + towardCenter * stretch, 0.0);
    float2 thumbCenter = 0.5 * (a + b);

    float dShadow = lu_sdSegment(p + float2(0.0, tr * 0.12), a, b, tr);
    float shadow = (1.0 - smoothstep(-tr * 0.05, tr * 0.4, dShadow)) * 0.45 * fade;
    col = lu_over(col, float3(0.0), shadow);

    float dThumb = lu_sdSegment(p, a, b, tr);
    float3 offThumb = u.bodyColor.rgb * 1.9 + 0.08;
    float3 thumb = mix(offThumb, float3(0.95), on);
    float light = 0.5 + 0.5 * clamp((p.y - thumbCenter.y) / tr, -1.0, 1.0);
    thumb *= mix(0.82, 1.08, light);
    thumb *= 1.0 - 0.08 * u.pressed;
    thumb *= mix(0.7, 1.0, dim);
    col = lu_over(col, saturate(thumb), lu_coverage(dThumb));

    float dDot = lu_sdCircle(p - thumbCenter, tr * 0.26);
    float3 dotRGB = mix(u.bodyColor.rgb * 1.2, u.accentColor.rgb, on);
    col = lu_over(col, dotRGB, lu_coverage(dDot) * mix(0.6, 1.0, on) * dim);

    return col;
}
