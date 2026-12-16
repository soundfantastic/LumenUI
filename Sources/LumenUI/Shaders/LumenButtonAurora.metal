#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Aurora button: colored light travels around the border; a bright spot
// orbits the edge and the glow swells on hover and press.
fragment float4 lumen_button_aurora_fragment(LUVertexOut in [[stage_in]],
                                             constant LUControlUniforms &u [[buffer(0)]],
                                             constant LUButtonInfo &b [[buffer(1)]],
                                             texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float margin = 8.0;
    float2 hs = max(u.size * 0.5 - margin, float2(4.0));
    float r = min(b.cornerRadius, min(hs.x, hs.y));
    float dBox = lu_sdRoundBox(p, hs, r);
    float inside = lu_coverage(dBox);
    float fade = lu_edgeFade(p, u.size, margin * 0.9);

    // Angle around the button (aspect-corrected so the light moves evenly)
    float2 q = p / max(hs, float2(1.0));
    float angle = atan2(q.y, q.x);
    float h = fract(angle / (2.0 * M_PI_F) + b.time * 0.12);
    float3 palette = 0.55 + 0.45 * cos(2.0 * M_PI_F * (h + float3(0.0, 0.33, 0.67)));
    float3 light = mix(palette, b.fillColor.rgb, 0.35);

    float spot = pow(0.5 + 0.5 * cos(angle - b.time * 1.6), 6.0);
    float intensity = (0.35 + 0.65 * spot) * (1.0 + 0.4 * u.hover + 0.6 * u.pressed);

    float4 col = float4(0.0);

    // Outer glow
    float outer = exp(-max(dBox, 0.0) / 5.0) * step(0.0, dBox) * 0.55 * intensity * fade;
    col = lu_over(col, light, saturate(outer) * dim);

    // Face
    float3 face = u.bodyColor.rgb * 0.9 + 0.03;
    face *= 1.0 - 0.08 * u.pressed;
    col = lu_over(col, face, inside);

    // Inner glow along the edge
    float inner = exp(-max(-dBox, 0.0) / 6.0) * 0.22 * intensity;
    col = lu_over(col, light, saturate(inner) * inside * dim);

    // Border
    float dBorder = abs(dBox) - 0.9 - 0.4 * u.pressed;
    col = lu_over(col, saturate(light * (0.7 + 0.6 * spot)), lu_coverage(dBorder) * dim);

    // Title
    float text = lu_sampleMask(title, p, b.textRect) * b.hasText;
    col = lu_over(col, b.textColor.rgb, text * dim);

    return col;
}
