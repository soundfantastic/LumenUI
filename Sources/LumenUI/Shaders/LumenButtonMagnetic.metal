#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Magnetic button: the body leans toward the pointer, a highlight follows
// the pointer across the face and the nearest edge catches the light. The
// title moves a little further than the body, for depth.
// ripples[0] = pointer (x, y, presence), ripples[1] = lean offset (x, y).
fragment float4 lumen_button_magnetic_fragment(LUVertexOut in [[stage_in]],
                                               constant LUControlUniforms &u [[buffer(0)]],
                                               constant LUButtonInfo &b [[buffer(1)]],
                                               texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float margin = 6.0;
    float2 hs = max(u.size * 0.5 - margin, float2(4.0));
    float r = min(b.cornerRadius, min(hs.x, hs.y));

    float2 lean = b.ripples[1].xy;
    float press = u.pressed;
    float shrink = 1.0 - 0.035 * press;
    float2 center = lean + float2(0.0, -1.5 * press);
    float2 q = (p - center) / shrink;
    float dBox = lu_sdRoundBox(q, hs, r);
    float inside = lu_coverage(dBox * shrink);

    float4 col = float4(0.0);

    // Soft shadow, pushed away from the pointer
    float2 sp = p - center + lean * 0.6 + float2(0.0, 2.5 - press * 1.5);
    float dShadow = lu_sdRoundBox(sp, hs, r);
    float shadow = exp(-max(dShadow, 0.0) / 3.0) * 0.35 * (1.0 - 0.4 * press)
                 * lu_glowFalloff(dShadow, margin - 1.0);
    col = lu_over(col, float3(0.0), shadow * step(0.0, dBox) * dim);

    // Face
    float t = saturate(q.y / hs.y * 0.5 + 0.5);
    float3 face = (u.bodyColor.rgb * 1.35 + 0.03) * mix(0.9, 1.06, t);
    face *= 1.0 - 0.06 * press;
    col = lu_over(col, saturate(face), inside);

    // Highlight under the pointer, tightening while pressed
    float2 pointer = b.ripples[0].xy;
    float presence = b.ripples[0].z;
    float radius = mix(0.75, 0.45, press) * max(hs.x, hs.y);
    float2 dp = (p - pointer) / radius;
    float spot = exp(-dot(dp, dp) * 2.2) * presence * (0.45 + 0.35 * press);
    col = lu_over(col, b.fillColor.rgb, saturate(spot) * inside * dim);

    // The edge facing the pointer catches the light
    float2 toPointer = pointer - center;
    float facing = saturate(dot(normalize(q + 1e-4), normalize(toPointer + 1e-4)));
    float rim = exp(-abs(dBox) / 0.9) * facing * facing * presence * 0.8;
    col = lu_over(col, mix(b.fillColor.rgb, float3(1.0), 0.4), saturate(rim) * dim);

    // Hairline border
    col = lu_over(col, float3(1.0), lu_coverage(abs(dBox) - 0.4) * 0.1);

    // Title, with a little extra parallax
    float2 textP = q - lean * 0.35;
    float text = lu_sampleMask(title, textP, b.textRect) * b.hasText;
    col = lu_over(col, b.textColor.rgb, text * inside * dim);

    return col;
}
