#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenMenuCommon.h"
using namespace metal;

// Pad grid: pads light up by velocity and pressure, throw a halo, send a
// ripple of light through their neighbors, and pulse while playing.
fragment float4 lumen_pad_grid_fragment(LUVertexOut in [[stage_in]],
                                        constant LUControlUniforms &u [[buffer(0)]],
                                        constant LUPadGridInfo &g [[buffer(1)]],
                                        texture2d<float> titles [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float3 accent = u.accentColor.rgb;

    int columns = max(g.columns, 1);
    int rows = max(g.rows, 1);
    float padW = (g.grid.z - g.gap * float(columns - 1)) / float(columns);
    float padH = (g.grid.w - g.gap * float(rows - 1)) / float(rows);
    float2 local = p - g.grid.xy;
    int column = clamp(int(floor(local.x / (padW + g.gap))), 0, columns - 1);
    int rowFromBottom = clamp(int(floor(local.y / (padH + g.gap))), 0, rows - 1);
    int row = rows - 1 - rowFromBottom;
    int index = row * columns + column;

    float2 center = float2(float(column) * (padW + g.gap) + padW * 0.5, float(rowFromBottom) * (padH + g.gap) + padH * 0.5);
    float4 state = g.pads[index];
    float squeeze = 1.0 - 0.04 * state.w;
    float2 q = (local - center) / squeeze;
    float radius = min(8.0, min(padW, padH) * 0.18);
    float d = lu_sdRoundBox(q, float2(padW, padH) * 0.5, radius);
    float cover = lu_coverageAA(d, aa);

    // Ripples, measured in pads
    float wave = 0.0;
    for (int i = 0; i < LU_PAD_RIPPLES; i++) {
        float4 r = g.ripples[i];
        if (r.z < 0.0) { continue; }
        float dist = length(float2(float(column) - r.x, float(row) - r.y));
        float front = r.z * 6.0;
        wave += max(0.0, 1.0 - abs(dist - front) * 1.4) * exp(-r.z * 2.2) * r.w * step(0.5, dist);
    }
    float lit = saturate(state.x * mix(0.65, 1.0, state.y) + wave * 0.55);

    float4 col = float4(0.0);
    // Halo into the gaps
    float room = g.gap * 0.5 + 0.5;
    col = lu_over(col, accent, exp(-max(d, 0.0) / 4.0) * lu_glowFalloff(max(d, 0.0), room) * lit * 0.7 * step(0.0, d) * dim);

    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 base;
    if (state.z < 0.5) {
        base = u.bodyColor.rgb * (bodyLuma > 0.5 ? 0.92 : 0.8);
    } else {
        base = u.bodyColor.rgb * (bodyLuma > 0.5 ? 1.02 : 1.18);
    }
    if (state.z > 1.5) {
        base = mix(base, accent, 0.18 + 0.12 * sin(u.time * 6.0));
    }
    float yN = saturate(q.y / padH + 0.5);
    base *= mix(0.94, 1.06, yN) * (1.0 - 0.08 * state.w);
    float3 fill = mix(base, accent, lit * 0.85);
    fill = mix(fill, float3(1.0), lit * lit * 0.25);
    col = lu_over(col, min(fill, 1.0) * mix(0.8, 1.0, dim), cover * u.bodyColor.a);

    // Pressure: a bright core that grows with how hard the pad is held
    if (state.w > 0.01 && state.y > 0.01) {
        float core = exp(-dot(q, q) / max(padW * padH * 0.08 * state.y, 1.0));
        col = lu_over(col, float3(1.0), core * 0.35 * state.w * cover);
    }

    if (g.hasTitles > 0.5) {
        float s = max(g.titleScale, 0.1);
        float2 t = (q - float2(-padW * 0.5 + 6.0, -padH * 0.5 + g.cell.y * 0.5 * s + 3.0)) / s;
        float m = lu_textCell(titles, t, index, g.cell, g.textCells);
        float3 rgb = mix(u.labelColor.rgb, float3(1.0), lit);
        col = lu_over(col, rgb, m * mix(0.55, 1.0, lit) * cover * dim * u.labelColor.a);
    }

    float dRim = abs(d) - 0.5;
    float3 rimRGB = mix(u.trackColor.rgb, accent, lit);
    col = lu_over(col, rimRGB, lu_coverageAA(dRim, aa) * mix(min(u.trackColor.a * 1.5, 1.0), 0.9, lit) * dim);
    return col;
}
