#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

static inline float lu_dot2(float2 v) { return dot(v, v); }

// Heart, bottom tip at the origin, about 1 unit tall (after Inigo Quilez).
static inline float lu_sdHeart(float2 p) {
    p.x = abs(p.x);
    if (p.y + p.x > 1.0) {
        return sqrt(lu_dot2(p - float2(0.25, 0.75))) - sqrt(2.0) / 4.0;
    }
    return sqrt(min(lu_dot2(p - float2(0.0, 1.0)), lu_dot2(p - 0.5 * max(p.x + p.y, 0.0)))) * sign(p.x - p.y);
}

// Five-pointed star centered at the origin (after Inigo Quilez).
static inline float lu_sdStar5(float2 p, float r, float rf) {
    const float2 k1 = float2(0.809016994375, -0.587785252292);
    const float2 k2 = float2(-k1.x, k1.y);
    p.x = abs(p.x);
    p -= 2.0 * max(dot(k1, p), 0.0) * k1;
    p -= 2.0 * max(dot(k2, p), 0.0) * k2;
    p.x = abs(p.x);
    p.y -= r;
    float2 ba = rf * float2(-k1.y, k1.x) - float2(0.0, 1.0);
    float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
    return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

// Icon toggle: the icon pops, a ring and particles burst out when turned on.
fragment float4 lumen_button_burst_fragment(LUVertexOut in [[stage_in]],
                                            constant LUControlUniforms &u [[buffer(0)]],
                                            constant LUButtonInfo &b [[buffer(1)]],
                                            texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float R = 0.5 * min(u.size.x, u.size.y) * 0.58;
    float on = saturate(b.onAmount);
    float outer = 0.5 * min(u.size.x, u.size.y);
    float fade = 1.0 - smoothstep(outer * 0.8, outer - 0.5, length(p));

    float4 col = float4(0.0);

    // Glow when on
    float dCircle = length(p) - R;
    float glow = exp(-max(dCircle, 0.0) / (R * 0.3)) * 0.35 * on * lu_glowFalloff(dCircle, outer - R);
    col = lu_over(col, b.fillColor.rgb, glow * dim);

    // Background disc
    float3 disc = mix(u.trackColor.rgb * 0.25 + 0.1, b.fillColor.rgb * 0.22 + 0.04, on);
    disc *= 1.0 + 0.12 * u.hover - 0.1 * u.pressed;
    col = lu_over(col, disc, lu_coverage(dCircle) * dim);

    // Shockwave ring and particles
    if (b.burstTime >= 0.0) {
        float bt = b.burstTime;
        float ringLife = saturate(1.0 - bt / 0.4);
        float dRing = abs(length(p) - R * (1.0 + bt * 1.4)) - R * 0.04 * ringLife;
        col = lu_over(col, b.fillColor.rgb, lu_coverage(dRing) * ringLife * 0.8 * fade * dim);

        float life = saturate(1.0 - bt / 0.6);
        for (int k = 0; k < 12; k++) {
            float a = float(k) / 12.0 * 2.0 * M_PI_F + 0.13;
            float dist = R * 1.05 + bt * R * 1.1 * (k % 2 == 0 ? 1.0 : 0.8);
            float2 c = dist * float2(cos(a), sin(a));
            float size = R * 0.085 * life + 0.5;
            float3 tint = k % 3 == 0 ? float3(1.0) : (k % 3 == 1 ? b.fillColor.rgb : mix(b.fillColor.rgb, float3(1.0, 0.85, 0.3), 0.6));
            col = lu_over(col, tint, lu_coverage(length(p - c) - size) * life * fade * dim);
        }
    }

    // Icon with a pop on toggle
    float pop = b.progress;
    float s = R * 0.95 * (1.0 + 0.3 * sin(M_PI_F * (1.0 - pop)) * pop);
    float dIcon;
    if (b.icon < 0.5) {
        dIcon = lu_sdHeart((p - float2(0.0, -0.48 * s)) / s) * s;
    } else {
        dIcon = lu_sdStar5(p / s, 0.55, 0.45) * s;
    }
    float dOutline = abs(dIcon) - max(s * 0.04, 0.8);
    float iconShape = mix(lu_coverage(dOutline), lu_coverage(dIcon), on);
    float3 iconRGB = mix(b.textColor.rgb * 0.75, b.fillColor.rgb, on);
    col = lu_over(col, iconRGB, iconShape * dim);

    return col;
}
