#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderTypes.h"
using namespace metal;

// MARK: - Common

struct LUVertexOut {
    float4 position [[position]];
};

// One oversized triangle covering the whole drawable.
vertex LUVertexOut lumen_fullscreen_vertex(uint vid [[vertex_id]]) {
    float2 uv = float2((vid << 1) & 2, vid & 2);
    LUVertexOut out;
    out.position = float4(uv * 2.0 - 1.0, 0.0, 1.0);
    return out;
}

// Anti-aliased coverage of a signed distance (1 inside, 0 outside).
static inline float lu_coverage(float d) {
    float w = max(fwidth(d), 1e-4);
    return 1.0 - smoothstep(-0.5 * w, 0.5 * w, d);
}

// Composite a straight-alpha color over a premultiplied destination.
static inline float4 lu_over(float4 dst, float3 rgb, float a) {
    return float4(rgb * a, a) + dst * (1.0 - a);
}

static inline float lu_sdCircle(float2 p, float r) {
    return length(p) - r;
}

static inline float lu_sdSegment(float2 p, float2 a, float2 b, float r) {
    float2 pa = p - a;
    float2 ba = b - a;
    float h = clamp(dot(pa, ba) / max(dot(ba, ba), 1e-6), 0.0, 1.0);
    return length(pa - ba * h) - r;
}

// Angle 0 points up, positive is clockwise.
static inline float2 lu_polar(float angle, float r) {
    return r * float2(sin(angle), cos(angle));
}

// Arc of radius r and half-thickness w between angles a0...a1, with round caps.
static inline float lu_sdArc(float2 p, float r, float w, float a0, float a1) {
    float a = atan2(p.x, p.y);
    if (a >= a0 && a <= a1) {
        return abs(length(p) - r) - w;
    }
    float d0 = length(p - lu_polar(a0, r));
    float d1 = length(p - lu_polar(a1, r));
    return min(d0, d1) - w;
}

// 0 at the view edge, 1 at `width` points inside. Used to fade soft
// effects (glow, halo, shadow) before they are clipped by the bounds.
static inline float lu_edgeFade(float2 p, float2 size, float width) {
    float2 e = 0.5 * size - abs(p);
    return smoothstep(0.0, width, min(e.x, e.y));
}

// MARK: - Slider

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
    float fade = lu_edgeFade(p, u.size, thumbR * 0.5);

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
    float glow = exp(-max(dFill, 0.0) / (thumbR * 0.35)) * glowGain * valueOn * dim * fade;
    col = lu_over(col, u.accentColor.rgb, glow * 0.6 * u.accentColor.a);
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dFill) * valueOn * u.accentColor.a * dim);

    // Thumb (shaded in screen space so light comes from above in both axes)
    float2 c = vertical ? float2(0.0, tx) : float2(tx, 0.0);
    float2 d = p - c;
    float r = thumbR * (1.0 + 0.06 * u.hover - 0.08 * u.pressed);

    float halo = exp(-max(length(d) - r, 0.0) / (thumbR * 0.35)) * (0.25 * u.hover + 0.35 * u.pressed) * dim * fade;
    col = lu_over(col, u.accentColor.rgb, halo * u.accentColor.a);

    float dShadow = lu_sdCircle(d + float2(0.0, r * 0.12), r);
    float shadow = (1.0 - smoothstep(-r * 0.05, r * 0.35, dShadow)) * 0.5 * fade;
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

// MARK: - Knob

static inline bool lu_inRect(float2 q, float4 r, float pad) {
    return all(q >= r.xy - pad) && all(q <= r.xy + r.zw + pad);
}

fragment float4 lumen_knob_fragment(LUVertexOut in [[stage_in]],
                                    constant LUControlUniforms &u [[buffer(0)]],
                                    constant LULabelInfo &labels [[buffer(1)]],
                                    constant float4 *labelRects [[buffer(2)]],
                                    texture2d<float> labelMask [[texture(0)]]) {
    // Centered coordinates in points, y up.
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float R = u.radius;
    float ringR = R * 0.84;
    float ringW = max(R * 0.055, 1.0);
    float bodyR = R * 0.64;
    float sweep = 0.75 * M_PI_F;

    float value = saturate(u.value);
    float aValue = mix(-sweep, sweep, value);
    float dim = mix(0.4, 1.0, u.enabled);
    float valueOn = smoothstep(0.0, 0.01, value);

    float4 col = float4(0.0);

    // Track
    float dTrack = lu_sdArc(p, ringR, ringW, -sweep, sweep);
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dTrack) * u.trackColor.a * dim);

    // Step ticks
    if (u.ticks >= 2.0) {
        float last = u.ticks - 1.0;
        float t = (atan2(p.x, p.y) + sweep) / (2.0 * sweep);
        float index = clamp(round(t * last), 0.0, last);
        float tickT = index / last;
        float2 tickDir = lu_polar(mix(-sweep, sweep, tickT), 1.0);
        float dTick = lu_sdSegment(p, tickDir * R * 0.93, tickDir * R * 0.99, max(R * 0.018, 0.6));
        bool active = tickT <= value + 1e-3;
        float3 tickColor = active ? u.accentColor.rgb : u.trackColor.rgb;
        float tickAlpha = active ? u.accentColor.a : min(u.trackColor.a * 3.0, 1.0);
        col = lu_over(col, tickColor, lu_coverage(dTick) * tickAlpha * dim);
    }

    // Value arc + glow
    float dValue = lu_sdArc(p, ringR, ringW, -sweep, aValue);
    float glowGain = 0.35 + 0.35 * u.hover + 0.3 * u.pressed;
    float glow = exp(-max(dValue, 0.0) / (R * 0.06)) * glowGain * valueOn * dim;
    col = lu_over(col, u.accentColor.rgb, glow * 0.6 * u.accentColor.a);
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dValue) * valueOn * u.accentColor.a * dim);

    // Drop shadow
    float dShadow = lu_sdCircle(p + float2(0.0, R * 0.04), bodyR);
    float shadow = (1.0 - smoothstep(-R * 0.02, R * 0.12, dShadow)) * 0.45;
    col = lu_over(col, float3(0.0), shadow);

    // Body
    float dBody = lu_sdCircle(p, bodyR);
    float3 body = u.bodyColor.rgb;
    float light = 0.5 + 0.5 * clamp(p.y / bodyR, -1.0, 1.0);
    body *= mix(0.78, 1.18, light);
    body *= 1.0 - 0.12 * u.pressed;
    float rim = smoothstep(-R * 0.06, 0.0, dBody);
    body = mix(body, body * 1.35, rim * 0.5);
    body *= mix(0.7, 1.0, dim);
    col = lu_over(col, saturate(body), lu_coverage(dBody) * u.bodyColor.a);

    // Indicator
    float2 dir = float2(sin(aValue), cos(aValue));
    float dInd = lu_sdSegment(p, dir * bodyR * 0.35, dir * bodyR * 0.82, max(R * 0.035, 0.75));
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dInd) * dim);

    // Labels
    if (labels.count > 0) {
        constexpr sampler maskSampler(filter::linear, address::clamp_to_zero);
        float2 q = in.position.xy / u.scale;
        float2 uv = in.position.xy / (u.size * u.scale);

        // Glow behind the active label
        if (labels.active >= 0 && labels.active < labels.count) {
            float glowR = 2.5;
            if (lu_inRect(q, labelRects[labels.active], glowR * 2.0)) {
                float2 texel = 1.0 / (u.size * u.scale);
                float sum = 0.0;
                for (int i = 0; i < 12; i++) {
                    float a = float(i) * (2.0 * M_PI_F / 12.0);
                    float2 o = float2(cos(a), sin(a)) * glowR * u.scale * texel;
                    sum += labelMask.sample(maskSampler, uv + o, level(0)).r;
                    sum += labelMask.sample(maskSampler, uv + o * 2.0, level(0)).r;
                }
                float glowText = (sum / 24.0) * (0.45 + 0.35 * u.hover + 0.2 * u.pressed);
                col = lu_over(col, labels.activeColor.rgb, glowText * labels.activeColor.a * dim);
            }
        }

        float coverage = labelMask.sample(maskSampler, uv, level(0)).r;
        if (coverage > 0.0) {
            int hit = -1;
            for (int i = 0; i < labels.count; i++) {
                if (lu_inRect(q, labelRects[i], 0.0)) {
                    hit = i;
                    break;
                }
            }
            float4 textColor = (hit >= 0 && hit == labels.active) ? labels.activeColor : labels.idleColor;
            col = lu_over(col, textColor.rgb, coverage * textColor.a * dim);
        }
    }

    return col;
}
