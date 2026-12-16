#include <metal_stdlib>
#include "../../LumenUIShaderTypes/include/LumenShaderCommon.h"
using namespace metal;

// Waveform editor: peak and RMS layers from per-column summaries, the
// selection (or loop) with handles, and the playhead.
fragment float4 lumen_waveform_fragment(LUVertexOut in [[stage_in]],
                                        constant LUControlUniforms &u [[buffer(0)]],
                                        constant LUWaveformInfo &w [[buffer(1)]],
                                        constant float4 *columns [[buffer(2)]],
                                        texture2d<float> labels [[texture(0)]]) {
    float2 p = in.position.xy / u.scale - u.size * 0.5;
    p.y = -p.y;
    float aa = 1.0 / u.scale;
    float dim = mix(0.45, 1.0, u.enabled);
    float3 accent = u.accentColor.rgb;

    float2 center = w.area.xy + w.area.zw * 0.5;
    float d = lu_sdRoundBox(p - center, w.area.zw * 0.5, 9.0);
    float inside = lu_coverageAA(d, aa);
    float4 col = float4(0.0);
    float bodyLuma = dot(u.bodyColor.rgb, float3(0.2126, 0.7152, 0.0722));
    col = lu_over(col, u.bodyColor.rgb * (bodyLuma > 0.5 ? 1.04 : 0.8), inside * u.bodyColor.a);

    bool hasSelection = w.selection.z > 0.5;
    float inSelection = hasSelection ? step(w.selection.x, p.x) * step(p.x, w.selection.y) : 0.0;
    float3 selectionRGB = accent;
    col = lu_over(col, selectionRGB, inSelection * (w.selection.w > 0.5 ? 0.18 : 0.12) * inside);

    // Zero line
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(abs(p.y - center.y) - 0.25, aa) * u.trackColor.a * 1.5 * inside);

    if (w.columns > 0) {
        int i = clamp(int((p.x - w.area.x) / max(w.columnWidth, 1e-3)), 0, w.columns - 1);
        float4 c = columns[i];
        float amp = w.area.w * 0.46 * w.amplitudeScale;
        float lo = center.y + c.x * amp - aa * 0.5;
        float hi = center.y + c.y * amp + aa * 0.5;
        float dPeak = max(lo - p.y, p.y - hi);
        float rms = c.z * amp;
        float dRMS = abs(p.y - center.y) - rms;
        float strength = mix(0.6, 1.0, inSelection);
        col = lu_over(col, accent, lu_coverageAA(dPeak, aa) * 0.75 * strength * inside * dim);
        col = lu_over(col, mix(accent, float3(1.0), 0.6), lu_coverageAA(dRMS, aa) * lu_coverageAA(dPeak, aa)
                                                           * 0.45 * strength * inside * dim);
    }

    // Selection handles with tabs at the top
    if (hasSelection) {
        for (int k = 0; k < 2; k++) {
            float x = k == 0 ? w.selection.x : w.selection.y;
            float dLine = abs(p.x - x) - 0.75;
            col = lu_over(col, accent, lu_coverageAA(dLine, aa) * inside * dim);
            float2 tab = float2(x + (k == 0 ? 5.0 : -5.0), w.area.y + w.area.w - 7.0);
            float dTab = lu_sdRoundBox(p - tab, float2(5.0, 6.0), 2.5);
            col = lu_over(col, accent, lu_coverageAA(dTab, aa) * inside * dim);
        }
        if (w.selection.w > 0.5) {
            // Loop: a dashed band along the top of the region
            float dash = step(0.5, fract((p.x - w.selection.x) / 8.0));
            float band = step(w.area.y + w.area.w - 3.0, p.y) * inSelection * dash;
            col = lu_over(col, accent, band * 0.8 * inside * dim);
        }
    }

    if (w.playheadX > -1e4) {
        float dHead = abs(p.x - w.playheadX) - 0.7;
        col = lu_over(col, float3(1.0), lu_coverageAA(dHead, aa) * 0.9 * inside);
        float2 tip = float2(w.playheadX, w.area.y + w.area.w - 1.0);
        float dTip = max(abs(p.x - tip.x) - (tip.y - p.y) * 0.8, p.y - tip.y);
        col = lu_over(col, float3(1.0), lu_coverageAA(max(dTip, tip.y - 7.0 - p.y), aa) * inside);
    }

    if (w.hasLabels > 0.5) {
        float m = lu_sampleMask(labels, p, w.labelRect);
        col = lu_over(col, u.labelColor.rgb, m * 0.6 * u.labelColor.a * dim);
    }

    float dRim = abs(d) - 0.5;
    col = lu_over(col, u.trackColor.rgb, lu_coverageAA(dRim, aa) * min(u.trackColor.a * 1.5, 1.0));
    return col;
}
