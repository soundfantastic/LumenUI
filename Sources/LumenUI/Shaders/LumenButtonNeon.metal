#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

static inline float lumen_neon_hash(float n) {
    return fract(sin(n * 91.3458) * 47453.5453);
}

// Neon tube button: a glowing glass outline that flickers on when it first
// appears, buzzes slightly, brightens on hover and flares when pressed.
// burstTime = seconds since it appeared, time = clock.
fragment float4 lumen_button_neon_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LUButtonInfo &b [[buffer(1)]],
                                           texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.25, 1.0, u.enabled);
    float margin = 8.0;
    float2 hs = max(u.size * 0.5 - margin, float2(4.0));
    float r = min(b.cornerRadius, min(hs.x, hs.y));
    float d = lu_sdRoundBox(p, hs, r);

    // Ignition: a few uneven flashes, then steady
    float age = b.burstTime;
    float on = 1.0;
    if (age < 1.0) {
        float step10 = floor(age * 11.0);
        on = step(0.45, lumen_neon_hash(step10 + 3.0)) * mix(0.5, 1.0, lumen_neon_hash(step10 + 17.0));
        on = max(on, smoothstep(0.85, 1.0, age));
    }
    float buzz = 0.94 + 0.04 * sin(b.time * 52.0) + 0.03 * lumen_neon_hash(floor(b.time * 24.0));
    float level = on * buzz * (0.8 + 0.2 * u.hover + 0.55 * u.pressed) * dim;

    float3 neon = b.fillColor.rgb;
    float3 hot = mix(neon, float3(1.0), 0.75);

    float4 col = float4(0.0);

    // Dark glass inside
    col = lu_over(col, u.bodyColor.rgb * 0.55, lu_coverage(d) * 0.85);
    col = lu_over(col, neon, lu_coverage(d) * 0.05 * level);

    // Glow around the tube
    float spread = 4.0 + 3.0 * u.pressed;
    float halo = exp(-abs(d) / spread) * lu_glowFalloff(d, margin - 0.5);
    col = lu_over(col, neon, saturate(halo * 0.75 * level));

    // The tube: a colored sleeve with a bright core
    float sleeve = exp(-pow(abs(d) / 1.6, 2.0));
    float core = exp(-pow(abs(d) / 0.6, 2.0));
    col = lu_over(col, neon, saturate(sleeve * level));
    col = lu_over(col, hot, saturate(core * level));

    // Title in the same light, with a soft halo
    float2 o = float2(1.6, 0.0);
    float near = lu_sampleMask(title, p + o, b.textRect) + lu_sampleMask(title, p - o, b.textRect)
               + lu_sampleMask(title, p + o.yx, b.textRect) + lu_sampleMask(title, p - o.yx, b.textRect);
    float text = lu_sampleMask(title, p, b.textRect) * b.hasText;
    col = lu_over(col, neon, saturate(near * 0.18 * b.hasText * level));
    col = lu_over(col, hot, saturate(text * level));

    return col;
}
