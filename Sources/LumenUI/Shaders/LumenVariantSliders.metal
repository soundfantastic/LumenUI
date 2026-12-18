#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Nine slider shapes sharing LUVariantSliderInfo. Each fragment draws its
// own track and thumb; labels come from two canvas masks (small labels in
// texture 0, the large value in texture 1).

#define LU_VS_SETUP \
    float2 p = in.position.xy / u.scale - u.size * 0.5; \
    p.y = -p.y; \
    float aa = 1.0 / u.scale; \
    float dim = mix(0.45, 1.0, u.enabled); \
    float4 col = float4(0.0); \
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722)); \
    float3 trackRGB = u.bodyColor.rgb * (bodyLuma > 0.5 ? 0.9 : 1.35) + 0.02; \
    float3 accent = u.accentColor.rgb; \
    float2 tc = s.track.xy + s.track.zw * 0.5; \
    float2 th = s.track.zw * 0.5; \
    (void)trackRGB; (void)accent; (void)tc; (void)th;

static inline float4 lu_vs_labels(float4 col, constant LUControlUniforms &u, constant LUVariantSliderInfo &s,
                                  float2 p, texture2d<float> labels, texture2d<float> value, float dim) {
    if (s.hasLabels > 0.5) {
        col = lu_over(col, u.labelColor.rgb, lu_sampleMask(labels, p, s.labelRect) * 0.6 * u.labelColor.a * dim);
    }
    if (s.hasValue > 0.5) {
        col = lu_over(col, u.labelColor.rgb, lu_sampleMask(value, p, s.valueRect) * u.labelColor.a * dim);
    }
    return col;
}

static inline float4 lu_vs_thumb(float4 col, float2 p, float2 c, float r, float3 rgb, float aa, float dim, float pressed) {
    float d = length(p - c) - r * (1.0 + 0.08 * pressed);
    float shadow = exp(-max(length(p - c - float2(0.0, -1.5)) - r, 0.0) / 2.5) * 0.35;
    col = lu_over(col, float3(0.0), shadow * step(0.0, d) * dim);
    float yN = saturate((p.y - c.y) / max(r, 1.0) * 0.5 + 0.5);
    col = lu_over(col, saturate(rgb * mix(0.88, 1.06, yN)) * mix(0.7, 1.0, dim), lu_coverageAA(d, aa));
    return col;
}

// 1 · Liquid: a bubble pushing through a tube of liquid. The tube bulges
// around the bubble and the liquid's surface sloshes after a release.
fragment float4 lumen_vslider_liquid_fragment(LUVertexOut in [[stage_in]],
                                              constant LUControlUniforms &u [[buffer(0)]],
                                              constant LUVariantSliderInfo &s [[buffer(1)]],
                                              texture2d<float> labels [[texture(0)]],
                                              texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    float tx = s.track.x + s.thumb * s.track.z;
    float dx = (p.x - tx) / max(th.y * 1.8, 1.0);
    float bulge = 1.0 + 0.45 * exp(-dx * dx);
    float halfH = th.y * bulge;
    float dTube = max(lu_sdRoundBox(float2(p.x - tc.x, 0.0), float2(th.x, 1.0), 0.0), abs(p.y - tc.y) - halfH);
    dTube = max(dTube, lu_sdRoundBox(p - tc, th + float2(0.0, th.y * 0.5), th.y));
    float inTube = lu_coverageAA(dTube, aa);
    col = lu_over(col, trackRGB, inTube);

    // Liquid behind the bubble, its surface sloshing
    float slosh = sin((p.x - s.track.x) * 0.12 - s.time * 9.0) * s.wobble * th.y * 0.6;
    float surface = tc.y + halfH * 0.55 + slosh;
    float liquid = step(p.x, tx) * smoothstep(surface + aa, surface - aa, p.y);
    float3 liquidRGB = accent * mix(0.75, 1.05, saturate((p.y - tc.y) / max(th.y, 1.0) * 0.5 + 0.5));
    col = lu_over(col, liquidRGB, liquid * inTube * 0.85 * dim);

    // Bubble
    float r = th.y * 1.05;
    float dBubble = length(p - float2(tx, tc.y)) - r;
    col = lu_over(col, mix(accent, float3(1.0), 0.82), lu_coverageAA(dBubble, aa) * 0.95 * dim);
    float2 hl = p - float2(tx - r * 0.3, tc.y + r * 0.35);
    col = lu_over(col, float3(1.0), exp(-dot(hl, hl) / max(r * r * 0.06, 0.5)) * dim);

    col = lu_over(col, float3(1.0), lu_coverageAA(abs(dTube) - 0.4, aa) * 0.1);
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}

// 2 · String: a taut string between two pegs. Dragging bends it into two
// straight runs toward the thumb; on release it vibrates and settles.
fragment float4 lumen_vslider_string_fragment(LUVertexOut in [[stage_in]],
                                              constant LUControlUniforms &u [[buffer(0)]],
                                              constant LUVariantSliderInfo &s [[buffer(1)]],
                                              texture2d<float> labels [[texture(0)]],
                                              texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    float2 a = float2(s.track.x, tc.y);
    float2 b = float2(s.track.x + s.track.z, tc.y);
    float tx = s.track.x + s.thumb * s.track.z;
    float2 k = float2(tx, tc.y + s.pull);

    // Played part lit, the rest dim
    float dLeft = lu_sdSegment(p, a, k, 1.1);
    float dRight = lu_sdSegment(p, k, b, 1.1);
    float3 brass = float3(0.85, 0.76, 0.55);
    col = lu_over(col, mix(brass, accent, 0.65), lu_coverageAA(dLeft, aa) * dim);
    col = lu_over(col, brass * 0.8, lu_coverageAA(dRight, aa) * dim);
    float glow = exp(-max(dLeft, 0.0) / 3.0) * step(0.0, dLeft) * 0.35 * lu_glowFalloff(dLeft, th.y + 20.0);
    col = lu_over(col, accent, glow * dim);

    // Pegs
    col = lu_over(col, float3(0.55, 0.58, 0.64), lu_coverageAA(length(p - a) - 4.0, aa));
    col = lu_over(col, float3(0.55, 0.58, 0.64), lu_coverageAA(length(p - b) - 4.0, aa));

    col = lu_vs_thumb(col, p, k, 8.5, accent, aa, dim, u.pressed);
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}

// 3 · Ruler: ticks slide under a fixed centre line; long ticks every
// majorEvery, fading toward the edges.
fragment float4 lumen_vslider_ruler_fragment(LUVertexOut in [[stage_in]],
                                             constant LUControlUniforms &u [[buffer(0)]],
                                             constant LUVariantSliderInfo &s [[buffer(1)]],
                                             texture2d<float> labels [[texture(0)]],
                                             texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    float base = tc.y - 16.0;
    float tickPos = s.offset + (p.x - tc.x) / s.tickSpacing;   // in ticks
    float nearest = round(tickPos);
    float dx = abs(tickPos - nearest) * s.tickSpacing;
    bool inRange = nearest >= 0.0 && nearest <= float(s.count);
    float isMajor = step(abs(fmod(nearest, s.majorEvery)), 0.5);
    float isMid = step(abs(fmod(nearest, s.majorEvery * 0.5)), 0.5);
    float len = isMajor > 0.5 ? 18.0 : (isMid > 0.5 ? 12.0 : 7.0);
    float width = isMajor > 0.5 ? 0.8 : 0.5;
    float inY = step(base, p.y) * step(p.y, base + len);
    float tick = (1.0 - smoothstep(width - aa, width + aa, dx)) * inY * (inRange ? 1.0 : 0.0);
    float fade = 1.0 - smoothstep(th.x * 0.4, th.x, abs(p.x - tc.x));
    col = lu_over(col, u.labelColor.rgb, tick * fade * mix(0.5, 0.9, isMajor) * dim);

    // Centre line with a marker pointing down at it
    float dLine = max(abs(p.x - tc.x) - 1.1, max(base - 2.0 - p.y, p.y - (base + 22.0)));
    col = lu_over(col, accent, lu_coverageAA(dLine, aa) * dim);
    float2 tip = p - float2(tc.x, base + 16.0);
    float dTip = max(abs(tip.x) * 1.2 - tip.y, tip.y - 6.0);
    col = lu_over(col, accent, lu_coverageAA(dTip, aa) * dim);
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}

// 4 · Stepped: stops with labels; the thumb springs between them and bumps
// up a little on each detent.
fragment float4 lumen_vslider_stepped_fragment(LUVertexOut in [[stage_in]],
                                               constant LUControlUniforms &u [[buffer(0)]],
                                               constant LUVariantSliderInfo &s [[buffer(1)]],
                                               texture2d<float> labels [[texture(0)]],
                                               texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    float x0 = s.track.x;
    float x1 = s.track.x + s.track.z;
    float tx = x0 + s.thumb * s.track.z;
    float dTrack = lu_sdRoundBox(p - tc, float2(th.x, 3.0), 3.0);
    col = lu_over(col, trackRGB, lu_coverageAA(dTrack, aa));
    float fillD = max(dTrack, p.x - tx);
    col = lu_over(col, accent, lu_coverageAA(fillD, aa) * dim);

    int n = max(s.count, 2);
    float stepW = (x1 - x0) / float(n - 1);
    int nearestStop = int(round((p.x - x0) / stepW));
    nearestStop = clamp(nearestStop, 0, n - 1);
    float sx = x0 + float(nearestStop) * stepW;
    float dDot = length(p - float2(sx, tc.y)) - 3.2;
    float3 dotRGB = nearestStop <= s.selected ? mix(accent, float3(1.0), 0.6) : trackRGB * 1.4;
    col = lu_over(col, dotRGB, lu_coverageAA(dDot, aa) * dim);

    if (s.hasLabels > 0.5) {
        float m = lu_sampleMask(labels, p, s.labelRect);
        bool chosen = nearestStop == s.selected;
        float3 rgb = chosen ? u.labelColor.rgb : u.labelColor.rgb * 0.6;
        col = lu_over(col, rgb, m * (chosen ? 1.0 : 0.55) * u.labelColor.a * dim);
    }

    float r = min(10.0, u.size.y * 0.2) * (1.0 + 0.25 * s.bump);
    col = lu_vs_thumb(col, p, float2(tx, tc.y), r, float3(0.93, 0.95, 0.98), aa, dim, u.pressed);
    return col;
}

// 5 · Scrubber: a seek bar drawn as the waveform; played part lit, a
// magnifying lens over the playhead while dragging.
static inline float lu_vs_wave(constant LUVariantSliderInfo &s, float x, float x0, float w) {
    float f = saturate((x - x0) / max(w, 1.0)) * float(s.count - 1);
    int i = int(floor(f));
    float t = f - float(i);
    return mix(s.samples[clamp(i, 0, s.count - 1)], s.samples[clamp(i + 1, 0, s.count - 1)], t);
}

fragment float4 lumen_vslider_scrubber_fragment(LUVertexOut in [[stage_in]],
                                                constant LUControlUniforms &u [[buffer(0)]],
                                                constant LUVariantSliderInfo &s [[buffer(1)]],
                                                texture2d<float> labels [[texture(0)]],
                                                texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    float x0 = s.track.x;
    float px = x0 + s.thumb * s.track.z;
    float columns = float(s.count);
    float colW = s.track.z / columns;

    // Bars, one per column with a small gap
    float local = fract((p.x - x0) / colW);
    float inColumn = step(0.12, local) * step(local, 0.88) * step(x0, p.x) * step(p.x, x0 + s.track.z);
    float level = lu_vs_wave(s, floor((p.x - x0) / colW) * colW + colW * 0.5 + x0, x0, s.track.z);
    float amp = max(level, 0.04) * th.y;
    float inBar = step(abs(p.y - tc.y), amp);
    float3 played = accent;
    float3 rest = trackRGB * 1.6;
    col = lu_over(col, p.x < px ? played : rest, inBar * inColumn * dim);

    // Playhead
    col = lu_over(col, float3(1.0), lu_coverageAA(max(abs(p.x - px) - 0.8, abs(p.y - tc.y) - th.y - 3.0), aa) * dim);

    // Lens over the playhead, four times closer
    if (s.drag > 0.01) {
        float R = min(u.size.y * 0.45, 30.0) * s.drag;
        float2 lc = float2(px, tc.y);
        float dLens = length(p - lc) - R;
        float inLens = lu_coverageAA(dLens, aa);
        if (inLens > 0.0) {
            float zx = px + (p.x - px) / 4.0;
            float zl = lu_vs_wave(s, zx, x0, s.track.z);
            float zAmp = max(zl, 0.04) * R * 0.75;
            float lensBar = step(abs(p.y - lc.y), zAmp);
            float3 lensRGB = zx < px ? played : rest;
            col = lu_over(col, float3(0.05, 0.05, 0.07), inLens);
            col = lu_over(col, lensRGB, lensBar * inLens * dim);
            col = lu_over(col, float3(1.0), lu_coverageAA(abs(p.x - px) - 0.6, aa) * inLens);
        }
        col = lu_over(col, float3(1.0), lu_coverageAA(abs(dLens) - 0.6, aa) * 0.6 * s.drag);
    }
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}

// 6 · Gradient: the track shows the gradient, the thumb the exact color
// under it, with a loupe above while dragging.
static inline float3 lu_vs_gradient(constant LUVariantSliderInfo &s, float t) {
    float3 c = s.colors[0].rgb;
    for (int i = 1; i < s.count && i < LU_VSLIDER_COLORS; i++) {
        float a = s.colors[i - 1].w;
        float b = s.colors[i].w;
        if (t >= a) { c = mix(s.colors[i - 1].rgb, s.colors[i].rgb, saturate((t - a) / max(b - a, 1e-4))); }
    }
    return c;
}

fragment float4 lumen_vslider_gradient_fragment(LUVertexOut in [[stage_in]],
                                                constant LUControlUniforms &u [[buffer(0)]],
                                                constant LUVariantSliderInfo &s [[buffer(1)]],
                                                texture2d<float> labels [[texture(0)]],
                                                texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    float dTrack = lu_sdRoundBox(p - tc, th, th.y);
    float t = saturate((p.x - s.track.x) / max(s.track.z, 1.0));
    col = lu_over(col, lu_vs_gradient(s, t) * mix(0.6, 1.0, dim), lu_coverageAA(dTrack, aa));
    col = lu_over(col, float3(1.0), lu_coverageAA(abs(dTrack) - 0.4, aa) * 0.15);

    float tx = s.track.x + s.thumb * s.track.z;
    float3 picked = lu_vs_gradient(s, s.thumb);
    float r = th.y + 4.0;
    col = lu_vs_thumb(col, p, float2(tx, tc.y), r, float3(1.0), aa, dim, u.pressed);
    col = lu_over(col, picked, lu_coverageAA(length(p - float2(tx, tc.y)) - (r - 3.0), aa));

    // Loupe with a short stem
    if (s.drag > 0.01) {
        float R = min(r * 1.5, 16.0) * s.drag;
        float2 lc = float2(tx, tc.y + r + 4.0 + R);
        float2 q = p - float2(tx, tc.y + r + 2.0);
        float dStem = max(abs(q.x) - (1.0 - q.y / (R + 4.0)) * 6.0 * s.drag, max(-q.y, q.y - R));
        float dLoupe = min(length(p - lc) - R, dStem);
        col = lu_over(col, float3(0.0), exp(-max(dLoupe, 0.0) / 3.0) * 0.3 * step(0.0, dLoupe) * s.drag);
        col = lu_over(col, float3(1.0), lu_coverageAA(dLoupe, aa));
        col = lu_over(col, picked, lu_coverageAA(length(p - lc) - (R - 3.0), aa));
    }
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}

// 7 · Arc: a slider bent into a 234° arc with a glowing trail and the value
// in the middle. track = centre x, centre y, radius, stroke.
fragment float4 lumen_vslider_arc_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LUVariantSliderInfo &s [[buffer(1)]],
                                           texture2d<float> labels [[texture(0)]],
                                           texture2d<float> value [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 trackRGB = u.bodyColor.rgb * (bodyLuma > 0.5 ? 0.9 : 1.35) + 0.02;
    float3 accent = u.accentColor.rgb;

    float2 c = s.track.xy;
    float R = s.track.z;
    float w = s.track.w;
    float2 q = p - c;
    // Angle measured clockwise from the start (lower left), in 0...1 of the sweep
    float start = M_PI_F * 0.85;
    float sweep = M_PI_F * 1.3;
    float angle = atan2(-q.y, q.x);                 // clockwise, y down
    float rel = angle - start;
    rel = rel < -(2.0 * M_PI_F - sweep) * 0.5 ? rel + 2.0 * M_PI_F : rel;
    float t = rel / sweep;
    float ring = abs(length(q) - R) - w * 0.5;
    // Round caps
    float2 pa = c + float2(cos(start), -sin(start)) * R;
    float2 pb = c + float2(cos(start + sweep), -sin(start + sweep)) * R;
    float inSweep = step(0.0, t) * step(t, 1.0);
    float dTrack = min(mix(1e3, ring, inSweep), min(length(p - pa), length(p - pb)) - w * 0.5);
    col = lu_over(col, trackRGB, lu_coverageAA(dTrack, aa));

    float va = start + sweep * s.thumb;
    float2 pv = c + float2(cos(va), -sin(va)) * R;
    float inFill = step(0.0, t) * step(t, s.thumb);
    float dFill = min(mix(1e3, ring, inFill), min(length(p - pa), length(p - pv)) - w * 0.5);
    float glow = exp(-max(dFill, 0.0) / 6.0) * step(0.0, dFill) * 0.5 * lu_glowFalloff(dFill, 14.0);
    col = lu_over(col, accent, glow * dim);
    col = lu_over(col, accent, lu_coverageAA(dFill, aa) * dim);

    col = lu_vs_thumb(col, p, pv, w * 0.95 + 1.0, float3(0.93, 0.95, 0.98), aa, dim, u.pressed);
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}

// 8 · Bipolar: lights from the centre outward, warm to the left and accent
// to the right; flashes as it catches at zero.
fragment float4 lumen_vslider_bipolar_fragment(LUVertexOut in [[stage_in]],
                                               constant LUControlUniforms &u [[buffer(0)]],
                                               constant LUVariantSliderInfo &s [[buffer(1)]],
                                               texture2d<float> labels [[texture(0)]],
                                               texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    float dTrack = lu_sdRoundBox(p - tc, float2(th.x, 3.5), 3.5);
    col = lu_over(col, trackRGB, lu_coverageAA(dTrack, aa));
    float tx = s.track.x + s.thumb * s.track.z;
    float lo = min(tc.x, tx);
    float hi = max(tc.x, tx);
    float fillD = max(dTrack, max(lo - p.x, p.x - hi));
    float3 warm = float3(1.0, 0.6, 0.3);
    float3 fill = tx < tc.x ? warm : accent;
    col = lu_over(col, fill, lu_coverageAA(fillD, aa) * dim);

    // Centre mark, flashing on the catch
    float dMark = max(abs(p.x - tc.x) - 0.9, abs(p.y - tc.y) - 10.0);
    col = lu_over(col, u.labelColor.rgb, lu_coverageAA(dMark, aa) * (0.45 + 0.55 * s.bump) * dim);
    float flash = exp(-length(p - tc) / 8.0) * s.bump * 0.6;
    col = lu_over(col, accent, flash * dim);

    col = lu_vs_thumb(col, p, float2(tx, tc.y), 10.0 * (1.0 + 0.15 * s.bump), float3(0.93, 0.95, 0.98), aa, dim, u.pressed);
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}

// 9 · Bars: rising bars that light one by one, cool to hot, popping as
// they switch on. samples[i] = pop of bar i.
fragment float4 lumen_vslider_bars_fragment(LUVertexOut in [[stage_in]],
                                            constant LUControlUniforms &u [[buffer(0)]],
                                            constant LUVariantSliderInfo &s [[buffer(1)]],
                                            texture2d<float> labels [[texture(0)]],
                                            texture2d<float> value [[texture(1)]]) {
    LU_VS_SETUP
    int n = max(s.count, 2);
    float gap = 4.0;
    float bw = (s.track.z - gap * float(n - 1)) / float(n);
    int i = int(floor((p.x - s.track.x) / (bw + gap)));
    if (i < 0 || i >= n) { return lu_vs_labels(col, u, s, p, labels, value, dim); }
    float bx = s.track.x + float(i) * (bw + gap) + bw * 0.5;
    float k = float(i) / float(n - 1);
    float hgt = mix(0.18, 1.0, k) * s.track.w;
    float pop = s.samples[i];
    float sc = 1.0 + 0.18 * pop;
    float2 half2 = float2(bw * 0.5 * sc, hgt * 0.5 * sc);
    float bottom = s.track.y;
    float dBar = lu_sdRoundBox(p - float2(bx, bottom + hgt * 0.5 * sc), half2, min(2.5, bw * 0.3));
    bool lit = (float(i) + 0.5) / float(n) <= s.value + 0.5 / float(n) - 1e-4;
    float hot = saturate((k - 0.55) / 0.45);
    float3 onRGB = mix(accent, mix(float3(1.0, 0.75, 0.3), float3(1.0, 0.32, 0.28), saturate(hot * 2.0 - 1.0)), hot);
    onRGB = mix(onRGB, float3(1.0), pop * 0.3);
    col = lu_over(col, lit ? onRGB * mix(0.6, 1.0, dim) : trackRGB, lu_coverageAA(dBar, aa));
    if (lit) {
        float glow = exp(-max(dBar, 0.0) / 3.0) * step(0.0, dBar) * 0.25 * lu_glowFalloff(dBar, gap * 0.5 + 0.5);
        col = lu_over(col, onRGB, glow * dim);
    }
    return lu_vs_labels(col, u, s, p, labels, value, dim);
}
