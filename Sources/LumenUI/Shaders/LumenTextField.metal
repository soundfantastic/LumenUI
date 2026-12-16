#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Text field chrome: inset surface, border, focus bloom, a soft light that
// follows the caret, a charged underline and the floating label. The typed
// text is drawn by a transparent system text field on top.
fragment float4 lumen_text_field_fragment(LUVertexOut in [[stage_in]],
                                          constant LUControlUniforms &u [[buffer(0)]],
                                          constant LUTextFieldInfo &f [[buffer(1)]],
                                          texture2d<float> label [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    p.x -= f.shake;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);

    float2 center = f.field.xy + f.field.zw * 0.5;
    float2 halfField = f.field.zw * 0.5;
    float d = lu_sdRoundBox(p - center, halfField, f.cornerRadius);
    float inside = lu_coverageAA(d, aa);

    // Room between the field and the view edge, for the glow to fade out in.
    float room = max(min(u.size.x * 0.5 - halfField.x, u.size.y * 0.5 - halfField.y) - abs(f.shake) - 0.5, 0.5);

    float3 accent = mix(u.accentColor.rgb, f.errorColor.rgb, f.invalid);
    float active = max(f.focus, f.invalid);

    float4 col = float4(0.0);

    // Focus bloom outside the field
    float bloom = (0.45 * f.focus + 0.35 * f.invalid + 0.1 * u.hover) * dim;
    if (d > 0.0 && bloom > 0.001) {
        float glow = exp(-d / max(room * 0.4, 0.5)) * lu_glowFalloff(d, room);
        col = lu_over(col, accent, glow * bloom * u.accentColor.a);
    }

    // Surface: a little darker than the body on dark styles, a little
    // lighter on light ones, so it reads as a well either way.
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 well = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.12 + 0.03, 1.0) : u.bodyColor.rgb * 0.62;
    float yN = saturate((p.y - f.field.y) / max(f.field.w, 1.0));
    well *= mix(0.94, 1.04, yN);
    // Inner shadow along the top edge
    float topEdge = smoothstep(center.y, center.y + halfField.y, p.y);
    float innerShadow = (1.0 - smoothstep(0.0, 5.0, -d)) * topEdge * (bodyLuma > 0.5 ? 0.12 : 0.35);
    well = mix(well, float3(0.0), innerShadow);
    col = lu_over(col, well * mix(0.85, 1.0, dim), inside * u.bodyColor.a);

    // Soft light around the caret
    if (f.caretVisible > 0.001 && d < 0.0) {
        float2 q = (p - f.caret) / float2(f.caretHeight * 2.2, f.caretHeight * 1.1);
        float light = exp(-dot(q, q)) * 0.22 * f.caretVisible;
        col = lu_over(col, accent, light * inside * dim);
    }

    // Underline: charged while active, brightest under the caret
    float lineY = f.field.y + 1.25;
    float dLine = abs(p.y - lineY) - 0.75;
    if (dLine < aa && active > 0.001) {
        float edgeFade = smoothstep(f.field.x + f.cornerRadius * 0.6, f.field.x + f.cornerRadius * 1.6, p.x)
                       * (1.0 - smoothstep(f.field.x + f.field.z - f.cornerRadius * 1.6,
                                           f.field.x + f.field.z - f.cornerRadius * 0.6, p.x));
        float spread = max(f.field.z * 0.16, 12.0);
        float z = (p.x - f.caret.x) / spread;
        float underCaret = exp(-z * z) * f.caretVisible;
        float amount = active * (0.35 + 0.65 * max(underCaret, f.invalid));
        col = lu_over(col, accent, lu_coverageAA(dLine, aa) * amount * edgeFade * inside * dim);
    }

    // Border
    float dBorder = abs(d) - 0.5;
    if (dBorder < aa) {
        float3 borderRGB = mix(u.trackColor.rgb, accent, active);
        float borderA = mix(min(u.trackColor.a * (1.6 + 0.8 * u.hover), 1.0), 0.85, active);
        col = lu_over(col, borderRGB, lu_coverageAA(dBorder, aa) * borderA * dim);
    }

    // Floating label
    if (f.hasLabel > 0.5 && f.labelVisible > 0.001) {
        float t = f.floatAmount;
        float4 rect = mix(f.labelRest, f.labelFloat, t);
        float coverage = lu_sampleMask(label, p, rect);
        float3 rgb = mix(u.labelColor.rgb, mix(u.labelColor.rgb, accent, active), t);
        float alpha = mix(0.5, mix(0.65, 1.0, active), t) * f.labelVisible * u.labelColor.a;
        col = lu_over(col, rgb, coverage * alpha * dim * inside);
    }

    return col;
}
