#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Arcade button: a domed plunger in a chrome ring. It travels down on press
// with a springy bounce and lights up from inside.
// progress = travel 0...1 (overshoots), onAmount = inner light 0...1.
fragment float4 lumen_button_arcade_fragment(LUVertexOut in [[stage_in]],
                                             constant LUControlUniforms &u [[buffer(0)]],
                                             constant LUButtonInfo &b [[buffer(1)]],
                                             texture2d<float> title [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float R = max(min(u.size.x, u.size.y) * 0.5 - 2.0, 4.0);
    float dist = length(p);
    float4 col = float4(0.0);

    // Chrome ring: banded reflections across the ring
    float dRing = dist - R;
    float ringT = saturate(p.y / R * 0.5 + 0.5);
    float bands = 0.55 + 0.25 * sin(ringT * 9.0 + 1.2) + 0.2 * ringT;
    float3 chrome = mix(float3(0.32, 0.34, 0.38), float3(0.92, 0.94, 0.97), saturate(bands));
    col = lu_over(col, chrome * mix(0.7, 1.0, dim), lu_coverage(dRing));

    // Dark well
    float wellR = R * 0.86;
    col = lu_over(col, float3(0.07, 0.07, 0.09), lu_coverage(dist - wellR));

    // Plunger side wall, then the dome on top of it
    float travel = b.progress;
    float light = saturate(b.onAmount);
    float domeR = R * 0.76;
    float lift = R * 0.09;
    float2 sideC = float2(0.0, -lift * 0.5);
    float2 domeC = float2(0.0, lift * (0.5 - 1.1 * travel));
    float3 fill = b.fillColor.rgb;

    float dSide = length(p - sideC) - domeR;
    col = lu_over(col, fill * 0.38 * mix(0.6, 1.0, dim), lu_coverage(dSide) * lu_coverage(dist - wellR));

    float2 dq = (p - domeC) / domeR;
    float dDome = length(p - domeC) - domeR;
    float shade = mix(0.72, 1.12, saturate(dq.y * 0.5 + 0.5));
    float3 unlit = fill * 0.7 * shade;
    float3 lit = mix(fill * 1.25, float3(1.0), 0.25) * mix(0.9, 1.05, saturate(dq.y * 0.5 + 0.5));
    float3 dome = mix(unlit, lit, light);
    // Glow from inside, brightest in the middle
    dome += fill * light * 0.5 * exp(-dot(dq, dq) * 2.0);
    col = lu_over(col, saturate(dome) * mix(0.6, 1.0, dim), lu_coverage(dDome));

    // Light spilling into the well
    float spill = exp(-max(dDome, 0.0) / (R * 0.06)) * step(0.0, dDome) * light * 0.6;
    col = lu_over(col, fill, spill * lu_coverage(dist - wellR) * dim);

    // Specular highlight on the dome
    float2 hp = (dq - float2(-0.28, 0.42)) / float2(0.42, 0.24);
    float2 rot = float2(hp.x * 0.88 + hp.y * 0.47, -hp.x * 0.47 + hp.y * 0.88);
    float spec = exp(-dot(rot, rot) * 2.2) * (0.35 + 0.2 * light);
    col = lu_over(col, float3(1.0), spec * lu_coverage(dDome) * dim);

    // Title printed on the dome
    float text = lu_sampleMask(title, p - domeC, b.textRect) * b.hasText;
    float3 ink = mix(b.inkColor.rgb, float3(1.0), 0.15 * light);
    col = lu_over(col, ink, text * 0.9 * lu_coverage(dDome) * dim);

    return col;
}
