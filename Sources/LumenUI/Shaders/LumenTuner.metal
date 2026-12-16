#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Strobe tuner: three rows of stripes drift left (flat) or right (sharp) at
// a speed set by the cents deviation, and stand still in tune, when the
// window glows in the tune color. Note name and cents below.
fragment float4 lumen_tuner_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]],
                                     constant LUTunerInfo &t [[buffer(1)]],
                                     texture2d<float> note [[texture(0)]],
                                     texture2d<float> cents [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);

    float2 halfSize = u.size * 0.5 - 1.0;
    float d = lu_sdRoundBox(p, halfSize, min(14.0, halfSize.y));
    float inside = lu_coverageAA(d, aa);
    float4 col = float4(0.0);
    col = lu_over(col, u.bodyColor.rgb * mix(0.85, 1.0, dim), inside * u.bodyColor.a);

    float3 color = mix(u.accentColor.rgb, t.tuneColor.rgb, t.inTune);
    float2 sc = t.strobe.xy + t.strobe.zw * 0.5;
    float2 sh = t.strobe.zw * 0.5;
    float dS = lu_sdRoundBox(p - sc, sh, 10.0);
    float inStrobe = lu_coverageAA(dS, aa);

    // In-tune glow around the window
    col = lu_over(col, t.tuneColor.rgb, exp(-max(dS, 0.0) / 5.0) * lu_glowFalloff(max(dS, 0.0), 10.0)
                                        * 0.55 * t.inTune * step(0.0, dS) * inside * dim);

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    col = lu_over(col, u.bodyColor.rgb * (bodyLuma > 0.5 ? 0.9 : 0.6), inStrobe);

    // Stripes: coarse, medium and fine rows, each twice as fast as the last.
    float rowHeight = t.strobe.w / 3.0;
    int row = clamp(int((p.y - t.strobe.y) / rowHeight), 0, 2);
    float period = 28.0 / exp2(float(row));
    float x = p.x + t.offset * exp2(float(row));
    float wave = sin(2.0 * M_PI_F * x / period);
    float a = 2.0 * M_PI_F * aa / period * 1.5;
    float stripe = smoothstep(-a, a, wave);
    float rowY = fract((p.y - t.strobe.y) / rowHeight);
    float rowGap = smoothstep(0.0, 0.08, rowY) * smoothstep(1.0, 0.92, rowY);
    float edgeFade = smoothstep(0.0, 36.0, p.x - t.strobe.x) * smoothstep(0.0, 36.0, t.strobe.x + t.strobe.z - p.x);
    float alpha = (0.35 + 0.2 * float(2 - row)) * mix(0.15, 1.0, t.signal);
    col = lu_over(col, color, stripe * rowGap * edgeFade * alpha * inStrobe * dim);

    // Center mark
    float dCenter = abs(p.x - sc.x) - 0.6;
    col = lu_over(col, u.labelColor.rgb, lu_coverageAA(dCenter, aa) * 0.7 * inStrobe);

    // Flat and sharp arrows beside the window
    float arrowSize = min(sh.y * 0.35, 8.0);
    float flat = saturate(-t.cents / 15.0) * t.signal * (1.0 - t.inTune);
    float sharp = saturate(t.cents / 15.0) * t.signal * (1.0 - t.inTune);
    float2 leftTip = float2(t.strobe.x - 6.0, sc.y);
    float2 rightTip = float2(t.strobe.x + t.strobe.z + 6.0, sc.y);
    float dl = min(lu_sdSegment(p, leftTip + float2(-arrowSize, arrowSize), leftTip, 1.2),
                   lu_sdSegment(p, leftTip + float2(-arrowSize, -arrowSize), leftTip, 1.2));
    float dr = min(lu_sdSegment(p, rightTip + float2(arrowSize, arrowSize), rightTip, 1.2),
                   lu_sdSegment(p, rightTip + float2(arrowSize, -arrowSize), rightTip, 1.2));
    col = lu_over(col, u.accentColor.rgb, lu_coverageAA(dl, aa) * mix(0.15, 1.0, flat) * inside * dim);
    col = lu_over(col, u.accentColor.rgb, lu_coverageAA(dr, aa) * mix(0.15, 1.0, sharp) * inside * dim);

    if (t.hasNote > 0.5) {
        float m = lu_sampleMask(note, p, t.noteRect);
        float3 rgb = mix(u.labelColor.rgb, t.tuneColor.rgb, t.inTune);
        col = lu_over(col, rgb, m * mix(0.35, 1.0, t.signal) * inside * dim);
    }
    if (t.hasCents > 0.5) {
        float m = lu_sampleMask(cents, p, t.centsRect);
        col = lu_over(col, u.labelColor.rgb, m * 0.6 * t.signal * inside * dim);
    }

    float dRim = abs(d) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.6, 1.0));
    return col;
}
