#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// One −/+ button: press glow, glyph that shrinks when pressed, dimmed at the limit.
static float4 lu_stepperButton(float4 col, float2 p, float side, float plusGlyph,
                               float pressed, float hover, float enabled,
                               float buttonWidth, float2 halfSize, float aa, float inside,
                               constant LUControlUniforms &u, float dim) {
    float2 c = float2(side * (halfSize.x - buttonWidth * 0.5), 0.0);
    float inHalf = step(halfSize.x - buttonWidth, side * p.x);

    // Press and hover light, confined to this button's part of the capsule
    float2 q = (p - c) / float2(buttonWidth * 0.62, halfSize.y * 1.1);
    float light = exp(-dot(q, q)) * (0.12 * hover + 0.5 * pressed) * enabled;
    col = lu_over(col, u.accentColor.rgb, light * u.accentColor.a * inHalf * inside * dim);

    // Glyph: a minus, plus a vertical bar for the plus button
    float size = min(buttonWidth, halfSize.y * 2.0) * 0.17 * (1.0 - 0.14 * pressed);
    float stroke = max(0.8, size * 0.16);
    float2 g = p - c;
    float dGlyph = lu_sdSegment(g, float2(-size, 0.0), float2(size, 0.0), stroke);
    if (plusGlyph > 0.5) {
        dGlyph = min(dGlyph, lu_sdSegment(g, float2(0.0, -size), float2(0.0, size), stroke));
    }
    float3 rgb = mix(u.labelColor.rgb, u.accentColor.rgb, saturate(pressed * 1.4 + hover * 0.3) * enabled);
    float alpha = mix(0.28, 1.0, enabled) * u.labelColor.a;
    col = lu_over(col, rgb, lu_coverageAA(dGlyph, aa) * alpha * dim);
    return col;
}

fragment float4 lumen_stepper_fragment(LUVertexOut in [[stage_in]],
                                       constant LUControlUniforms &u [[buffer(0)]],
                                       constant LUStepperInfo &s [[buffer(1)]],
                                       texture2d<float> current [[texture(0)]],
                                       texture2d<float> previous [[texture(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);

    float2 halfSize = u.size * 0.5 - 1.0;
    float radius = min(halfSize.y, min(halfSize.x, 14.0));
    float d = lu_sdRoundBox(p, halfSize, radius);
    float inside = lu_coverageAA(d, aa);

    float4 col = float4(0.0);

    // Raised body: lighter at the top
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float yN = saturate(p.y / max(halfSize.y, 1.0) * 0.5 + 0.5);
    float3 body = u.bodyColor.rgb * mix(bodyLuma > 0.5 ? 0.96 : 0.9, bodyLuma > 0.5 ? 1.04 : 1.12, yN);
    col = lu_over(col, min(body, 1.0) * mix(0.85, 1.0, dim), inside * u.bodyColor.a);

    // Value well between the buttons
    float valueHalf = max(halfSize.x - s.buttonWidth, 0.0);
    float inValue = step(abs(p.x), valueHalf);
    float well = bodyLuma > 0.5 ? 0.04 : 0.1;
    col = lu_over(col, float3(0.0), well * inValue * inside);

    // Separators
    for (int k = -1; k <= 1; k += 2) {
        float dSep = lu_sdSegment(p, float2(float(k) * valueHalf, -halfSize.y * 0.45),
                                  float2(float(k) * valueHalf, halfSize.y * 0.45), 0.5);
        col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dSep, aa) * min(u.trackColor.a * 1.8, 1.0) * dim);
    }

    // Buttons
    col = lu_stepperButton(col, p, -1.0, 0.0, s.minusPressed, s.minusHover, s.minusEnabled,
                           s.buttonWidth, halfSize, aa, inside, u, dim);
    col = lu_stepperButton(col, p, 1.0, 1.0, s.plusPressed, s.plusHover, s.plusEnabled,
                           s.buttonWidth, halfSize, aa, inside, u, dim);

    // Rolling value, clipped to the well with soft top and bottom edges
    float2 v = p - float2(s.bump, 0.0);
    float edge = 1.0 - smoothstep(halfSize.y * 0.55, halfSize.y * 0.95, abs(p.y));
    float clip = inValue * inside * edge;
    if (s.hasPrevious > 0.5 && s.roll < 1.0) {
        float m = lu_sampleMask(previous, v, s.previousRect);
        col = lu_over(col, u.labelColor.rgb, m * (1.0 - s.roll) * clip * u.labelColor.a * dim);
    }
    if (s.hasCurrent > 0.5) {
        float m = lu_sampleMask(current, v, s.currentRect);
        col = lu_over(col, u.labelColor.rgb, m * s.roll * clip * u.labelColor.a * dim);
    }

    // Border
    float dBorder = abs(d) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dBorder, aa) * min(u.trackColor.a * 1.6, 1.0) * dim);

    return col;
}
