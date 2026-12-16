#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Hue / saturation of the disc at a point (points, centered, y up).
static inline float3 lu_wheelColor(float2 p, float discRadius) {
    float hue = fract(atan2(p.y, p.x) / (2.0 * M_PI_F) + 1.0);
    float sat = saturate(length(p) / discRadius);
    return lu_hsv(hue, sat, 1.0);
}

// Color wheel: hue / saturation disc, brightness arc around it, a thumb
// filled with the selected color, and a magnifier while dragging the disc.
fragment float4 lumen_color_wheel_fragment(LUVertexOut in [[stage_in]],
                                           constant LUControlUniforms &u [[buffer(0)]],
                                           constant LUColorWheelInfo &w [[buffer(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.45, 1.0, u.enabled);
    float rd = w.discRadius;
    float sweep = 0.75 * M_PI_F;
    float rc = 0.5 * (w.ringInner + w.ringOuter);
    float rw = 0.5 * (w.ringOuter - w.ringInner);
    float outer = 0.5 * min(u.size.x, u.size.y);
    float len = length(p);
    // Circular falloff: soft effects end on the inscribed circle, never at the view's edges.
    float fade = 1.0 - smoothstep(w.ringOuter, outer - 0.5, len);

    float4 col = float4(0.0);

    // Soft shadow under the disc
    float dShadow = length(p + float2(0.0, rd * 0.03)) - rd;
    col = lu_over(col, float3(0.0), (1.0 - smoothstep(-rd * 0.02, rd * 0.12, dShadow)) * 0.45 * fade);

    // Disc
    float dDisc = length(p) - rd;
    float3 disc = lu_wheelColor(p, rd);
    float edgeShade = smoothstep(-rd * 0.12, 0.0, dDisc);
    disc *= 1.0 - 0.12 * edgeShade;
    col = lu_over(col, disc * mix(0.55, 1.0, dim), lu_coverage(dDisc));
    float dDiscRim = abs(dDisc) - 0.5;
    col = lu_over(col, float3(0.0), lu_coverage(dDiscRim) * 0.35);

    // Brightness arc: from black (bottom left) to the full color (bottom right)
    float a = atan2(p.x, p.y);
    float t = saturate((a + sweep) / (2.0 * sweep));
    float dRing = lu_sdArc(p, rc, rw, -sweep, sweep);
    float3 ringRGB = lu_hsv(w.hue, w.saturation, t);
    float ringGlow = exp(-max(dRing, 0.0) / (rw * 1.2)) * (0.15 * u.hover + 0.3 * w.ringPressed) * fade;
    col = lu_over(col, w.selectedColor.rgb, ringGlow * dim);
    col = lu_over(col, ringRGB * mix(0.55, 1.0, dim), lu_coverage(dRing));
    col = lu_over(col, float3(1.0), lu_coverage(abs(dRing) - 0.5) * 0.12 * dim);

    // Brightness thumb
    float ba = mix(-sweep, sweep, saturate(w.brightness));
    float2 bc = rc * float2(sin(ba), cos(ba));
    float br = rw * (1.25 + 0.15 * w.ringPressed);
    float dBThumb = length(p - bc) - br;
    col = lu_over(col, float3(0.0), (1.0 - smoothstep(-1.0, br * 0.5, dBThumb)) * 0.35 * fade);
    col = lu_over(col, float3(1.0), lu_coverage(dBThumb) * dim);
    col = lu_over(col, w.selectedColor.rgb, lu_coverage(dBThumb + br * 0.3));

    // Disc thumb
    float angle = w.hue * 2.0 * M_PI_F;
    float2 tc = saturate(w.saturation) * rd * float2(cos(angle), sin(angle));
    float tr = max(rd * 0.075, 7.0) * (1.0 + 0.15 * w.discPressed);
    float dThumb = length(p - tc) - tr;
    col = lu_over(col, float3(0.0), (1.0 - smoothstep(-1.0, tr * 0.6, dThumb)) * 0.4 * fade);
    col = lu_over(col, float3(1.0), lu_coverage(dThumb) * dim);
    col = lu_over(col, w.selectedColor.rgb, lu_coverage(dThumb + max(tr * 0.22, 2.0)));
    col = lu_over(col, float3(0.0), lu_coverage(abs(dThumb) - 0.5) * 0.35);

    // Magnifier above the thumb: the wheel at 3x, crosshair in the middle
    if (w.loupe > 0.001) {
        float lr = tr * 2.6 * w.loupe;
        bool roomAbove = tc.y + tr * 3.6 + tr * 2.6 <= outer - 2.0;
        float2 lc = tc + float2(0.0, roomAbove ? tr * 3.6 : -tr * 3.6);
        float2 lp = p - lc;
        float dLoupe = length(lp) - lr;

        col = lu_over(col, float3(0.0), (1.0 - smoothstep(-1.0, lr * 0.4, dLoupe)) * 0.45 * w.loupe * fade);

        float2 source = tc + lp / 3.0;
        float3 zoomed = length(source) <= rd ? lu_wheelColor(source, rd) : float3(0.12);
        col = lu_over(col, zoomed, lu_coverage(dLoupe));

        float dCross = min(max(abs(lp.x) - 0.5, abs(lp.y) - lr * 0.22),
                           max(abs(lp.y) - 0.5, abs(lp.x) - lr * 0.22));
        col = lu_over(col, float3(0.0), lu_coverage(dCross) * 0.6 * w.loupe);
        col = lu_over(col, float3(1.0), lu_coverage(abs(dLoupe) - 1.5) * w.loupe);
    }

    return col;
}
