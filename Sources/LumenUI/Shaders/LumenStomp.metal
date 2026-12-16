#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// u.value = animated on amount (LED), u.pressed = cap travel.
fragment float4 lumen_stomp_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float on = saturate(u.value);
    float dim = mix(0.4, 1.0, u.enabled);

    float Rb = min(u.size.x * 0.45, u.size.y / 2.9);
    float rl = Rb * 0.16;
    float total = 2.0 * Rb + 0.34 * Rb + 2.0 * rl;
    float2 ledCenter = float2(0.0, 0.5 * total - rl);
    float2 buttonCenter = float2(0.0, -0.5 * total + Rb);
    float ledRoom = min(0.5 * u.size.y - (ledCenter.y + rl), 0.5 * u.size.x - rl);
    float buttonRoom = min(0.5 * u.size.x - Rb, (buttonCenter.y - Rb) + 0.5 * u.size.y);

    float4 col = float4(0.0);

    // LED glow + body
    float2 dl = p - ledCenter;
    float ledGlow = exp(-max(length(dl) - rl, 0.0) / (rl * 1.4)) * on * 0.9 * dim
                  * lu_glowFalloff(length(dl) - rl, ledRoom);
    col = lu_over(col, u.accentColor.rgb, ledGlow * u.accentColor.a);

    float dLed = lu_sdCircle(dl, rl);
    float3 ledOff = u.accentColor.rgb * 0.18 + 0.03;
    float3 ledRGB = mix(ledOff, u.accentColor.rgb, on);
    float hot = (1.0 - smoothstep(0.0, rl * 0.7, length(dl - float2(-rl * 0.2, rl * 0.25)))) * on;
    ledRGB = mix(ledRGB, float3(1.0), hot * 0.5);
    col = lu_over(col, ledRGB * mix(0.6, 1.0, dim), lu_coverage(dLed));
    float dLedRim = abs(dLed) - max(rl * 0.12, 0.5);
    col = lu_over(col, float3(0.0), lu_coverage(dLedRim) * 0.5);

    // Button shadow
    float2 db = p - buttonCenter;
    float dShadow = lu_sdCircle(db + float2(0.0, Rb * 0.07), Rb);
    float shadow = (1.0 - smoothstep(-Rb * 0.04, Rb * 0.3, dShadow)) * 0.5
                 * lu_glowFalloff(dShadow, buttonRoom);
    col = lu_over(col, float3(0.0), shadow);

    // Bezel (metal ring)
    float dBezel = lu_sdCircle(db, Rb);
    float bezelLight = 0.5 + 0.5 * clamp(db.y / Rb, -1.0, 1.0);
    float3 bezel = (u.bodyColor.rgb * 2.2 + 0.12) * mix(0.65, 1.15, bezelLight);
    bezel = mix(bezel, bezel * 1.15, u.hover);
    bezel *= mix(0.7, 1.0, dim);
    col = lu_over(col, saturate(bezel), lu_coverage(dBezel));

    // Accent ring when on
    float dRing = abs(lu_sdCircle(db, Rb * 0.86)) - Rb * 0.03;
    col = lu_over(col, u.accentColor.rgb, lu_coverage(dRing) * on * 0.8 * dim);

    // Cap: sinks and flattens when pressed
    float capR = Rb * mix(0.78, 0.74, u.pressed);
    float2 dc = db + float2(0.0, Rb * 0.03 * u.pressed);
    float dCap = lu_sdCircle(dc, capR);
    float capLight = 0.5 + 0.5 * clamp(dc.y / capR, -1.0, 1.0);
    float3 cap = u.bodyColor.rgb * mix(0.75, 1.25, mix(capLight, 1.0 - capLight, u.pressed * 0.6));
    float capRim = smoothstep(-capR * 0.15, 0.0, dCap);
    cap = mix(cap, cap * 1.4, capRim * 0.5);
    cap *= 1.0 - 0.15 * u.pressed;
    cap *= mix(0.7, 1.0, dim);
    col = lu_over(col, saturate(cap), lu_coverage(dCap));

    return col;
}
