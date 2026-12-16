#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Vectorscope (goniometer): a phosphor image of the stereo signal with
// persistence and bloom over a graticule, and a correlation meter below.
fragment float4 lumen_vectorscope_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LUVectorscopeInfo &v [[buffer(1)]],
                                           texture2d<float> phosphor [[texture(0)]],
                                           texture2d<float> labels [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float3 accent = u.accentColor.rgb;

    float2 halfSize = u.size * 0.5 - 1.0;
    float d = lu_sdRoundBox(p, halfSize, min(14.0, halfSize.y));
    float inside = lu_coverageAA(d, aa);
    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    col = lu_over(col, u.bodyColor.rgb * (bodyLuma > 0.5 ? 1.0 : 0.6), inside * u.bodyColor.a);

    float2 c = v.scope.xy;
    float r = v.scope.z;
    float2 q = p - c;

    // Graticule: circle, mid/side axes and the L and R diagonals
    float lineA = u.trackColor.a * 1.6;
    float dCircle = abs(length(q) - r) - 0.4;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dCircle, aa) * lineA * inside);
    float inCircle = step(length(q), r);
    float dAxes = min(abs(q.x), abs(q.y)) - 0.25;
    float dDiag = min(abs(q.x - q.y), abs(q.x + q.y)) * 0.7071 - 0.25;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dAxes, aa) * lineA * 0.8 * inCircle * inside);
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dDiag, aa) * lineA * 0.5 * inCircle * inside);

    // Phosphor with a little bloom
    constexpr sampler phosphorSampler(filter::linear, address::clamp_to_zero);
    float2 uv = q / (2.0 * r) + 0.5;
    uv.y = 1.0 - uv.y;
    float texel = 1.0 / float(phosphor.get_width());
    float core = phosphor.sample(phosphorSampler, uv, level(0)).r;
    float bloom = 0.0;
    for (int k = 0; k < 8; k++) {
        float angle = float(k) * M_PI_F * 0.25;
        bloom += phosphor.sample(phosphorSampler, uv + float2(cos(angle), sin(angle)) * texel * 2.5, level(0)).r;
    }
    bloom /= 8.0;
    float light = saturate(core * 1.1 + bloom * 0.8);
    col = lu_over(col, mix(accent, float3(1.0), core * core * 0.5), light * inside * dim);

    // Correlation meter: -1 (out of phase) ... +1 (mono)
    float halfMeter = v.meterWidth * 0.5;
    float dTrack = lu_sdRoundBox(p - float2(c.x, v.meterY), float2(halfMeter, 2.5), 2.5);
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dTrack, aa) * min(u.trackColor.a * 2.0, 1.0) * inside);
    float markerX = c.x + v.correlation * (halfMeter - 3.0);
    float3 markerRGB = v.correlation < 0.0 ? float3(1.0, 0.36, 0.3) : accent;
    float dFill = lu_sdRoundBox(p - float2((c.x + markerX) * 0.5, v.meterY), float2(abs(markerX - c.x) * 0.5, 2.5), 2.0);
    col = lu_over(col, markerRGB, lu_coverageAA(dFill, aa) * 0.5 * inside * dim);
    float dMarker = lu_sdRoundBox(p - float2(markerX, v.meterY), float2(1.5, 6.0), 1.5);
    col = lu_over(col, markerRGB, lu_coverageAA(dMarker, aa) * inside * dim);
    float dMid = abs(p.x - c.x) - 0.4;
    col = lu_over(col, u.labelColor.rgb, lu_coverageAA(dMid, aa) * step(abs(p.y - v.meterY), 5.0) * 0.4 * inside);

    if (v.hasLabels > 0.5) {
        float m = lu_sampleMask(labels, p, v.labelRect);
        col = lu_over(col, u.labelColor.rgb, m * 0.5 * u.labelColor.a * dim);
    }

    float dRim = abs(d) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.6, 1.0));
    return col;
}
