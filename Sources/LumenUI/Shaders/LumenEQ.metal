#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Gain in dB of a normalized biquad at angular frequency w.
static float lu_biquadDB(float4 c, float a2, float w) {
    float cw = cos(w), sw = sin(w), c2 = cos(2.0 * w), s2 = sin(2.0 * w);
    float nr = c.x + c.y * cw + c.z * c2;
    float ni = -(c.y * sw + c.z * s2);
    float dr = 1.0 + c.w * cw + a2 * c2;
    float di = -(c.w * sw + a2 * s2);
    return 10.0 * log10(max(nr * nr + ni * ni, 1e-12) / max(dr * dr + di * di, 1e-12));
}

static float lu_eqFrequency(constant LUEQInfo &e, float x) {
    float t = saturate((x - e.plot.x) / max(e.plot.z, 1.0));
    return e.minFreq * pow(e.maxFreq / e.minFreq, t);
}

static float lu_eqTotal(constant LUEQInfo &e, float x) {
    float w = 2.0 * M_PI_F * lu_eqFrequency(e, x) / e.sampleRate;
    float total = 0.0;
    for (int i = 0; i < e.bandCount; i++) {
        if (e.coeffs2[i].y > 0.5) {
            total += lu_biquadDB(e.coeffs[i], e.coeffs2[i].x, w);
        }
    }
    return total;
}

static float lu_eqY(constant LUEQInfo &e, float db) {
    return e.plot.y + e.plot.w * 0.5 + clamp(db / e.rangeDB, -1.2, 1.2) * e.plot.w * 0.5;
}

// Parametric EQ: the response is computed exactly for every pixel column
// from the bands' biquad coefficients, over a live spectrum.
fragment float4 lumen_eq_fragment(LUVertexOut in [[stage_in]],
                                  constant LUControlUniforms &u [[buffer(0)]],
                                  constant LUEQInfo &e [[buffer(1)]],
                                  texture2d<float> labels [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float3 accent = u.accentColor.rgb;

    float2 plotCenter = e.plot.xy + e.plot.zw * 0.5;
    float dPlot = lu_sdRoundBox(p - plotCenter, e.plot.zw * 0.5, 10.0);
    float inside = lu_coverageAA(dPlot, aa);

    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    float3 body = bodyLuma > 0.5 ? min(u.bodyColor.rgb * 1.08 + 0.05, 1.0) : u.bodyColor.rgb * 0.8;
    col = lu_over(col, body, inside * u.bodyColor.a);

    if (inside > 0.0) {
        float u01 = saturate((p.x - e.plot.x) / e.plot.z);

        // Spectrum
        if (e.hasSpectrum > 0.5) {
            int bin = clamp(int(u01 * float(LU_EQ_SPECTRUM)), 0, LU_EQ_SPECTRUM - 1);
            float level = e.spectrum[bin];
            float barTop = e.plot.y + level * e.plot.w * 0.85;
            float gap = fract(u01 * float(LU_EQ_SPECTRUM));
            float bar = step(p.y, barTop) * step(0.08, gap) * step(gap, 0.92);
            col = lu_over(col, accent, bar * 0.1 * inside * dim);
        }

        // Grid: decades of frequency, steps of 6 dB
        float logSpan = log10(e.maxFreq / e.minFreq);
        for (int g = 1; g <= 5; g++) {
            float f = pow(10.0, float(g));
            float x = e.plot.x + log10(f / e.minFreq) / logSpan * e.plot.z;
            float d = abs(p.x - x) - 0.25;
            col = lu_over(col, u.trackColor.rgb, lu_coverageAA(d, aa) * u.trackColor.a * 1.4 * inside);
        }
        for (int g = -3; g <= 3; g++) {
            float db = float(g) * 6.0;
            if (abs(db) > e.rangeDB) { continue; }
            float d = abs(p.y - lu_eqY(e, db)) - (g == 0 ? 0.5 : 0.25);
            col = lu_over(col, u.trackColor.rgb, lu_coverageAA(d, aa) * u.trackColor.a * (g == 0 ? 2.5 : 1.2) * inside);
        }

        // Each band's own curve, faint
        float w = 2.0 * M_PI_F * lu_eqFrequency(e, p.x) / e.sampleRate;
        for (int i = 0; i < e.bandCount; i++) {
            if (e.coeffs2[i].y < 0.5) { continue; }
            float y = lu_eqY(e, lu_biquadDB(e.coeffs[i], e.coeffs2[i].x, w));
            float d = abs(p.y - y) - 0.4;
            float a = i == e.selected ? 0.55 : 0.25;
            col = lu_over(col, accent, lu_coverageAA(d, aa) * a * inside * dim);
        }

        // The total response: fill, glow and line
        float px = aa * 1.5;
        float y = lu_eqY(e, lu_eqTotal(e, p.x));
        float slope = (lu_eqY(e, lu_eqTotal(e, p.x + px)) - lu_eqY(e, lu_eqTotal(e, p.x - px))) / (2.0 * px);
        float d = abs(p.y - y) / sqrt(1.0 + slope * slope);
        float zeroY = lu_eqY(e, 0.0);
        float between = step(min(zeroY, y), p.y) * step(p.y, max(zeroY, y));
        col = lu_over(col, accent, between * 0.12 * inside * dim);
        col = lu_over(col, accent, exp(-d / 4.0) * 0.3 * inside * dim);
        col = lu_over(col, accent, lu_coverageAA(d - 0.9, aa) * inside * dim);
    }

    if (e.hasLabels > 0.5) {
        float m = lu_sampleMask(labels, p, e.labelRect);
        col = lu_over(col, u.labelColor.rgb, m * 0.45 * u.labelColor.a * dim);
    }

    // Band nodes
    for (int i = 0; i < e.bandCount; i++) {
        float2 node = e.coeffs2[i].zw;
        bool selected = i == e.selected;
        float r = selected ? 8.0 : 6.5;
        float dn = length(p - node) - r;
        if (dn > 14.0) { continue; }
        float on = e.coeffs2[i].y;
        if (selected) {
            col = lu_over(col, accent, exp(-max(dn, 0.0) / 4.0) * 0.5 * step(0.0, dn) * dim);
        }
        col = lu_over(col, mix(float3(0.5), float3(0.93, 0.94, 0.96), on), lu_coverageAA(dn, aa) * dim);
        float dCore = length(p - node) - r * 0.42;
        col = lu_over(col, mix(u.trackColor.rgb, accent, on), lu_coverageAA(dCore, aa) * dim);
    }

    float dRim = abs(dPlot) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.5, 1.0));
    return col;
}
