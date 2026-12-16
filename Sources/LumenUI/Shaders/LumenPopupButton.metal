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

    if (b.split > 0.5) {
        // Split button: an accent-filled main action and a menu segment,
        // joined by a soft seam. Each segment lights and sinks on its own.
        float3 accent = u.accentColor.rgb;
        float luma = dot(accent, float3(0.2126, 0.7152, 0.0722));
        float3 ink = luma > 0.6 ? float3(0.08, 0.07, 0.05) : float3(1.0);
        float yN = saturate(p.y / max(halfSize.y, 1.0) * 0.5 + 0.5);
        float inMenu = step(b.dividerX, p.x);
        float segment = inMenu;
        float hovered = (b.hoverSegment == segment) ? 1.0 : 0.0;
        float pressed = (b.pressedSegment == segment) ? b.pressAmount : 0.0;
        float3 face = accent * mix(0.9, 1.08, yN);
        face *= 1.0 + 0.07 * hovered - 0.12 * pressed;
        face *= mix(1.0, 0.9, inMenu);
        face = mix(face, face * 0.92, b.open * inMenu);
        col = lu_over(col, saturate(face) * mix(0.6, 1.0, dim), inside);

        // Seam: a thin light line with a soft dark groove beside it
        float seamX = p.x - b.dividerX;
        float seamFade = smoothstep(halfSize.y, halfSize.y * 0.35, abs(p.y));
        col = lu_over(col, float3(0.0), exp(-pow(seamX / 1.6, 2.0)) * 0.22 * seamFade * inside);
        col = lu_over(col, float3(1.0), exp(-pow((seamX - 1.0) / 0.6, 2.0)) * 0.35 * seamFade * inside);

        if (b.hasText > 0.5) {
            float m = lu_sampleMask(title, p, b.textRect);
            col = lu_over(col, ink, m * dim * inside * (1.0 - inMenu));
        }

        float2 q = p - float2(b.chevronX, 0.0);
        float angle = b.open * M_PI_F;
        float c = cos(angle);
        float s = sin(angle);
        q = float2(c * q.x + s * q.y, -s * q.x + c * q.y);
        float size = min(halfSize.y * 0.3, 5.5);
        float dChevron = min(lu_sdSegment(q, float2(-size, size * 0.45), float2(0.0, -size * 0.45), 0.9),
                             lu_sdSegment(q, float2(0.0, -size * 0.45), float2(size, size * 0.45), 0.9));
        col = lu_over(col, ink, lu_coverageAA(dChevron, aa) * dim);

        col = lu_over(col, accent * 0.6, lu_coverageAA(abs(d) - 0.5, aa) * 0.6 * dim);
        return col;
    }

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
