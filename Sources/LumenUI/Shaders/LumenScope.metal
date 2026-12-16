#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Smooth (Catmull-Rom) value between band centers. fx is in band units (0...count).
static inline float lu_scopeSmooth(constant float *v, int count, float fx) {
    float x = fx - 0.5;
    if (x <= 0.0) return v[0];
    if (x >= float(count - 1)) return v[count - 1];
    int i1 = int(floor(x));
    int i0 = max(i1 - 1, 0);
    int i2 = min(i1 + 1, count - 1);
    int i3 = min(i1 + 2, count - 1);
    float t = x - float(i1);
    float p0 = v[i0], p1 = v[i1], p2 = v[i2], p3 = v[i3];
    float t2 = t * t;
    float t3 = t2 * t;
    return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                  + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3);
}

fragment float4 lumen_scope_fragment(LUVertexOut in [[stage_in]],
                                     constant LUControlUniforms &u [[buffer(0)]],
                                     constant LUScopeInfo &scope [[buffer(1)]],
                                     constant float *values [[buffer(2)]],
                                     constant float *peaks [[buffer(3)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;

    float dim = mix(0.4, 1.0, u.enabled);
    float2 halfSize = u.size * 0.5 - 1.0;
    float corner = min(10.0, min(halfSize.x, halfSize.y) * 0.3);

    float left = scope.area.x;
    float bottom = scope.area.y;
    float right = scope.area.z;
    float top = scope.area.w;
    float w = max(right - left, 1.0);
    float h = max(top - bottom, 1.0);
    float tx = saturate((p.x - left) / w);
    float inPlotX = step(left, p.x) * step(p.x, right);
    float inPlotY = step(bottom, p.y) * step(p.y, top);
    float fade = lu_edgeFade(p, u.size, 4.0);
    int count = max(scope.count, 1);

    float4 col = float4(0.0);

    // Surface
    float dBox = lu_sdRoundBox(p, halfSize, corner);
    float inside = lu_coverage(dBox);
    col = lu_over(col, u.bodyColor.rgb * 0.45 * mix(0.7, 1.0, dim), inside * u.bodyColor.a);

    // Grid
    for (int k = 1; k <= 3; k++) {
        float y = bottom + h * float(k) * 0.25;
        float dLine = abs(p.y - y) - 0.5;
        col = lu_over(col, u.trackColor.rgb, lu_coverage(dLine) * u.trackColor.a * inPlotX * inside * dim);
    }
    for (int k = 0; k < 8; k++) {
        if (k >= scope.gridXCount) break;
        float x = left + scope.gridX[k] * w;
        float dLine = abs(p.x - x) - 0.5;
        col = lu_over(col, u.trackColor.rgb, lu_coverage(dLine) * u.trackColor.a * inPlotY * inside * dim);
    }

    if (scope.mode == 0) {
        // Bars
        float bandWidth = w / float(count);
        float fx = tx * float(count);
        int band = clamp(int(floor(fx)), 0, count - 1);
        float local = fx - float(band);
        float level = saturate(values[band]);
        float barTop = bottom + level * h;

        float dx = (abs(local - 0.5) - 0.5 * (1.0 - scope.barGap)) * bandWidth;
        float inBar = 1.0 - smoothstep(-0.5, 0.5, dx);
        float dBar = max(max(dx, p.y - barTop), bottom - p.y);

        float glow = exp(-max(p.y - barTop, 0.0) / (h * 0.07)) * level * 0.55 * inBar * fade;
        col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * inPlotX * inside * dim);

        float heightT = saturate((p.y - bottom) / h);
        float3 barRGB = u.accentColor.rgb * mix(0.45, 1.15, heightT);
        barRGB = mix(barRGB, float3(1.0), smoothstep(-2.0, 0.0, p.y - barTop) * 0.25);
        col = lu_over(col, saturate(barRGB), lu_coverage(dBar) * u.accentColor.a * inPlotX * dim);

        if (scope.showPeaks > 0.5) {
            float peakY = bottom + saturate(peaks[band]) * h;
            float dPeak = max(dx, abs(p.y - peakY) - 0.9);
            col = lu_over(col, mix(u.accentColor.rgb, float3(1.0), 0.55),
                          lu_coverage(dPeak) * 0.9 * inPlotX * dim);
        }
    } else if (scope.mode == 1) {
        // Smooth line
        float fx = tx * float(count);
        float step1 = float(count) / w;
        float y0 = bottom + saturate(lu_scopeSmooth(values, count, fx)) * h;
        float yA = bottom + saturate(lu_scopeSmooth(values, count, fx - step1)) * h;
        float yB = bottom + saturate(lu_scopeSmooth(values, count, fx + step1)) * h;
        float slope = (yB - yA) * 0.5;
        float dLine = abs(p.y - y0) / sqrt(1.0 + slope * slope);

        float under = step(bottom, p.y) * step(p.y, y0) * inPlotX;
        float fillT = saturate((p.y - bottom) / max(y0 - bottom, 1e-3));
        col = lu_over(col, u.accentColor.rgb, mix(0.04, 0.28, fillT) * under * u.accentColor.a * inside * dim);

        float glow = exp(-max(dLine - 1.0, 0.0) / (h * 0.045)) * 0.5 * fade;
        col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * inPlotX * inside * dim);

        if (scope.showPeaks > 0.5) {
            float py = bottom + saturate(lu_scopeSmooth(peaks, count, fx)) * h;
            float dPeak = abs(p.y - py) - 0.5;
            float dots = step(0.5, fract(p.x / 4.0));
            col = lu_over(col, mix(u.accentColor.rgb, float3(1.0), 0.4),
                          lu_coverage(dPeak) * 0.45 * dots * inPlotX * dim);
        }

        float3 core = mix(u.accentColor.rgb, float3(1.0), 0.3);
        col = lu_over(col, core, lu_coverage(dLine - 1.1) * inPlotX * dim);
    } else {
        // Waveform
        float mid = 0.5 * (bottom + top);
        float amp = 0.46 * h;
        float dCenter = abs(p.y - mid) - 0.5;
        col = lu_over(col, u.trackColor.rgb, lu_coverage(dCenter) * min(u.trackColor.a * 2.0, 1.0) * inPlotX * dim);

        int last = max(count - 1, 1);
        float fx = tx * float(last);
        int i = int(floor(fx));
        float d = 1e5;
        for (int k = -2; k <= 2; k++) {
            int a = clamp(i + k, 0, last);
            int b = clamp(i + k + 1, 0, last);
            float2 pa = float2(left + float(a) / float(last) * w, mid + clamp(values[a], -1.0, 1.0) * amp);
            float2 pb = float2(left + float(b) / float(last) * w, mid + clamp(values[b], -1.0, 1.0) * amp);
            d = min(d, lu_sdSegment(p, pa, pb, 0.0));
        }

        float glow = exp(-max(d - 1.0, 0.0) / (h * 0.04)) * 0.55 * fade;
        col = lu_over(col, u.accentColor.rgb, glow * u.accentColor.a * inPlotX * inside * dim);
        float3 core = mix(u.accentColor.rgb, float3(1.0), 0.3);
        col = lu_over(col, core, lu_coverage(d - 1.0) * inPlotX * dim);
    }

    // Border
    float dBorder = abs(dBox) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverage(dBorder) * min(u.trackColor.a * 2.0, 1.0) * dim);

    return col;
}
