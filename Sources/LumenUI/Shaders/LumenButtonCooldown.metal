#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Cooldown button: ready, it is an accent-filled button. After a tap it goes
// dark and a line of light traces the border clockwise from the top while
// it waits; when the trace closes, the button fills and pulses once.
// progress = time left 0...1, phase = 1 while cooling, phaseTime = seconds in the state.
fragment float4 lumen_button_cooldown_fragment(LUVertexOut in [[stage_in]],
                                               constant LUControlUniforms &u [[buffer(0)]],
                                               constant LUButtonInfo &b [[buffer(1)]],
                                               texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float margin = 4.0;
    float2 hs = max(u.size * 0.5 - margin, float2(4.0));
    float r = min(b.cornerRadius, min(hs.x, hs.y));
    float d = lu_sdRoundBox(p, hs, r);
    float inside = lu_coverage(d);
    bool cooling = b.phase > 0.5;
    float3 accent = b.fillColor.rgb;

    float4 col = float4(0.0);

    // Readiness eases in after a cooldown
    float ready = cooling ? 0.0 : smoothstep(0.0, 0.35, b.phaseTime);
    float3 dark = u.bodyColor.rgb * 1.3 + 0.02;
    float3 face = mix(dark, accent, ready);
    face *= 1.0 - 0.08 * u.pressed;
    face *= 1.0 + 0.05 * u.hover;
    col = lu_over(col, saturate(face) * mix(0.7, 1.0, dim), inside);

    // Ready pulse: a ring that expands outward from the border
    if (!cooling && b.phaseTime < 0.8) {
        float k = b.phaseTime / 0.8;
        float ring = exp(-pow((d - k * margin) / 0.9, 2.0)) * (1.0 - k) * lu_glowFalloff(d, margin - 0.5);
        col = lu_over(col, accent, ring * dim);
    }

    if (cooling) {
        // Position along the border, 0 at the top centre, growing clockwise
        float2 q = p / max(hs, float2(1.0));
        float along = fract(0.25 - atan2(q.y, q.x) / (2.0 * M_PI_F));
        float done = 1.0 - saturate(b.progress);
        float lit = step(along, done);
        float band = exp(-pow(abs(d) / 1.1, 2.0));
        col = lu_over(col, u.trackColor.rgb, band * 0.6);
        col = lu_over(col, accent, band * lit * dim);
        // Bright head of the trace
        float head = exp(-pow((along - done) * 40.0, 2.0)) + exp(-pow((along - done + 1.0) * 40.0, 2.0));
        float headGlow = exp(-abs(d) / 2.5) * head * lu_glowFalloff(d, margin - 0.5);
        col = lu_over(col, mix(accent, float3(1.0), 0.5), saturate(headGlow) * dim);
    }

    float text = lu_sampleMask(title, p, b.textRect) * b.hasText;
    float3 textRGB = mix(b.textColor.rgb * 0.6, b.inkColor.rgb, ready);
    col = lu_over(col, textRGB, text * dim);

    return col;
}
