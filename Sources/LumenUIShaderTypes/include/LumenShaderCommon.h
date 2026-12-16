#ifndef LumenShaderCommon_h
#define LumenShaderCommon_h

// Shared Metal helpers for all Lumen control shaders.
// Guarded so the C target (imported by Swift) sees nothing here.
#ifdef __METAL_VERSION__

#include <metal_stdlib>
#include "LumenShaderTypes.h"
using namespace metal;

struct LUVertexOut {
    float4 position [[position]];
};

// Anti-aliased coverage of a signed distance (1 inside, 0 outside).
static inline float lu_coverage(float d) {
    float w = max(fwidth(d), 1e-4);
    return 1.0 - smoothstep(-0.5 * w, 0.5 * w, d);
}

// Coverage with a fixed anti-aliasing width (one pixel, in the distance's
// units, e.g. 1.0 / u.scale for distances in points). Needs no derivatives,
// so it may be used inside branches, which lets shaders skip work far from
// a shape. Exact for distance fields with gradient length 1.
static inline float lu_coverageAA(float d, float aa) {
    return 1.0 - smoothstep(-0.5 * aa, 0.5 * aa, d);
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

// Rounded box centered at the origin.
static inline float lu_sdRoundBox(float2 p, float2 halfSize, float r) {
    float2 q = abs(p) - halfSize + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

// Coverage from a mask texture laid over `rect` (x, y bottom-left, width,
// height; points, y up). Zero outside the rect.
static inline float lu_sampleMask(texture2d<float> mask, float2 p, float4 rect) {
    constexpr sampler maskSampler(filter::linear, address::clamp_to_zero);
    float2 uv = (p - rect.xy) / max(rect.zw, float2(1e-3));
    uv.y = 1.0 - uv.y;
    return mask.sample(maskSampler, uv, level(0)).r;
}

// HSV (all 0...1) to RGB.
static inline float3 lu_hsv(float h, float s, float v) {
    float3 k = fmod(float3(5.0, 3.0, 1.0) + h * 6.0, 6.0);
    return v - v * s * clamp(min(k, 4.0 - k), 0.0, 1.0);
}

// Smooth union of two distances: shapes melt together within `k` points.
static inline float lu_smin(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / max(k, 1e-4);
    return min(a, b) - h * h * k * 0.25;
}

// Fades a soft effect (glow, halo, shadow) to zero within `room` points
// outside the shape that casts it. The effect keeps the shape's outline and
// ends before the view edge, instead of being cut into a box.
static inline float lu_glowFalloff(float outside, float room) {
    return 1.0 - smoothstep(0.0, max(room, 0.5), max(outside, 0.0));
}

// 0 at the view edge, 1 at `width` points inside. Used to fade soft
// effects (glow, halo, shadow) before they are clipped by the bounds.
static inline float lu_edgeFade(float2 p, float2 size, float width) {
    float2 e = 0.5 * size - abs(p);
    return smoothstep(0.0, width, min(e.x, e.y));
}

#endif

#endif
