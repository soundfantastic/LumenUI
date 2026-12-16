#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Slide to confirm: a pill track with a thumb to drag to the end. The track
// fills behind the thumb, the title fades as the thumb covers it, and the
// thumb stretches like liquid while it moves fast. Once confirmed, the track
// fills with the done color and shows the confirmed title.
fragment float4 lumen_slide_button_fragment(LUVertexOut in [[stage_in]],
                                            constant LUControlUniforms &u [[buffer(0)]],
                                            constant LUSlideInfo &s [[buffer(1)]],
                                            texture2d<float> title [[texture(0)]],
                                            texture2d<float> doneTitle [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);

    float2 halfTrack = s.track.zw * 0.5;
    float2 trackC = s.track.xy + halfTrack;
    float radius = halfTrack.y;
    float dTrack = lu_sdRoundBox(p - trackC, halfTrack, radius);
    float inTrack = lu_coverageAA(dTrack, aa);

    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 trackRGB = u.bodyColor.rgb * (bodyLuma > 0.5 ? 0.93 : 0.8);
    col = lu_over(col, trackRGB, inTrack * u.bodyColor.a);

    float3 accent = u.accentColor.rgb;
    float3 doneRGB = s.doneColor.rgb;

    // Fill behind the thumb, then the whole track when done
    float thumbSize = s.track.w - 6.0;
    float fillRight = s.thumbX + thumbSize + 3.0;
    float fillRight2 = mix(fillRight, s.track.x + s.track.z, s.done);
    float inFill = step(p.x, fillRight2);
    float3 fillRGB = mix(accent, doneRGB, s.done);
    col = lu_over(col, fillRGB, inTrack * inFill * mix(0.32, 0.9, s.done) * dim);

    // Title, fading as the thumb slides over it
    if (s.hasText > 0.5) {
        float m = lu_sampleMask(title, p, s.textRect);
        float fade = saturate(1.0 - s.progress * 1.6) * (1.0 - s.done);
        col = lu_over(col, u.labelColor.rgb, m * fade * u.labelColor.a * dim);
    }
    if (s.hasDone > 0.5) {
        float m = lu_sampleMask(doneTitle, p, s.doneRect);
        col = lu_over(col, float3(1.0), m * smoothstep(0.4, 1.0, s.done));
    }

    // Thumb: a pill that stretches against its motion, hidden once done
    if (s.done < 0.999) {
        float r = thumbSize * 0.5;
        float stretch = s.stretch;
        float cx = s.thumbX + r - s.stretchSide * stretch * 0.5;
        float2 thumbHalf = float2(r + stretch * 0.5, r * (1.0 - 0.12 * saturate(stretch / 14.0)));
        float2 q = p - float2(cx, trackC.y);
        float dThumb = lu_sdRoundBox(q, thumbHalf, thumbHalf.y);
        float thumbA = lu_coverageAA(dThumb, aa) * (1.0 - s.done);
        float yN = saturate(q.y / r * 0.5 + 0.5);
        float3 thumbRGB = accent * mix(0.9, 1.1, yN) * (1.0 - 0.08 * u.pressed);
        col = lu_over(col, saturate(thumbRGB) * mix(0.6, 1.0, dim), thumbA);
        // Chevron
        float2 c = p - float2(s.thumbX + r + r * 0.08, trackC.y);
        float size = r * 0.32;
        float dChevron = min(lu_sdSegment(c, float2(-size * 0.5, size), float2(size * 0.5, 0.0), 1.1),
                             lu_sdSegment(c, float2(size * 0.5, 0.0), float2(-size * 0.5, -size), 1.1));
        col = lu_over(col, float3(1.0), lu_coverageAA(dChevron, aa) * thumbA);
    }

    // Rim
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(abs(dTrack) - 0.5, aa) * min(u.trackColor.a * 1.6, 1.0));
    return col;
}
