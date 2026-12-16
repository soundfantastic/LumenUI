#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Popup button: a raised pill with the title and a chevron that turns over
// while its menu is open.
fragment float4 lumen_popup_button_fragment(LUVertexOut in [[stage_in]],
                                            constant LUControlUniforms &u [[buffer(0)]],
                                            constant LUPopupButtonInfo &b [[buffer(1)]],
                                            texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);

    float2 halfSize = u.size * 0.5 - 1.0;
    float radius = min(halfSize.y, 10.0);
    float d = lu_sdRoundBox(p, halfSize, radius);
    float inside = lu_coverageAA(d, aa);

    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float yN = saturate(p.y / max(halfSize.y, 1.0) * 0.5 + 0.5);
    float3 body = u.bodyColor.rgb * mix(bodyLuma > 0.5 ? 0.96 : 0.92, bodyLuma > 0.5 ? 1.04 : 1.12, yN);
    body *= 1.0 - 0.08 * u.pressed;
    col = lu_over(col, min(body, 1.0) * mix(0.85, 1.0, dim), inside * u.bodyColor.a);

    // Accent wash while open or hovered
    col = lu_over(col, u.accentColor.rgb, (0.06 * u.hover + 0.1 * b.open) * inside * dim);

    if (b.hasText > 0.5) {
        float m = lu_sampleMask(title, p, b.textRect);
        col = lu_over(col, u.labelColor.rgb, m * u.labelColor.a * dim * inside);
    }

    // Chevron, turning from pointing down to pointing up
    float2 q = p - float2(b.chevronX, 0.0);
    float angle = b.open * M_PI_F;
    float c = cos(angle);
    float s = sin(angle);
    q = float2(c * q.x + s * q.y, -s * q.x + c * q.y);
    float size = min(halfSize.y * 0.28, 5.0);
    float dChevron = min(lu_sdSegment(q, float2(-size, size * 0.45), float2(0.0, -size * 0.45), 0.8),
                         lu_sdSegment(q, float2(0.0, -size * 0.45), float2(size, size * 0.45), 0.8));
    float3 chevronRGB = mix(u.labelColor.rgb, u.accentColor.rgb, b.open);
    col = lu_over(col, chevronRGB, lu_coverageAA(dChevron, aa) * mix(0.7, 1.0, b.open) * dim);

    // Border
    float dBorder = abs(d) - 0.5;
    float3 borderRGB = mix(u.trackColor.rgb, u.accentColor.rgb, b.open);
    float borderA = mix(min(u.trackColor.a * (1.6 + 0.8 * u.hover), 1.0), 0.8, b.open);
    col = lu_over(col, borderRGB, lu_coverageAA(dBorder, aa) * borderA * dim);
    return col;
}
