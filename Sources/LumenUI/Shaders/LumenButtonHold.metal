#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Hold-to-confirm button: fills left to right while held, drains on early
// release, flashes when confirmed. Text switches color where the fill passes.
fragment float4 lumen_button_hold_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LUButtonInfo &b [[buffer(1)]],
                                           texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float2 hs = u.size * 0.5 - 1.0;
    float r = min(b.cornerRadius, min(hs.x, hs.y));
    float dBox = lu_sdRoundBox(p, hs, r);
    float inside = lu_coverage(dBox);

    float progress = saturate(b.progress);
    float fillX = -hs.x + progress * 2.0 * hs.x;
    float filled = 1.0 - smoothstep(-0.5, 0.5, p.x - fillX);
    float confirmed = step(1.5, b.phase);
    float flash = confirmed * exp(-b.phaseTime * 4.0);
    filled = max(filled, confirmed);

    float4 col = float4(0.0);

    // Track
    float3 track = b.fillColor.rgb * 0.22 + 0.03;
    col = lu_over(col, track * (1.0 + 0.1 * u.hover), inside);

    // Fill
    float3 fill = b.fillColor.rgb * mix(0.9, 1.06, saturate(p.y / hs.y * 0.5 + 0.5));
    fill = mix(fill, float3(1.0), flash * 0.45);
    col = lu_over(col, saturate(fill), filled * inside * b.fillColor.a * dim);

    // Leading edge glow
    float active = step(0.001, progress) * (1.0 - confirmed);
    float edge = exp(-abs(p.x - fillX) / 6.0) * 0.5 * active;
    col = lu_over(col, mix(b.fillColor.rgb, float3(1.0), 0.4), edge * inside * dim);

    // Border
    float dBorder = abs(dBox) - 0.5;
    col = lu_over(col, b.fillColor.rgb, lu_coverage(dBorder) * 0.6 * dim);

    // Title: light on the track, ink on the fill
    float text = lu_sampleMask(title, p, b.textRect) * b.hasText;
    float3 textRGB = mix(b.textColor.rgb, b.inkColor.rgb, filled);
    col = lu_over(col, textRGB, text * dim);

    return col;
}
