#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Clockwise angle from the top, 0...2pi.
static inline float lu_clockAngle(float2 p) {
    float a = atan2(p.x, p.y);
    return a < 0.0 ? a + 2.0 * M_PI_F : a;
}

// Progress ring. u.value = displayed progress 0...1.
fragment float4 lumen_progress_fragment(LUVertexOut in [[stage_in]],
                                        constant LUControlUniforms &u [[buffer(0)]],
                                        constant LUProgressInfo &ring [[buffer(1)]],
                                        texture2d<float> digits [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.4, 1.0, u.enabled);
    float t = ring.lineWidth;
    float outer = 0.5 * min(u.size.x, u.size.y);
    // Leave room around the ring so the glow can fade out on its own.
    float R = outer - max(t * 0.75, 3.0);
    float rc = R - 0.5 * t;

    float len = length(p);
    // Round falloff: glow reaches zero on the inscribed circle, never at the
    // square edges of the view.
    float fade = 1.0 - smoothstep(rc + 0.5 * t, outer - 0.5, len);
    float a = lu_clockAngle(p);
    float dRing = abs(len - rc) - 0.5 * t;

    float4 col = float4(0.0);

    // Track
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dRing) * u.trackColor.a * dim);

    if (ring.indeterminate < 0.5) {
        // Determinate arc from the top, clockwise
        float v = saturate(u.value);
        float end = v * 2.0 * M_PI_F;
        float2 startCap = float2(0.0, rc);
        float2 endCap = rc * float2(sin(end), cos(end));

        float dArc = a <= end ? dRing
                              : min(length(p - startCap), length(p - endCap)) - 0.5 * t;
        float on = step(0.0005, v);

        float along = saturate(a / max(end, 1e-4));
        float3 arcRGB = u.accentColor.rgb * mix(0.55, 1.1, a <= end ? along : 1.0);

        float tipGlow = exp(-max(length(p - endCap) - 0.5 * t, 0.0) / (t * 0.9)) * 0.6 * on;
        float bodyGlow = exp(-max(dArc, 0.0) / (t * 0.6)) * 0.25 * on;
        float complete = smoothstep(0.98, 1.0, v);
        float completeGlow = exp(-max(dRing, 0.0) / (t * 0.8)) * 0.3 * complete;
        float glow = (tipGlow * (1.0 - complete) + bodyGlow + completeGlow) * fade;
        col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * dim);

        col = lu_over(col, saturate(arcRGB), lu_coverage(dArc) * on * u.accentColor.a * dim);

        // Bright tip
        float dTip = length(p - endCap) - 0.5 * t * 0.55;
        col = lu_over(col, mix(u.accentColor.rgb, float3(1.0), 0.5),
                      lu_coverage(dTip) * on * (1.0 - complete) * 0.8 * dim);
    } else {
        // Comet: bright head, tapering tail behind it
        float head = ring.headAngle;
        float tail = max(ring.tailLength, 0.1);
        float behind = fmod(head - a + 4.0 * M_PI_F, 2.0 * M_PI_F);
        float k = 1.0 - saturate(behind / tail);
        float strength = pow(k, 1.6) * step(behind, tail);
        float halfWidth = 0.5 * t * (0.3 + 0.7 * k);
        float dTail = abs(len - rc) - halfWidth;

        float2 headPoint = rc * float2(sin(head), cos(head));
        float dHead = length(p - headPoint) - 0.5 * t;

        float glow = (exp(-max(dHead, 0.0) / (t * 0.9)) * 0.6
                      + exp(-max(dTail, 0.0) / (t * 0.6)) * 0.3 * strength) * fade;
        col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * dim);

        float3 tailRGB = u.accentColor.rgb * mix(0.5, 1.1, k);
        col = lu_over(col, saturate(tailRGB), lu_coverage(dTail) * strength * u.accentColor.a * dim);
        col = lu_over(col, mix(u.accentColor.rgb, float3(1.0), 0.35), lu_coverage(dHead) * dim);
    }

    // Percentage text from the digit atlas
    if (ring.glyphCount > 0) {
        constexpr sampler atlasSampler(filter::linear, address::clamp_to_edge);
        float total = float(ring.glyphCount) * ring.cellWidth;
        float2 q = p - float2(-0.5 * total, -0.5 * ring.cellHeight);
        float inText = step(0.0, q.x) * step(q.x, total) * step(0.0, q.y) * step(q.y, ring.cellHeight);
        int index = clamp(int(floor(q.x / ring.cellWidth)), 0, ring.glyphCount - 1);
        float local = clamp(q.x / ring.cellWidth - float(index), 0.01, 0.99);
        int cell = ring.glyphs[index];
        float2 uv = float2((float(cell) + local) / ring.atlasCells, 1.0 - q.y / ring.cellHeight);
        float coverage = digits.sample(atlasSampler, uv, level(0)).r * inText * step(0.0, float(cell));
        col = lu_over(col, u.labelColor.rgb, coverage * dim);
    }

    return col;
}
