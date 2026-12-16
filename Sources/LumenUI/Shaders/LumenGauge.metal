#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

static inline float lu_hash11(float n) {
    return fract(sin(n * 127.1) * 43758.5453);
}

// Liquid gauge: glass container, two wave layers, rising bubbles, a bright
// surface line and a percentage that changes color where the liquid covers it.
fragment float4 lumen_gauge_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]],
                                     constant LUGaugeInfo &g [[buffer(1)]],
                                     texture2d<float> label [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float2 hs = u.size * 0.5 - 1.5;
    bool circle = g.shape > 0.5;
    float R = min(hs.x, hs.y);

    // Container and its interior (inside the glass wall)
    float wall = max(min(hs.x, hs.y) * 0.05, 2.0);
    float dContainer = circle ? length(p) - R
                              : lu_sdRoundBox(p, hs, min(g.cornerRadius, min(hs.x, hs.y)));
    float dInner = dContainer + wall;
    float inner = lu_coverage(dInner);

    float2 innerHalf = circle ? float2(R - wall) : hs - wall;
    float bottom = -innerHalf.y;
    float height = 2.0 * innerHalf.y;
    float width = 2.0 * innerHalf.x;

    float4 col = float4(0.0);

    // Glass body
    float3 glass = u.bodyColor.rgb * 0.45 + 0.03;
    col = lu_over(col, glass, lu_coverage(dContainer));

    // Surfaces: a lighter back wave and the main front wave
    float level = bottom + saturate(g.level) * height;
    float k1 = 2.0 * M_PI_F / max(width * 0.9, 1.0);
    float k2 = 2.0 * M_PI_F / max(width * 0.55, 1.0);
    float front = level + g.tilt * p.x
                + g.amplitude * (0.6 * sin(p.x * k1 + g.phase * 2.1) + 0.4 * sin(p.x * k2 - g.phase * 1.3));
    float back = level + g.tilt * p.x + g.amplitude * 0.35
               + g.amplitude * (0.6 * sin(p.x * k1 * 0.8 - g.phase * 1.7 + 1.9) + 0.4 * sin(p.x * k2 * 1.2 + g.phase * 1.1));

    // Keep the empty / full ends flat so a 0% or 100% gauge looks settled
    float settle = smoothstep(0.0, 0.04, g.level) * (1.0 - smoothstep(0.96, 1.0, g.level));
    front = mix(level, front, settle);
    back = mix(level, back, settle);

    float backCov = lu_coverage(p.y - back) * inner;
    col = lu_over(col, u.accentColor.rgb * 0.5, backCov * 0.55 * u.accentColor.a * dim);

    float dSurface = p.y - front;
    float liquid = lu_coverage(dSurface) * inner;
    float depth = saturate((p.y - bottom) / max(height, 1.0));
    float3 liquidRGB = u.accentColor.rgb * mix(0.6, 1.05, depth);
    col = lu_over(col, liquidRGB * mix(0.6, 1.0, dim), liquid * u.accentColor.a);

    // Bubbles rising through the liquid
    for (int i = 0; i < 7; i++) {
        float fi = float(i);
        float bx = (lu_hash11(fi + 1.0) - 0.5) * width * 0.8;
        float speed = 0.08 + 0.1 * lu_hash11(fi + 7.0);
        float rise = fract(g.phase * speed + lu_hash11(fi + 3.0));
        float by = bottom + rise * max(level - bottom, 0.0);
        float br = max(min(hs.x, hs.y) * (0.018 + 0.02 * lu_hash11(fi + 11.0)), 0.8);
        float wobble = sin(g.phase * 3.0 + fi) * br * 1.5;
        float dBubble = abs(length(p - float2(bx + wobble, by)) - br) - 0.5;
        col = lu_over(col, float3(1.0), lu_coverage(dBubble) * 0.35 * liquid * (1.0 - rise * 0.6));
    }

    // Bright line along the surface
    float line = exp(-abs(dSurface) / 1.2) * 0.45 * inner * step(0.001, g.level);
    col = lu_over(col, mix(u.accentColor.rgb, float3(1.0), 0.6), line * dim);

    // Glass highlight on the left
    float sheenX = (p.x + innerHalf.x * 0.55) / max(innerHalf.x * 0.12, 1.0);
    float sheen = exp(-sheenX * sheenX) * 0.1 * inner;
    col = lu_over(col, float3(1.0), sheen);

    // Wall
    float dWall = abs(dContainer + wall * 0.5) - wall * 0.5;
    float wallLight = 0.5 + 0.5 * clamp(p.y / max(hs.y, 1.0), -1.0, 1.0);
    col = lu_over(col, u.trackColor.rgb * mix(0.8, 1.6, wallLight),
                  lu_coverage(dWall) * min(u.trackColor.a * 2.5, 1.0) * dim);

    // Percentage: light over the empty part, ink over the liquid
    float text = lu_sampleMask(label, p, g.textRect) * g.hasText;
    float3 textRGB = mix(mix(u.accentColor.rgb, float3(1.0), 0.6), g.inkColor.rgb, liquid);
    col = lu_over(col, textRGB, text * dim);

    return col;
}
