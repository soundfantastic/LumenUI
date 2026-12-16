#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Keycap: a key in a recessed well with visible side walls, real travel when
// pressed, a dished top and an LED strip that latches on.
fragment float4 lumen_button_keycap_fragment(LUVertexOut in [[stage_in]],
                                             constant LUControlUniforms &u [[buffer(0)]],
                                             constant LUButtonInfo &b [[buffer(1)]],
                                             texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float2 hs = u.size * 0.5 - 1.0;
    float r = min(b.cornerRadius, min(hs.x, hs.y));
    float travel = clamp(hs.y * 0.14, 2.0, 7.0);
    float depth = travel * (1.0 - 0.85 * u.pressed);

    float4 col = float4(0.0);

    // Well
    float dWell = lu_sdRoundBox(p, hs, r);
    col = lu_over(col, u.bodyColor.rgb * 0.3, lu_coverage(dWell));

    float2 hf = hs - float2(3.0, 3.0 + travel * 0.5);
    float rf = min(r * 0.85, min(hf.x, hf.y));
    float2 faceCenter = float2(0.0, depth * 0.5);
    float2 sideCenter = float2(0.0, -depth * 0.5);

    // Side wall
    float dSide = lu_sdRoundBox(p - sideCenter, hf, rf);
    col = lu_over(col, u.bodyColor.rgb * 0.75, lu_coverage(dSide) * dim);

    // Face: lit from above, slightly dished in the middle
    float2 fp = p - faceCenter;
    float dFace = lu_sdRoundBox(fp, hf, rf);
    float t = saturate(fp.y / hf.y * 0.5 + 0.5);
    float3 face = (u.bodyColor.rgb * 1.6 + 0.05) * mix(0.88, 1.1, t);
    float2 dishP = fp / max(hf, float2(1.0));
    float dish = exp(-dot(dishP, dishP) * 1.5);
    face *= 1.0 - 0.07 * dish;
    face *= 1.0 + 0.06 * u.hover;
    float rim = smoothstep(-2.0, 0.0, dFace);
    face = mix(face, face * 1.25, rim * 0.5);
    col = lu_over(col, saturate(face) * mix(0.65, 1.0, dim), lu_coverage(dFace));

    // LED strip
    float on = saturate(b.onAmount);
    float2 ledHalf = float2(hf.x * 0.32, max(1.5, hf.y * 0.07));
    float2 ledCenter = faceCenter + float2(0.0, -hf.y * 0.58);
    float dLed = lu_sdRoundBox(p - ledCenter, ledHalf, ledHalf.y);
    float ledGlow = exp(-max(dLed, 0.0) / (ledHalf.y * 3.0)) * on * 0.7 * lu_coverage(dWell);
    col = lu_over(col, b.fillColor.rgb, ledGlow * dim);
    float3 led = mix(b.fillColor.rgb * 0.18 + 0.03, mix(b.fillColor.rgb, float3(1.0), 0.2), on);
    col = lu_over(col, led, lu_coverage(dLed) * dim);

    // Legend
    float2 textP = fp - float2(0.0, hf.y * 0.15);
    // Clipped to the face, for titles too long even at the smallest size.
    float text = lu_sampleMask(title, textP, b.textRect) * b.hasText * lu_coverage(dFace + 3.0);
    col = lu_over(col, b.textColor.rgb, text * 0.92 * dim);

    return col;
}
