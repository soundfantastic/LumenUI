#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Multichannel level meter: segmented or smooth, vertical or horizontal,
// with warning / clip zones, peak hold and a clip light per channel.
fragment float4 lumen_meter_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]],
                                     constant LUMeterInfo &meter [[buffer(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.4, 1.0, u.enabled);
    float2 halfSize = u.size * 0.5 - 1.0;
    float corner = min(6.0, min(halfSize.x, halfSize.y) * 0.3);
    float fade = lu_edgeFade(p, u.size, 3.0);

    float left = meter.area.x;
    float bottom = meter.area.y;
    float right = meter.area.z;
    float top = meter.area.w;
    bool vertical = meter.vertical == 1;

    // along: 0 at the quiet end; across: 0 at the first channel's edge.
    float along = vertical ? p.y - bottom : p.x - left;
    float across = vertical ? p.x - left : top - p.y;
    float L = vertical ? top - bottom : right - left;
    float A = vertical ? right - left : top - bottom;

    int channels = clamp(meter.channels, 1, 8);
    float gap = clamp(A * 0.06, 1.0, 3.0);
    float clipLen = meter.clipLight;
    float meterLen = max(L - (clipLen > 0.0 ? clipLen + gap : 0.0), 1.0);

    float laneW = max((A - gap * float(channels - 1)) / float(channels), 1.0);
    float pitch = laneW + gap;
    int ch = clamp(int(floor(across / pitch)), 0, channels - 1);
    float localAcross = across - float(ch) * pitch;
    float dAcross = max(-localAcross, localAcross - laneW);

    float level = saturate(meter.levels[ch]);
    float peak = saturate(meter.peaks[ch]);
    float clip = saturate(meter.clips[ch]);

    float4 col = float4(0.0);

    // Housing
    float dBox = lu_sdRoundBox(p, halfSize, corner);
    float inside = lu_coverage(dBox);
    col = lu_over(col, u.bodyColor.rgb * 0.4 * mix(0.7, 1.0, dim), inside * u.bodyColor.a);

    // Zone color at this position
    float t = along / meterLen;
    float3 zone = t < meter.warnStart ? u.accentColor.rgb
                : (t < meter.clipStart ? meter.warnColor.rgb : meter.clipColor.rgb);

    // Lane shape (and segment gaps)
    float dAlong = max(-along, along - meterLen);
    float lit;
    if (meter.segments > 0) {
        float segments = float(meter.segments);
        float segLen = meterLen / segments;
        float segIndex = clamp(floor(t * segments), 0.0, segments - 1.0);
        float local = t * segments - segIndex;
        float dSeg = (abs(local - 0.5) - 0.5 * 0.72) * segLen;
        dAlong = max(dAlong, dSeg);
        float segCenter = (segIndex + 0.5) / segments;
        lit = step(segCenter, level);
        float peakSeg = clamp(floor(peak * segments - 0.5), 0.0, segments - 1.0);
        float isPeak = step(abs(segIndex - peakSeg), 0.5) * step(0.5 / segments, peak);
        lit = max(lit, isPeak * 0.9);
    } else {
        lit = 1.0 - smoothstep(-0.5, 0.5, along - level * meterLen);
    }
    float dLane = max(dAcross, dAlong);
    float laneCov = lu_coverage(dLane);

    // Unlit lane
    col = lu_over(col, zone * 0.16 + 0.02, laneCov * dim);

    // Glow around the lit part
    float glowDist = max(dAcross, along - level * meterLen);
    float glow = exp(-max(glowDist, 0.0) / (laneW * 0.6 + 2.0)) * step(0.001, level) * 0.35 * fade;
    col = lu_over(col, zone, glow * inside * dim);

    // Lit lane, brighter toward the center of the lane
    float centerT = 1.0 - abs(localAcross / laneW - 0.5) * 2.0;
    float3 litRGB = zone * mix(0.75, 1.15, centerT);
    col = lu_over(col, saturate(litRGB), laneCov * lit * dim);

    // Peak hold line (smooth mode)
    if (meter.segments == 0) {
        float dPeak = max(dAcross, abs(along - peak * meterLen) - 1.0);
        float3 peakZone = peak < meter.warnStart ? u.accentColor.rgb
                        : (peak < meter.clipStart ? meter.warnColor.rgb : meter.clipColor.rgb);
        col = lu_over(col, mix(peakZone, float3(1.0), 0.4), lu_coverage(dPeak) * step(0.002, peak) * dim);
    }

    // Clip light
    if (clipLen > 0.0) {
        float start = meterLen + gap;
        float dClipAlong = max(start - along, along - L);
        float dClip = max(dAcross, dClipAlong);
        float3 clipRGB = mix(meter.clipColor.rgb * 0.18 + 0.02, meter.clipColor.rgb * 1.1, clip);
        float clipGlow = exp(-max(dClip, 0.0) / (laneW * 0.5 + 2.0)) * clip * 0.6 * fade;
        col = lu_over(col, meter.clipColor.rgb, clipGlow * inside * dim);
        col = lu_over(col, saturate(clipRGB), lu_coverage(dClip) * dim);
    }

    return col;
}
