#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// x of fret f (0 = nut): real guitar spacing, scaled so the last fret fits.
static float lu_fretX(constant LUFretboardInfo &f, float fret) {
    float n = float(max(f.fretCount, 1));
    float t = (1.0 - exp2(-fret / 12.0)) / (1.0 - exp2(-n / 12.0));
    return f.board.x + f.nutWidth + t * (f.board.z - f.nutWidth);
}

// Fretboard: rosewood with frets, inlays and strings that vibrate where they
// are plucked (from the fretted note to the bridge, which lies off to the
// right at the real scale length), plus note marks.
fragment float4 lumen_fretboard_fragment(LUVertexOut in [[stage_in]],
                                         constant LUControlUniforms &u [[buffer(0)]],
                                         constant LUFretboardInfo &f [[buffer(1)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float3 accent = u.accentColor.rgb;

    float2 center = f.board.xy + f.board.zw * 0.5;
    float d = lu_sdRoundBox(p - center, f.board.zw * 0.5, 6.0);
    float inside = lu_coverageAA(d, aa);
    float4 col = float4(0.0);

    // Shadow under the neck
    col = lu_over(col, float3(0.0), exp(-max(d + 2.0, 0.0) / 4.0) * lu_glowFalloff(max(d, 0.0), 2.5)
                                    * 0.35 * (1.0 - inside) * step(0.0, d));

    // Wood with a little grain
    float grain = 0.5 + 0.5 * sin(p.y * 1.7 + sin(p.x * 0.05) * 3.0 + sin(p.x * 0.013 + p.y * 0.3) * 2.0);
    float3 wood = mix(float3(0.17, 0.11, 0.08), float3(0.23, 0.15, 0.10), grain * 0.6);
    wood = mix(wood, u.bodyColor.rgb, 0.15);
    col = lu_over(col, wood * mix(0.7, 1.0, dim), inside);

    // Nut
    float nutRight = f.board.x + f.nutWidth;
    float nut = step(p.x, nutRight) * step(f.board.x, p.x);
    col = lu_over(col, float3(0.88, 0.85, 0.78), nut * inside);

    // Inlays between frets 3, 5, 7, 9, 15, 17, 19, 21; two at 12 and 24.
    float stringSpacing = f.board.w / float(max(f.stringCount, 1));
    for (int fret = 3; fret <= f.fretCount; fret++) {
        int m = fret % 12;
        bool single = m == 3 || m == 5 || m == 7 || m == 9;
        bool twin = m == 0;
        if (!single && !twin) { continue; }
        float x = (lu_fretX(f, float(fret - 1)) + lu_fretX(f, float(fret))) * 0.5;
        float r = min(stringSpacing * 0.22, 5.0);
        float dDot = twin ? min(length(p - float2(x, center.y + stringSpacing)), length(p - float2(x, center.y - stringSpacing)))
                          : length(p - float2(x, center.y));
        col = lu_over(col, float3(0.85, 0.83, 0.78), lu_coverageAA(dDot - r, aa) * 0.55 * inside);
    }

    // Frets
    for (int fret = 1; fret <= f.fretCount; fret++) {
        float x = lu_fretX(f, float(fret));
        float dx = abs(p.x - x);
        float metal = 1.0 - smoothstep(0.6, 1.3, dx);
        float shine = 1.0 - smoothstep(0.0, 0.6, dx);
        col = lu_over(col, mix(float3(0.55, 0.56, 0.6), float3(0.92), shine), metal * inside);
    }

    // Note marks under the strings
    for (int i = 0; i < f.markCount; i++) {
        float4 m = f.marks[i];
        float y = f.board.y + (m.x + 0.5) * stringSpacing;
        float x = m.y < 0.5 ? f.board.x + f.nutWidth * 0.5 - 1.0
                            : (lu_fretX(f, m.y - 1.0) + lu_fretX(f, m.y)) * 0.5;
        float r = min(stringSpacing * 0.36, 8.0);
        float dm = length(p - float2(x, y)) - r;
        bool root = m.z > 1.5;
        col = lu_over(col, accent, lu_coverageAA(dm, aa) * (root ? 0.95 : 0.5) * m.w * dim);
        if (root) {
            col = lu_over(col, float3(1.0), lu_coverageAA(abs(dm + 1.2) - 0.6, aa) * 0.5 * m.w * dim);
        }
    }

    // Strings: thicker toward the bass; the plucked part vibrates.
    for (int s = 0; s < f.stringCount; s++) {
        float4 st = f.strings[s];
        float y = f.board.y + (float(s) + 0.5) * stringSpacing;
        if (abs(p.y - y) > stringSpacing * 0.5 + 6.0) { continue; }
        float thickness = mix(1.6, 0.55, float(s) / float(max(f.stringCount - 1, 1)));
        float startX = st.z < 0.5 ? nutRight : (lu_fretX(f, st.z - 1.0) + lu_fretX(f, st.z)) * 0.5;
        // The bridge sits at the full scale length, beyond the last visible
        // fret (twice the nut-to-12th-fret distance), so the string is still
        // moving where it leaves the view.
        float scaleLength = (f.board.z - f.nutWidth) / (1.0 - exp2(-float(max(f.fretCount, 1)) / 12.0));
        float endX = f.board.x + f.nutWidth + scaleLength;
        float offset = 0.0;
        if (p.x > startX && st.x > 0.001) {
            float t = (p.x - startX) / max(endX - startX, 1.0);
            float amplitude = st.x * min(stringSpacing * 0.35, 6.0);
            offset = amplitude * (sin(M_PI_F * t) * cos(st.y) + 0.3 * sin(2.0 * M_PI_F * t) * cos(2.0 * st.y + 0.7));
        }
        float ds = abs(p.y - (y + offset)) - thickness * 0.5;
        float3 steel = s < 3 ? float3(0.78, 0.7, 0.55) : float3(0.82, 0.83, 0.86);
        float glow = st.w;
        col = lu_over(col, float3(0.0), (1.0 - smoothstep(0.0, 2.0, abs(p.y - y + 1.2) - thickness * 0.5)) * 0.3 * inside);
        if (glow > 0.01 && p.x > startX) {
            col = lu_over(col, accent, exp(-max(ds, 0.0) / 2.5) * glow * 0.6 * inside * dim);
        }
        col = lu_over(col, mix(steel, accent, glow * 0.6 * step(startX, p.x)), lu_coverageAA(ds, aa) * inside);
    }

    float dRim = abs(d) - 0.5;
    col = lu_over(col, float3(0.0), lu_coverageAA(dRim, aa) * 0.4);
    return col;
}
