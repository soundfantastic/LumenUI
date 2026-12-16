#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Vertical pitch / mod wheel drawn as a lit, ridged cylinder in a recessed slot.
// u.value = normalized position, u.ticks >= 1 draws a center detent mark.
fragment float4 lumen_wheel_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float v = saturate(u.value);
    float dim = mix(0.4, 1.0, u.enabled);
    float2 halfSize = u.size * 0.5 - 1.0;

    float4 col = float4(0.0);

    // Slot
    float slotCorner = min(halfSize.x * 0.35, 8.0);
    float dSlot = lu_sdRoundBox(p, halfSize, slotCorner);
    float3 slot = u.bodyColor.rgb * 0.45;
    col = lu_over(col, slot * mix(0.7, 1.0, dim), lu_coverage(dSlot) * u.bodyColor.a);

    // Center detent marks on the frame
    float gap = max(halfSize.x * 0.18, 3.0);
    if (u.ticks >= 1.0) {
        float dNotch = lu_sdSegment(float2(abs(p.x), p.y),
                                    float2(halfSize.x - gap * 0.85, 0.0),
                                    float2(halfSize.x - gap * 0.15, 0.0),
                                    max(gap * 0.12, 0.6));
        col = lu_over(col, u.accentColor.rgb, lu_coverage(dNotch) * 0.8 * dim);
    }

    // Cylinder
    float2 wHalf = float2(halfSize.x - gap, halfSize.y - gap);
    float dWheel = lu_sdRoundBox(p, wHalf, min(wHalf.x * 0.2, 4.0));
    float s = clamp(p.y / wHalf.y, -0.999, 0.999);
    float theta = asin(s);
    float facing = sqrt(1.0 - s * s);
    float rotation = (v - 0.5) * 2.2;

    float3 normal = float3(0.0, s, facing);
    float3 lightDir = normalize(float3(0.0, 0.55, 1.0));
    float lambert = saturate(dot(normal, lightDir));
    float specular = pow(saturate(dot(reflect(-lightDir, normal), float3(0.0, 0.0, 1.0))), 24.0);

    float3 base = u.bodyColor.rgb * 1.7 + 0.05;
    float3 wheel = base * (0.22 + 0.9 * lambert) + specular * 0.18;

    // Ridges, spaced evenly in angle so they bunch up toward the edges
    float spacing = 0.16;
    float k = (theta - rotation) / spacing;
    float ridgePoints = abs(fract(k) - 0.5) * spacing * wHalf.y * max(facing, 0.05);
    float dRidge = ridgePoints - 0.9 * max(facing, 0.25);
    wheel = mix(wheel, wheel * 0.5, lu_coverage(dRidge) * 0.85);

    // Position mark painted on the cylinder
    float markPoints = abs(theta - rotation) * wHalf.y * max(facing, 0.05);
    float dMark = markPoints - max(wHalf.y * 0.03, 1.2);
    float markVisible = step(abs(rotation), M_PI_F * 0.5);
    float3 mark = u.accentColor.rgb * (0.55 + 0.6 * lambert);
    wheel = mix(wheel, mark, lu_coverage(dMark) * markVisible);

    float markGlow = exp(-max(dMark, 0.0) / (wHalf.x * 0.35)) * markVisible
                   * (0.15 + 0.2 * u.hover + 0.35 * u.pressed);
    wheel = mix(wheel, u.accentColor.rgb, markGlow * 0.6);

    wheel *= mix(0.65, 1.0, dim);
    col = lu_over(col, saturate(wheel), lu_coverage(dWheel));

    // Border
    float dBorder = abs(dSlot) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dBorder) * min(u.trackColor.a * 2.0, 1.0) * dim);

    return col;
}
